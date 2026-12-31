import CoreLocation
import SwiftUI
import FuelTracking

struct TrackingStatusView: View {
    @ObservedObject var controller: TrackingController
    var vehicles: [UUID: String]
    @ObservedObject private var display = DisplayBridge.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme

    private var cardBackground: Color {
        colorScheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.106) : Color(.secondarySystemGroupedBackground)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.primary.opacity(0.09)
    }

    private var locationText: String {
        switch controller.locationStatus {
        case .authorizedAlways: "Always"
        case .authorizedWhenInUse: "While Using the App"
        case .denied: "Denied"
        case .restricted: "Restricted"
        default: "Not requested"
        }
    }

    private var locationOK: Bool {
        controller.locationStatus == .authorizedAlways || controller.locationStatus == .authorizedWhenInUse
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 1. Live Recording Status Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(controller.active != nil ? Color.fuelYellow : Color.secondary.opacity(0.5))
                            .frame(width: 8, height: 8)
                        Text(controller.active != nil ? "ACTIVE DRIVE" : "RECORDING STATUS")
                            .font(.caption2.weight(.bold))
                            .tracking(0.8)
                            .foregroundStyle(controller.active != nil ? Color.fuelYellow : .secondary)
                        Spacer()
                        if controller.isDemo {
                            Text("Demo")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.primary.opacity(0.08), in: Capsule())
                        }
                    }

                    if let active = controller.active {
                        VStack(spacing: 8) {
                            infoRow("Current vehicle", value: active.vehicleID.flatMap { vehicles[$0] } ?? "Needs Vehicle")
                            infoRow("Started", value: active.startedAt.formatted(date: .abbreviated, time: .shortened))
                            infoRow("Live Activity", value: display.activityStatus)
                        }
                        if active.hasGap {
                            Label("Recording resumed with a gap. Review kilometres after saving.", systemImage: "exclamationmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(Color.fuelYellow)
                        }
                        Button {
                            controller.end()
                        } label: {
                            Label("Stop Driving", systemImage: "stop.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(Color.fuelStop, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text("No active trip")
                            .font(.headline)
                        Text(controller.isDemo
                             ? "Tracking is simulated in the demo garage."
                             : "GPS tracking runs only while a drive is active.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let error = display.snapshotError {
                        Text(error).font(.caption).foregroundStyle(.secondary)
                    }
                    if let error = controller.storageMessage {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))

                // 2. GPS & Route Privacy Card
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Image(systemName: "location.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(Color.blue, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Track distance with GPS")
                                .font(.subheadline.weight(.semibold))
                            if controller.distanceEnabled && !controller.isDemo {
                                Text("Access: \(locationText)")
                                    .font(.caption)
                                    .foregroundStyle(locationOK ? Color.fuelApproveGreen : .secondary)
                            }
                        }
                        Spacer()
                        Toggle("Track driven distance with GPS", isOn: Binding(get: { controller.distanceEnabled }, set: controller.setDistanceEnabled))
                            .labelsHidden()
                            .tint(Color.fuelYellow)
                            .accessibilityIdentifier("distanceTrackingSwitch")
                            .disabled(controller.isDemo)
                    }
                    .padding(14)

                    if controller.distanceEnabled && !controller.isDemo && controller.locationStatus == .notDetermined {
                        Divider().padding(.leading, 14)
                        Button {
                            controller.requestLocationAccess()
                        } label: {
                            Text("Allow Location Access")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.fuelInk)
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .padding(14)
                        .accessibilityIdentifier("requestLocationAccess")
                    }

                    Divider().padding(.leading, 56)

                    HStack(spacing: 12) {
                        Image(systemName: "map.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(Color.green, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Save route map")
                                .font(.subheadline.weight(.semibold))
                            Text("Keep route geometry on trip receipts")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("Save route map", isOn: Binding(get: { controller.saveRoute }, set: controller.setSaveRoute))
                            .labelsHidden()
                            .tint(Color.fuelYellow)
                    }
                    .padding(14)
                }
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))

                if !controller.isDemo && controller.distanceEnabled && (controller.locationStatus == .denied || controller.locationStatus == .restricted || !controller.precise) {
                    VStack(alignment: .leading, spacing: 10) {
                        if controller.locationStatus == .denied || controller.locationStatus == .restricted {
                            Text("Allow location in iPhone Settings to measure distance, or enter kilometres and litres on the saved receipt.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("locationRecovery")
                        } else if !controller.precise {
                            Text("Turn on Precise Location in iPhone Settings to include more of the drive. Low-accuracy locations are skipped.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let message = controller.locationMessage {
                            Text(message).font(.caption).foregroundStyle(.secondary)
                        }
                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        } label: {
                            Label("Open iPhone Settings", systemImage: "gear")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.fuelInk)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                    .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                }

                Text("GPS measures distance while your iPhone is locked. With route saving off, you still see the live map during a drive and coordinates are discarded when you stop.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, InstrumentLayout.pageInset)
            .padding(.top, 10)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Tracking & Privacy")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { controller.refresh() }
    }

    private func infoRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
        }
    }
}

struct PairingView: View {
    @ObservedObject var controller: TrackingController
    let vehicleID: UUID
    @ObservedObject private var adapter: BluetoothAdapter
    @State private var profile: AdapterProfile
    @Environment(\.scenePhase) private var scenePhase
    @State private var editing = false
    @State private var showSource = false
    @Environment(\.openURL) private var openURL

