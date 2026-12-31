import CoreBluetooth
import Combine
import Foundation
import FuelTracking

@MainActor
final class BluetoothAdapter: NSObject, ObservableObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    struct Nearby: Identifiable {
        let id: UUID
        let name: String
    }

    @Published private(set) var status = "Open pairing to look for a nearby adapter."
    @Published private(set) var nearby = [Nearby]()
    @Published private(set) var bindings: [UUID: AdapterBinding]
    @Published private(set) var connectedID: UUID?
    @Published private(set) var readings = [String: String]()
    @Published private(set) var log = [String]()
    var onConnected: ((UUID) -> Void)?
    var onFuel: ((UUID, Double, FuelSensorKind, Double, Date) -> Void)?
    var onEngineRPM: ((UUID, Double, Date) -> Void)?
    var onLost: ((UUID, Date) -> Void)?
    var activeFuelType: String = "Petrol"

    private let defaults: UserDefaults
    private let simulated: Bool
    private var central: CBCentralManager?
    private var found = [UUID: CBPeripheral]()
    private var waitingDevices = [UUID: CBPeripheral]()
    private var current: CBPeripheral?
    private var tx: CBCharacteristic?
    private var rx: CBCharacteristic?
    private var scanningForPair = false
    private var searchProfile = AdapterProfile.veepeak
    private var pendingBinding: (UUID, AdapterBinding)?
    private var activeProfile = AdapterProfile.veepeak
    private var queue = [String]()
    private var polling = [String]()
    private var pollIndex = 0
    private var supportsMAF = false
    private var waiting: String?
    private var driveVehicle: UUID?
    private var diagnosticVehicle: UUID?
    private var readingVehicle: UUID? { driveVehicle ?? diagnosticVehicle }
    private var paused: Bool { readingVehicle == nil }
    private var selectedBindings: [UUID: AdapterBinding] {
        guard let car = readingVehicle else { return [:] }
        return bindings.filter { $0.value.vehicles.contains(car) && allowed($0.value.profile) }
    }
    private var sentSensorProfile: AdapterProfile?

    private var sensorProfile: AdapterProfile? {
        guard let id = current?.identifier, let binding = pendingBinding?.1 ?? bindings[id],
              let sensor = binding.sensorProfile(for: readingVehicle), allowed(sensor) else { return nil }
        return sensor
    }

    func canInspect(_ vehicle: UUID) -> Bool {
        driveVehicle == nil || driveVehicle == vehicle
    }

    func setDriveVehicle(_ vehicle: UUID?) {
        guard driveVehicle != vehicle else { return }
        driveVehicle = vehicle
        updatePurpose()
    }

    func openDiagnostics(for vehicle: UUID) {
        guard diagnosticVehicle != vehicle, !simulated else { return }
        diagnosticVehicle = vehicle
        updatePurpose()
    }

    func closeDiagnostics() {
        diagnosticVehicle = nil
        scanningForPair = false
        updatePurpose()
    }

    func stopAll() {
        driveVehicle = nil
        closeDiagnostics()
    }

    private func updatePurpose() {
        guard !simulated else { return }
        cancelWaiting()
        central?.stopScan()
        if diagnosticVehicle != readingVehicle { scanningForPair = false }
        if let pending = pendingBinding, readingVehicle.map({ pending.1.vehicles.contains($0) }) != true {
            pendingBinding = nil
        }
        if let current, selectedBindings[current.identifier] == nil && pendingBinding?.0 != current.identifier {
            timeout?.cancel()
            pause?.cancel()
            central?.cancelPeripheralConnection(current)
        }
        guard !paused else {
            status = "Open pairing to look for a nearby adapter."
            return
        }
        if !selectedBindings.isEmpty {
            activate()
            if connectedID != nil { updateCustomPolling() }
        }
        scanIfReady()
    }

    private func updateCustomPolling() {
        polling.removeAll { $0.hasPrefix("22") }
        readings = readings.filter { !$0.key.hasPrefix("Custom ") }
        if let query = sensorProfile?.customQuery { polling.append(query) }

    }
    private var buffer = ""
    private var timeout: Task<Void, Never>?
    private var pause: Task<Void, Never>?
    private var customEnabled = false

    func setCustomProfilesEnabled(_ enabled: Bool) {
        guard enabled != customEnabled else { return }
        customEnabled = enabled
        if scanningForPair && !allowed(searchProfile) {
            scanningForPair = false
            searchProfile = .veepeak
            nearby.removeAll()
            status = "Custom profile access ended. You can scan with the built-in profile."
        }
        if !enabled, let pending = pendingBinding, !allowed(pending.1.profile) { pendingBinding = nil }
        if !paused { updatePurpose() }
    }

    private func allowed(_ profile: AdapterProfile) -> Bool {
        profile.isValid && (profile == .veepeak || customEnabled)
    }

    init(defaults: UserDefaults, simulated: Bool) {
        self.defaults = defaults
        self.simulated = simulated
        self.bindings = (try? JSONDecoder().decode([UUID: AdapterBinding].self, from: defaults.data(forKey: "adapter-bindings") ?? Data())) ?? [:]
        super.init()
    }

    private func cancelWaiting(except id: UUID? = nil) {
        for (key, device) in waitingDevices where key != id { central?.cancelPeripheralConnection(device) }
        waitingDevices.removeAll()
    }

    func scan(profile: AdapterProfile) {
        guard !simulated, let diagnosticVehicle, canInspect(diagnosticVehicle), allowed(profile) else { return }
        searchProfile = profile
        scanningForPair = true
        cancelWaiting()
        nearby.removeAll()
        if let current, let binding = bindings[current.identifier] {
            nearby.append(Nearby(id: current.identifier, name: binding.name))
        }
        activate()
        scanIfReady()
    }

    func pair(_ id: UUID, vehicle: UUID, profile: AdapterProfile) {
        guard diagnosticVehicle == vehicle, canInspect(vehicle), allowed(profile), let device = found[id] ?? central?.retrievePeripherals(withIdentifiers: [id]).first else { return }
        var binding = bindings[id] ?? AdapterBinding(name: device.name ?? profile.name, vehicles: [], profile: profile)
        binding.associate(vehicle, profile: profile)
        if current?.identifier == id, connectedID == id, activeProfile == profile {
            bindings[id] = binding
            updateCustomPolling()
            saveBindings()
            status = "Paired. " + (binding.vehicles.count == 1 ? "Dedicated vehicle." : "Shared adapter. Readings use the vehicle selected on Today.")
            return
        }
        pendingBinding = (id, binding)
        if let old = current {
            central?.cancelPeripheralConnection(old)
        } else { connect(device, profile: profile) }
    }

    func forget(_ vehicle: UUID, id: UUID) {
        guard var binding = bindings[id] else { return }
        binding.forget(vehicle)
        bindings[id] = binding.vehicles.isEmpty ? nil : binding
        saveBindings()
        if binding.vehicles.isEmpty, let current, current.identifier == id { central?.cancelPeripheralConnection(current) }
    }

    private func activate() {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionRestoreIdentifierKey: "FuelTrax.OBD"])
        }
    }

    private func saveBindings() {
        if let data = try? JSONEncoder().encode(bindings) { defaults.set(data, forKey: "adapter-bindings") }
    }

    private func scanIfReady() {
        guard let central, central.state == .poweredOn, !paused else { return }
        central.stopScan()
        if scanningForPair {
            // Some ELM adapters advertise their local name without listing their service.
            central.scanForPeripherals(withServices: nil)
            status = "Scanning for " + searchProfile.name + "…"
        } else if current == nil && !selectedBindings.isEmpty {
            let eligible = selectedBindings
            let ids = Set(eligible.values.map { CBUUID(string: $0.profile.serviceUUID) })
            guard !ids.isEmpty else { return }
            let devices = central.retrieveConnectedPeripherals(withServices: Array(ids))
            if let device = devices.first(where: { eligible[$0.identifier] != nil }), let binding = eligible[device.identifier] {
                connect(device, profile: binding.profile)
            } else {
                // Pending connect requests for previously discovered peripherals allow wake even
                // if a particular adapter does not include service UUIDs in its advertisements.
                for device in central.retrievePeripherals(withIdentifiers: Array(eligible.keys)) where waitingDevices[device.identifier] == nil {
                    waitingDevices[device.identifier] = device
                    central.connect(device)
                }
                central.scanForPeripherals(withServices: Array(ids))
                status = "Waiting for a paired adapter."
            }
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: scanIfReady()
        case .poweredOff: status = "Bluetooth is off. Turn it on in Settings."
        case .unauthorized: status = "Bluetooth access is off. Allow FuelTrax in Settings."
        case .unsupported: status = "Bluetooth LE is unavailable here. Use Fuel Average or a demo trace."
        default: status = "Waiting for Bluetooth."
        }
        if central.state != .poweredOn {
            if let id = connectedID { onLost?(id, Date()) }
            resetTransport()
            current = nil
        }
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        guard let devices = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] else { return }
        let eligible = selectedBindings
        for device in devices where eligible[device.identifier] == nil { central.cancelPeripheralConnection(device) }
        guard let device = devices.first(where: { eligible[$0.identifier] != nil }), let binding = eligible[device.identifier] else { return }
        current = device
        activeProfile = binding.profile
        device.delegate = self
        if device.state == .connected { discover(device) }
    }

    func centralManager(_ central: CBCentralManager, didDiscover device: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard !paused else { return }
        let id = device.identifier
        if !scanningForPair {
            if current == nil, waitingDevices[id] == nil, let binding = selectedBindings[id] { connect(device, profile: binding.profile) }
            return
        }
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? device.name ?? "BLE adapter"
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        guard bindings[id] != nil || services.contains(CBUUID(string: searchProfile.serviceUUID))
              || (searchProfile == .veepeak && name.localizedCaseInsensitiveContains("veepeak")) else { return }
        found[id] = device
        if !nearby.contains(where: {$0.id == id}) { nearby.append(Nearby(id: id, name: name)) }
    }

    private func connect(_ device: CBPeripheral, profile: AdapterProfile) {
        guard !paused, allowed(profile) else { return }
        central?.stopScan()
        cancelWaiting(except: device.identifier)
        activeProfile = profile
        current = device
        device.delegate = self
        status = "Connecting to " + (device.name ?? profile.name) + "…"
        central?.connect(device)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let id = peripheral.identifier
        if current == nil, !scanningForPair, let binding = selectedBindings[id] {
            current = peripheral
            activeProfile = binding.profile
            central.stopScan()
            cancelWaiting(except: id)
        }
        guard current?.identifier == id, !paused, selectedBindings[id] != nil || pendingBinding?.0 == id else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        discover(peripheral)
    }

    private func discover(_ device: CBPeripheral) {
        device.delegate = self
        device.discoverServices([CBUUID(string: activeProfile.serviceUUID)])
        status = "Checking adapter characteristics…"
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        waitingDevices.removeValue(forKey: peripheral.identifier)
        guard current?.identifier == peripheral.identifier else { return }
        current = nil
        pendingBinding = nil
        resetTransport()
        scanIfReady()
        status = "Could not connect. Check the ignition and close other OBD apps, then scan again."
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        waitingDevices.removeValue(forKey: peripheral.identifier)
        guard current?.identifier == peripheral.identifier else { return }
        if let id = connectedID { onLost?(id, Date()) }
        resetTransport()
        current = nil
        if let (id, binding) = pendingBinding, let next = central.retrievePeripherals(withIdentifiers: [id]).first, !paused {
            connect(next, profile: binding.profile)
        } else { scanIfReady() }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(where: {$0.uuid == CBUUID(string: activeProfile.serviceUUID)}), error == nil else {
            fail("This adapter does not expose the profile’s BLE service."); return
        }
        peripheral.discoverCharacteristics([CBUUID(string: activeProfile.notifyUUID), CBUUID(string: activeProfile.writeUUID)], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        tx = service.characteristics?.first { $0.uuid == CBUUID(string: activeProfile.writeUUID) &&
            ($0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse)) }
        rx = service.characteristics?.first { $0.uuid == CBUUID(string: activeProfile.notifyUUID) &&
            ($0.properties.contains(.notify) || $0.properties.contains(.indicate)) }
        guard error == nil, tx != nil, let rx else { fail("The expected write and notification characteristics are unavailable."); return }
        peripheral.setNotifyValue(true, for: rx)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, characteristic.isNotifying else { fail("The adapter could not start notifications."); return }
        readings = [:]
        log = []
        queue = ["ATE0", "ATL0", "ATS1", "ATH0", "ATSP0", "0100"]
        sendNext()
    }

    private func sendNext() {
        guard !paused, let current, let tx, waiting == nil else { return }
        let command: String
        if !queue.isEmpty { command = queue.removeFirst() }
        else if !polling.isEmpty {
            command = polling[pollIndex % polling.count]
            pollIndex = (pollIndex + 1) % polling.count
        } else {
            status = "Connected. No supported live readings. Use the vehicle’s saved average."
            pause = Task { [weak self] in
                try? await Task.sleep(for: .seconds(20))
                guard !Task.isCancelled, let self, self.current != nil else { return }
                self.queue = ["0100"]
                self.sendNext()
            }
            return
        }
        waiting = command
        sentSensorProfile = command.hasPrefix("22") ? sensorProfile : nil
        buffer = ""
        let type: CBCharacteristicWriteType = tx.properties.contains(.write) ? .withResponse : .withoutResponse
        current.writeValue(Data((command + "\r").utf8), for: tx, type: type)
        timeout?.cancel()
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(command == "0100" ? 15 : 7))
            guard !Task.isCancelled, self?.waiting == command else { return }
            self?.fail("Adapter timed out waiting for a prompt. Check the ignition and reconnect.")
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error { fail("Adapter write failed. " + error.localizedDescription) }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == rx?.uuid, peripheral.identifier == current?.identifier,
              error == nil, let value = characteristic.value, let chunk = String(data: value, encoding: .ascii), let waiting else { return }
        buffer += chunk
        guard buffer.utf8.count < 4096 else { fail("Adapter response was too long."); return }
        guard let prompt = buffer.firstIndex(of: ">") else { return }
        let text = String(buffer[..<prompt])
        timeout?.cancel()
        self.waiting = nil
        let summary = text.split(whereSeparator: { $0.isNewline }).joined(separator: " · ")
        log = Array((log + [waiting + "  " + String(summary.prefix(95))]).suffix(12))
        if waiting.hasPrefix("AT") {
            let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
            guard lines.contains("OK") else { fail("The adapter rejected " + waiting + ". Verify the profile."); return }
        } else if ["0100", "0120", "0140"].contains(waiting) {
            discoverPIDs(command: waiting, response: text, peripheral: peripheral)
        } else {
            consume(command: waiting, response: text, id: peripheral.identifier)
        }
        if !queue.isEmpty { sendNext() }
        else {
            pause?.cancel()
            pause = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(550))
                if !Task.isCancelled { self?.sendNext() }
            }
        }
    }

    private func discoverPIDs(command: String, response: String, peripheral: CBPeripheral) {
        let base = UInt8(command.suffix(2), radix: 16) ?? 0
        if let mask = OBDResponse.supportedMask(response, command: command) {
            if base == 0 && OBDResponse.supports(pid: 0x0C, base: base, mask: mask) { polling.append("010C") }
            if base == 0 && OBDResponse.supports(pid: 0x10, base: base, mask: mask) { supportsMAF = true }
            if base == 0x40 && OBDResponse.supports(pid: 0x5E, base: base, mask: mask) { polling.append("015E") }
            if base < 0x40 && OBDResponse.supports(pid: base + 0x20, base: base, mask: mask) {
                queue.append(base == 0 ? "0120" : "0140")
            }
        }
        if queue.isEmpty {
            if !polling.contains("015E") && supportsMAF && !polling.contains("0110") {
                polling.append("0110")
            }
            updateCustomPolling()
            status = "Connected. Reading available sensors."
            readings["Engine RPM"] = polling.contains("010C") ? "Advertised · checking live value" : "Unavailable"
            if polling.contains("015E") {
                readings["Fuel rate"] = "Advertised · checking live value"
            } else if polling.contains("0110") {
                readings["Fuel rate"] = "Estimated via MAF · checking live value"
            } else {
                readings["Fuel rate"] = "Unavailable · average fallback"
            }
            if let (id, binding) = pendingBinding, id == peripheral.identifier {
                bindings[id] = binding
                saveBindings()
                pendingBinding = nil
            }
            if connectedID != peripheral.identifier {
                connectedID = peripheral.identifier
                onConnected?(peripheral.identifier)
            }
        }
    }

    private func consume(command: String, response: String, id: UUID) {
        let date = Date()
        let title: String
        let display: String?
        if command == "010C" {
            title = "Engine RPM"
            let value = OBDResponse.rpm(response)
            display = value.map { String(format: "%.0f rpm", $0) }
            if let value { onEngineRPM?(id, value, date) }
        } else if command == "015E" {
            title = "Fuel rate"
            let value = OBDResponse.rate(response)
            display = value.map { String(format: "%.2f L/h", $0) }
            if let value { onFuel?(id, value, .rate, 0.05, date) }
        } else if command == "0110" {
            title = "Mass air flow"
            let maf = OBDResponse.mafGramsPerSecond(response)
            display = maf.map { String(format: "%.1f g/s", $0) }
            let hasCustomRate = sensorProfile?.kind == .rate && sensorProfile?.customQuery != nil
            if let maf, !polling.contains("015E"), !hasCustomRate,
               let estimated = OBDResponse.fuelRateFromMAF(gramsPerSecond: maf, fuelType: activeFuelType) {
                readings["Fuel rate"] = String(format: "%.2f L/h (MAF)", estimated)
                onFuel?(id, estimated, .rate, 0.1, date)
            }
        } else {
            guard let sensor = sentSensorProfile, sensor == sensorProfile, command == sensor.customQuery else { return }
            let kind = sensor.kind
            title = "Custom " + kind.rawValue.lowercased()
            let value = OBDResponse.custom(response, profile: sensor)
            display = value.map { String(format: "%.3f", $0) + (kind == .rate ? " L/h" : " L") }
            // A single rate source per connection avoids mixing different sampling/calibration streams.
            if let value, kind != .rate || !polling.contains("015E") { onFuel?(id, value, kind, sensor.scale, date) }
        }
        readings[title] = display ?? "No valid live reading"
    }

    private func resetTransport() {
        timeout?.cancel()
        pause?.cancel()
        waiting = nil
        polling = []
        queue = []
        pollIndex = 0
        supportsMAF = false
        tx = nil
        rx = nil
        connectedID = nil
        readings = [:]
    }

    private func fail(_ reason: String) {
        pendingBinding = nil
        status = reason
        log = Array((log + [reason]).suffix(12))
        if let current { central?.cancelPeripheralConnection(current) }
    }
}
