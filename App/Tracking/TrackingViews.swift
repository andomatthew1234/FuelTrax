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
    @Environment(\.openURL) private var openURL
    @State private var editing = false
    @State private var showSource = false
    @State private var showLearnMore = false

    private static let amazonOBDURL = URL(string: "https://www.amazon.com.au/s?k=Veepeak+OBDCheck+BLE+OBD2+Scanner")!

    init(controller: TrackingController, vehicleID: UUID) {
        self.controller = controller
        self.vehicleID = vehicleID
        _adapter = ObservedObject(wrappedValue: controller.adapter)
        let previous = controller.adapter.bindings.values.first { $0.vehicles.contains(vehicleID) }?.sensorProfile(for: vehicleID)
        let saved = UserDefaults.standard.data(forKey: Self.profileKey(controller, vehicleID))
            .flatMap { try? JSONDecoder().decode(AdapterProfile.self, from: $0) }
        _profile = State(initialValue: saved ?? previous ?? .veepeak)
    }

    private static func profileKey(_ controller: TrackingController, _ id: UUID) -> String {
        "FuelTrax.profile." + (controller.isDemo ? "demo." : "garage.") + id.uuidString
    }

    private var boundAdapters: [(key: UUID, value: AdapterBinding)] {
        adapter.bindings
            .filter { $0.value.vehicles.contains(vehicleID) }
            .sorted { $0.key.uuidString < $1.key.uuidString }
    }

    private var isScanning: Bool {
        adapter.status.localizedCaseInsensitiveContains("scan")
    }

    private var isConnected: Bool {
        !adapter.readings.isEmpty || adapter.status.localizedCaseInsensitiveContains("connected")
    }

    var body: some View {
        List {
            // Quiet, native Apple-style header
            Section {
                VStack(spacing: 12) {
                    Image(systemName: isConnected ? "checkmark.circle.fill" : "cable.connector.horizontal")
                        .font(.system(size: 36, weight: .light))
                        .foregroundStyle(isConnected ? .green : .primary)
                        .padding(.top, 8)

                    VStack(spacing: 8) {
                        Text(isConnected ? "Adaptor Connected" : "Pair OBD-II Adaptor")
                            .font(.title3.weight(.semibold))

                        if controller.isDemo {
                            Text("Replay a simulated OBD-II drive below to preview live sensor readings.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        } else {
                            VStack(spacing: 8) {
                                Text("If you want the best fuel accuracy possible, you can purchase and use an **OBD-II adaptor** to get the fuel readings directly from the car. Instead of guessing your fuel usage using an algorithm, we can see exactly how many L of fuel were used on your car.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)

                                Button("Learn more") {
                                    showLearnMore = true
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.fuelAction)

                                Text("Plug a supported OBD-II device into your car’s OBD-II port and turn on the ignition. Then, scan for nearby adaptors.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.top, 2)
                            }
                        }
                    }

                    if !controller.isDemo && adapter.canInspect(vehicleID) {
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            adapter.scan(profile: profile)
                        } label: {
                            HStack(spacing: 8) {
                                if isScanning {
                                    ProgressView()
                                        .controlSize(.small)
                                        .tint(Color.fuelInk)
                                }
                                Text(isScanning ? "Scanning…" : "Scan for Adapter")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(Color.fuelInk)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)

                        if !adapter.status.isEmpty {
                            Text(adapter.status)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
            }

            if controller.isDemo {
                Section {
                    ForEach(DriveTrace.allCases, id: \.self) { trace in
                        Button {
                            controller.replay(trace, vehicleID: vehicleID)
                        } label: {
                            HStack {
                                Text(trace.rawValue)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "play.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .disabled(controller.active != nil)
                    }
                } header: {
                    Text("Simulated Adapter")
                } footer: {
                    Text("Each replay saves a two-minute drive in the demo garage.")
                }
            } else if !adapter.canInspect(vehicleID) {
                Section {
                    Text("The adapter is currently measuring another vehicle’s drive. Stop that drive first to pair this car.")
                        .foregroundStyle(.secondary)
                }
            } else {
                // Discovered nearby adapters
                if !adapter.nearby.isEmpty {
                    Section("Nearby Adapters") {
                        ForEach(adapter.nearby) { nearby in
                            Button {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                adapter.pair(nearby.id, vehicle: vehicleID, profile: profile)
                            } label: {
                                HStack {
                                    Text(nearby.name)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Text("Pair")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Color.fuelAction)
                                }
                            }
                        }
                    }
                }

                // Already paired adapters for this car
                if !boundAdapters.isEmpty {
                    Section("Paired Adapter") {
                        ForEach(boundAdapters, id: \.key) { id, binding in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(binding.name)
                                        .font(.body)
                                    Text(binding.vehicles.count == 1 ? "Dedicated to this vehicle" : "Shared across vehicles")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Forget", role: .destructive) {
                                    adapter.forget(vehicleID, id: id)
                                }
                                .font(.subheadline)
                            }
                        }
                    }
                }
            }

            // Clean, understated Amazon AU buy link
            Section {
                Button {
                    openURL(Self.amazonOBDURL)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Veepeak OBDCheck BLE")
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)
                            Text("Recommended Bluetooth LE adapter for iPhone")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        HStack(spacing: 3) {
                            Text("Amazon")
                            Image(systemName: "arrow.up.right")
                                .font(.caption2.weight(.semibold))
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.fuelAction)
                    }
                }
                .accessibilityIdentifier("obdAmazonBuyButton")
            } header: {
                Text("Need an Adapter?")
            }

            // Live sensor readings (only when not demo and can inspect)
            if !controller.isDemo && adapter.canInspect(vehicleID) {
                Section {
                    if adapter.readings.isEmpty {
                        Text("Waiting for ignition…")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(adapter.readings.keys.sorted(), id: \.self) { key in
                            LabeledContent(key, value: adapter.readings[key] ?? "")
                        }
                    }
                    if !adapter.log.isEmpty {
                        DisclosureGroup("Diagnostic log", isExpanded: $showSource) {
                            ForEach(Array(adapter.log.enumerated()), id: \.offset) { _, entry in
                                Text(entry)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Live Sensors")
                } footer: {
                    Text("RPM appears when the engine is running. FuelTrax uses direct fuel readings when supported by your car.")
                }
            }

            // Troubleshooting Steps
            Section("Troubleshooting") {
                VStack(alignment: .leading, spacing: 3) {
                    Text("1. Confirm the OBD-II adaptor is supported")
                        .font(.subheadline.weight(.semibold))
                    Text("Please use the recommended adaptor or a supported Bluetooth-LE adaptor for best compatibility.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 3) {
                    Text("2. Close other apps")
                        .font(.subheadline.weight(.semibold))
                    Text("If any other apps are using the OBD-II adaptor, close them before using FuelTrax.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 3) {
                    Text("3. Turn on the ignition")
                        .font(.subheadline.weight(.semibold))
                    Text("Your car’s ignition must be on for the OBD-II adaptor to function.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }

            // Settings & Custom Profile
            Section("Advanced") {
                Button {
                    editing = true
                } label: {
                    HStack {
                        Text("Adapter Profile")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(profile.name)
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }

                if profile != .veepeak {
                    Button("Reset to Veepeak Profile") {
                        select(.veepeak)
                    }
                }

                if !controller.isDemo {
                    Button("Bluetooth Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("OBD-II Adapter")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if scenePhase == .active { adapter.openDiagnostics(for: vehicleID) }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active { adapter.openDiagnostics(for: vehicleID) }
            if newPhase == .background { adapter.closeDiagnostics() }
        }
        .onDisappear {
            if !controller.isDemo { adapter.closeDiagnostics() }
        }
        .sheet(isPresented: $editing) {
            CustomAdapterEditor(profile: profile) { select($0) }
        }
        .sheet(isPresented: $showLearnMore) {
            OBDLearnMoreSheet(amazonURL: Self.amazonOBDURL)
        }
    }

    private func select(_ value: AdapterProfile) {
        profile = value
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: Self.profileKey(controller, vehicleID))
        }
    }
}

private struct OBDLearnMoreSheet: View {
    let amazonURL: URL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("What is an OBD-II adaptor?")
                            .font(.headline)
                        Text("Every modern car has a diagnostic port (usually tucked beneath the steering wheel). A small Bluetooth-LE OBD-II adaptor plugs into that port and lets FuelTrax read live engine data while you drive.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section("Why use one?") {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Direct fuel measurements")
                            .font(.subheadline.weight(.semibold))
                        Text("When supported by your car, FuelTrax reads exact litres used instead of estimating from GPS speed and road blend.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Accurate stop & idle tracking")
                            .font(.subheadline.weight(.semibold))
                        Text("Live RPM lets FuelTrax tell whether your engine is idling or switched off at traffic lights.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Read-only & completely optional")
                            .font(.subheadline.weight(.semibold))
                        Text("FuelTrax only reads standard diagnostic sensors and never modifies vehicle settings. Without a dongle, Dynamic mode still estimates every trip automatically.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }

                Section {
                    Button {
                        openURL(amazonURL)
                    } label: {
                        HStack {
                            Text("View Veepeak OBDCheck BLE on Amazon")
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.fuelAction)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("About OBD-II Adaptors")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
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