    init(controller: TrackingController, vehicleID: UUID) {
        self.controller = controller
        self.vehicleID = vehicleID
        _adapter = ObservedObject(wrappedValue: controller.adapter)
        let previous = controller.adapter.bindings.values.first { $0.vehicles.contains(vehicleID) }?.sensorProfile(for: vehicleID)
        let saved = UserDefaults.standard.data(forKey: Self.profileKey(controller, vehicleID))
            .flatMap {try? JSONDecoder().decode(AdapterProfile.self, from: $0)}
        _profile = State(initialValue: saved ?? previous ?? .veepeak)
    }

    private static func profileKey(_ controller: TrackingController, _ id: UUID) -> String {
        "FuelTrax.profile." + (controller.isDemo ? "demo." : "garage.") + id.uuidString
    }

    var body: some View {
        Form {
            if controller.isDemo {
                Section {
                    ForEach(DriveTrace.allCases, id: \.self) { trace in
                        Button(trace.rawValue) { controller.replay(trace, vehicleID: vehicleID) }
                            .disabled(controller.active != nil)
                    }
                } header: { Text("Simulated adapter") }
                  footer: { Text("Each replay saves a two-minute drive in the demo garage.") }
            } else if !adapter.canInspect(vehicleID) {
                Text("The adapter is measuring a different vehicle’s drive. Open its diagnostics, or stop that drive to pair this car.")
            } else {
                Section {
                    LabeledContent("Adapter profile", value: profile.name)
                    Button("Scan for adapters", systemImage: "antenna.radiowaves.left.and.right") { adapter.scan(profile: profile) }
                    Text(adapter.status).font(.callout).foregroundStyle(.secondary)
                    ForEach(adapter.nearby) { nearby in
                        Button {
                            adapter.pair(nearby.id, vehicle: vehicleID, profile: profile)
                        } label: { Label("Pair " + nearby.name, systemImage: "link") }
                    }
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                } header: { Text("Pair Dongle") }
                  footer: { Text("Park, plug the adapter into the OBD port and turn on the ignition. Close other OBD apps. Bluetooth access lets FuelTrax find and connect to nearby adapters.") }
                let bound = adapter.bindings.filter { $0.value.vehicles.contains(vehicleID) }.sorted { $0.key.uuidString < $1.key.uuidString }
                if !bound.isEmpty {
                    Section("Paired for this vehicle") {
                        ForEach(bound, id: \.key) { id, binding in
                            VStack(alignment: .leading) {
                                Text(binding.name)
                                Text(binding.vehicles.count == 1 ? "Dedicated to this vehicle" : "Shared · uses the vehicle selected on Today")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Button("Forget for this vehicle", role: .destructive) { adapter.forget(vehicleID, id: id) }
                        }
                    }
                }
                Section {
                    if adapter.readings.isEmpty { Text("Live sensor availability appears after connecting with the ignition on.") }
                    ForEach(adapter.readings.keys.sorted(), id: \.self) { key in
                        LabeledContent(key, value: adapter.readings[key] ?? "")
                    }
                    if !adapter.log.isEmpty {
                        DisclosureGroup("Recent diagnostic replies", isExpanded: $showSource) {
                            ForEach(Array(adapter.log.enumerated()), id: \.offset) { _, entry in
                                Text(entry).font(.caption.monospaced())
                            }
                        }
                    }
                } header: { Text("Sensor diagnostics") }
                  footer: { Text("RPM shows when the engine is running. FuelTrax uses direct fuel readings when available and can estimate fuel from distance and idling time.") }
            }
            Section {
                Button("Edit compatible adapter profile", systemImage: "slider.horizontal.3") { editing = true }
                if profile != .veepeak {
                    Button("Use built-in Veepeak profile") { select(.veepeak) }
                }
            } header: { Text("Custom profiles") }
        }
        .navigationTitle("Adapter & Sensors")
        .onAppear { if scenePhase == .active { adapter.openDiagnostics(for: vehicleID) } }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active { adapter.openDiagnostics(for: vehicleID) }
            if newPhase == .background { adapter.closeDiagnostics() }
        }
        .onDisappear { if !controller.isDemo { adapter.closeDiagnostics() } }
        .sheet(isPresented: $editing) {
            CustomAdapterEditor(profile: profile) { select($0) }
        }
    }

    private func select(_ value: AdapterProfile) {
        profile = value
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: Self.profileKey(controller, vehicleID))
        }
    }
}

private struct CustomAdapterEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var profile: AdapterProfile
    var onSave: (AdapterProfile) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("ELM-compatible Bluetooth LE adapter") {
                    TextField("Profile name", text: $profile.name)
                    LabeledContent("Service") { TextField("FFF0", text: $profile.serviceUUID) }
                    LabeledContent("Notify") { TextField("FFF1", text: $profile.notifyUUID) }
                    LabeledContent("Write") { TextField("FFF2", text: $profile.writeUUID) }
                }
                Section {
                    LabeledContent("Data identifier") { TextField("Optional hex DID", text: $profile.dataIdentifier) }
                    Picker("Returns", selection: $profile.kind) {
                        ForEach(FuelSensorKind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Stepper("Payload bytes: " + String(profile.byteCount), value: $profile.byteCount, in: 1...4)
                    LabeledContent("Units per count") {
                        TextField("Scale", value: $profile.scale, format: .number.precision(.fractionLength(0...8))).keyboardType(.decimalPad)
                    }
                } header: { Text("Optional manufacturer fuel reading") }
                  footer: { Text("Use the vehicle supplier’s documented four-digit ReadDataByIdentifier (service 22) identifier, unsigned big-endian width and scale. Confirm the result is litres or litres per hour. Leave the identifier empty to use standard OBD sensors.") }
                if !profile.isValid { Text("Enter valid Bluetooth UUIDs, an optional four-digit hexadecimal identifier and a positive scale up to 100.") }
            }
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .navigationTitle("Custom profile")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(profile); dismiss() }.disabled(!profile.isValid)
                }
            }
        }
    }
}
