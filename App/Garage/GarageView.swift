import SwiftUI
import CoreTransferable
import UniformTypeIdentifiers
import FuelCore
import FuelIntegrations
import FuelReports

struct GarageView: View {
    @EnvironmentObject var store: GarageStore
    @EnvironmentObject var runtime: FuelRuntime
    @ObservedObject var tracking: TrackingController
    @State private var adding = false
    @State private var scanner = false
    @State private var activeTool: GarageToolShortcut?
    @State private var selectedVehicleID: UUID?
    @State private var resetDemo = false

    private enum GarageToolShortcut: String, CaseIterable, Identifiable {
        case planner = "Trip Planner"
        case budgets = "Fuel Budgets"
        case commutes = "Commutes"
        case learn = "Learn My Car"
        case scanner = "Scan Receipt"
        case dongle = "OBD-II Dongle"

        var id: Self { self }
        var symbol: String {
            switch self {
            case .planner: "road.lanes"
            case .budgets: "wallet.pass"
            case .commutes: "arrow.left.arrow.right"
            case .learn: "fuelpump"
            case .scanner: "document.viewfinder"
            case .dongle: "cable.connector"
            }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    if store.activeVehicles.isEmpty {
                        Button {
                            adding = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(Color.fuelYellow)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Add your first vehicle")
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                    Text("Estimate fuel use & costs automatically")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.68))
                                }
                                Spacer()
                            }
                            .padding(16)
                            .background(Color.fuelInk, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear)
                        .tourTarget(.garageAdd)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(store.activeVehicles) { v in
                                    Button {
                                        selectedVehicleID = v.id
                                    } label: {
                                        vehicleCarouselCard(v)
                                    }
                                    .buttonStyle(.plain)
                                    .tourTarget(.garageCar, when: v.id == store.activeVehicles.last?.id)
                                }

                                Button {
                                    adding = true
                                } label: {
                                    VStack(spacing: 8) {
                                        Image(systemName: "plus")
                                            .font(.title3.weight(.bold))
                                            .foregroundStyle(Color.fuelInk)
                                            .frame(width: 40, height: 40)
                                            .background(Color.fuelYellow, in: Circle())
                                        Text("Add Car")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(.primary)
                                    }
                                    .frame(width: 112, height: 132)
                                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .tourTarget(.garageAdd)
                            }
                            .scrollTargetLayout()
                            .padding(.vertical, 2)
                        }
                        .scrollTargetBehavior(.viewAligned)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear)
                    }
                } header: {
                    HStack {
                        Text("Vehicles")
                        Spacer()
                        if store.activeVehicles.count > 1 {
                            Text("Swipe ›")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                if store.vehicles.contains(where: \.archived) {
                    Section("Archived") { ForEach(store.vehicles.filter(\.archived)) { vehicleLink($0) } }
                }

                Section("Tools") {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(GarageToolShortcut.allCases) { tool in
                            Button {
                                if tool == .scanner { scanner = true } else { activeTool = tool }
                            } label: {
                                toolChip(tool)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
                }

                Section {
                    HStack(spacing: 12) {
                        settingsIcon("car.fill", color: .green)
                        CarPlayAutoStartToggle(preferenceKey: runtime.carPlayAutoStartKey)
                    }
                    .id("garageSettings")
                    NavigationLink { CarPlaySetupGuideView() } label: {
                        settingsRow(title: "CarPlay & Shortcuts",
                                    subtitle: "Automations & fill-up detection",
                                    symbol: "bolt.car.fill", color: .indigo)
                    }
                    NavigationLink {
                        TrackingStatusView(controller: tracking,
                                           vehicles: Dictionary(uniqueKeysWithValues: store.activeVehicles.map { ($0.id, $0.name) }))
                    } label: {
                        settingsRow(title: "Tracking & Route Privacy",
                                    subtitle: "GPS, live map & route storage",
                                    symbol: "location.fill", color: .blue)
                    }
                } header: {
                    Text("Driving & CarPlay")
                }

                Section("Appearance & Alerts") {
                    NavigationLink { AppThemeView() } label: {
                        settingsRow(title: "App Theme & Icons",
                                    subtitle: "Home Screen icon style",
                                    symbol: "paintbrush.fill", color: .orange)
                    }
                    .accessibilityIdentifier("appThemeSettings")
                    NavigationLink { AlertSettings() } label: {
                        settingsRow(title: "Notifications",
                                    subtitle: "Fill-up prompts & drive reminders",
                                    symbol: "bell.badge.fill", color: .red)
                    }
                }

                Section {
                    NavigationLink { GarageBackupView(tracking: tracking) } label: {
                        settingsRow(title: "Backup & Restore",
                                    subtitle: "Export or import your garage",
                                    symbol: "externaldrive.fill", color: .teal)
                    }
                    Button {
                        runtime.switchGarage(demo: !store.isDemo)
                    } label: {
                        settingsRow(title: store.isDemo ? "Return to My Garage" : "Try Demo Garage",
                                    subtitle: store.isDemo ? "Switch back to your personal cars" : "Explore sample trips & simulated OBD-II",
                                    symbol: "sparkles", color: .purple)
                    }
                    .disabled(tracking.active != nil)
                    if store.isDemo {
                        Button(role: .destructive) {
                            resetDemo = true
                        } label: {
                            HStack(spacing: 12) {
                                settingsIcon("arrow.counterclockwise", color: .red)
                                Text("Reset Sample Garage")
                            }
                        }
                        .disabled(tracking.active != nil)
                    }
                } header: {
                    Text("Data & Demo")
                } footer: {
                    Text(tracking.active == nil
                         ? "Explore sample vehicles, receipts and a simulated adapter in a separate garage."
                         : "Tap Stop Driving before switching garages.")
                }
            }
            .keepTourTargetVisible(.garageAdd, inLongList: store.activeVehicles.count > 2)
            .navigationTitle("Garage")
            .navigationDestination(item: $selectedVehicleID) { id in
                VehicleDetail(id: id, tracking: tracking)
            }
            .navigationDestination(item: $activeTool) { tool in
                switch tool {
                case .planner: PlannerView(vehicleID: runtime.filter)
                case .budgets: BudgetView(vehicleID: runtime.filter)
                case .commutes: CommuteView(vehicleID: runtime.filter)
                case .learn: LearnMyCarView(vehicleID: runtime.filter)
                case .dongle: DongleToolsView()
                case .scanner: FillUpForm(vehicleID: runtime.filter, scannerFirst: true)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        withAnimation { proxy.scrollTo("garageSettings", anchor: .top) }
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Jump to Settings")
                }
            }
            .onAppear {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-FuelTraxScrollGarageSettings") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        proxy.scrollTo("garageSettings", anchor: .top)
                    }
                }
                #endif
            }
            .sheet(isPresented: $adding) { VehicleForm() }
            .fullScreenCover(isPresented: $scanner) { FillUpForm(vehicleID: runtime.filter, scannerFirst: true) }
            .confirmationDialog("Replace demo trips and fill-ups with fresh examples?", isPresented: $resetDemo, titleVisibility: .visible) {
                Button("Reset sample garage", role: .destructive) {
                    if store.resetExamples() {
                        runtime.resetTodayVehicleSelection()
                        runtime.tripsFilter = nil; runtime.tripPath = []; runtime.showToday(); runtime.tab = 0
                    }
                }
            }
        }
    }

    private func toolChip(_ tool: GarageToolShortcut) -> some View {
        let featured = tool == .planner
        return HStack(spacing: 8) {
            Image(systemName: tool.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(featured ? Color.fuelYellow : Color.fuelAction)
                .frame(width: 22)
            Text(tool.rawValue)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(featured ? .white : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(featured ? Color.white.opacity(0.65) : Color.secondary.opacity(0.6))
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50, alignment: .leading)
        .background(featured ? Color.fuelInk : Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .contentShape(Rectangle())
    }

    private func settingsIcon(_ symbol: String, color: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 29, height: 29)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .accessibilityHidden(true)
    }

    private func settingsRow(title: LocalizedStringKey, subtitle: LocalizedStringKey, symbol: String, color: Color) -> some View {
        HStack(spacing: 12) {
            settingsIcon(symbol, color: color)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 1)
    }
    private func vehicleCarouselCard(_ v: Vehicle) -> some View {
        let subtitle: String = {
            if let preset = v.appearance.preset {
                return "\(preset.modelYear) \(preset.displayModel)"
            }
            return v.model.isEmpty ? v.fuelType : v.model
        }()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VehicleArtwork(vehicle: v, size: 108, style: .hero)
                    .frame(width: 126, height: 64, alignment: .leading)
                    .accessibilityHidden(true)
                Spacer(minLength: 4)
                Text(v.fuelType)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.fuelInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.fuelYellow, in: Capsule())
            }

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(v.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .padding(14)
        .frame(width: 248, height: 132, alignment: .leading)
        .background(Color.fuelInk, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
        )
    }

    private func vehicleLink(_ v: Vehicle) -> some View {
        NavigationLink { VehicleDetail(id: v.id, tracking: tracking) } label: {
            HStack(spacing: 12) {
                VehicleArtwork(vehicle: v, size: 101, style: .thumbnail)
                    .frame(width: 106, height: 66)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(v.name).font(.headline)
                    if let preset = v.appearance.preset {
                        Text(String(preset.modelYear) + " " + preset.displayModel)
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Text(v.model.isEmpty ? v.fuelType : v.model)
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let trim = v.appearance.trimID {
                        Text(trim).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }
}

struct VehicleDetail: View {
    let id: UUID
    @ObservedObject var tracking: TrackingController
    @EnvironmentObject var store: GarageStore
    @EnvironmentObject var runtime: FuelRuntime
    @State private var editor: VehicleForm.Purpose?
    @State private var archive = false
    var body: some View {
        if let v = store.vehicle(id) {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        VehicleArtwork(vehicle: v, size: 145, style: .hero)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                        if let preset = v.appearance.preset {
                            Text("\(String(preset.modelYear)) \(preset.manufacturer) \(preset.displayModel)")
                                .font(.headline)
                            let finish = [v.appearance.trimID, v.appearance.paint?.name].compactMap { $0 }.joined(separator: " · ")
                            if !finish.isEmpty { Text(finish).font(.subheadline).foregroundStyle(.secondary) }
                        }
                    }
                    NavigationLink("Appearance & customisation") { VehicleAppearancePage(vehicle: v) }
                        .accessibilityIdentifier("customiseAppearance")
                }
                Section("Fuel settings") {
                    LabeledContent("Fuel", value: v.fuelType)
                    if v.appearance.preset == nil, ![v.year,v.make,v.model].joined().isEmpty { LabeledContent("Model", value: [v.year,v.make,v.model].filter { !$0.isEmpty }.joined(separator: " ")) }
                    LabeledContent("Fuel average", value: v.average.map { FuelFormat.number($0, digits: 2) + " L/100 km" } ?? "Enter an average")
                    if let city = v.cityAverage { LabeledContent("City", value: FuelFormat.number(city, digits: 2) + " L/100 km") }
                    if let highway = v.highwayAverage { LabeledContent("Highway/Freeway", value: FuelFormat.number(highway, digits: 2) + " L/100 km") }
                    LabeledContent("Latest price", value: store.price(for: id, at: Date()).map { FuelFormat.number($0 * 100) + " c/L" } ?? "Price needed")
                }
                Section("Drive settings") {
                    LabeledContent("Fuel measurement", value: v.mode.rawValue)
                    if !v.archived {
                        if store.activeVehicles.count == 1 {
                            Label("Driving vehicle", systemImage: "checkmark")
                        } else {
                            let chosen = runtime.todaySelectedVehicleID == id && !runtime.todayUsesUnassigned
                            Button {
                                let selection = chosen ? nil : id
                                runtime.selectTodayVehicle(selection)
                            } label: {
                                Label(chosen ? "Driving vehicle" : "Use for driving", systemImage: chosen ? "checkmark.circle.fill" : "steeringwheel")
                            }
                            .accessibilityHint(chosen ? "Clears your driving vehicle selection." : "Uses this car for future drives until you change it.")
                        }
                        if v.mode == .dongle {
                            NavigationLink("Pairing & sensor diagnostics") { PairingView(controller: tracking, vehicleID: id) }
                        }
                    }
                }
                let totals = TripSummary(store.trips.filter { $0.vehicleID == id })
                if totals.count > 0 {
                    Section("Trip history") {
                        LabeledContent("Trips", value: String(totals.count))
                        if let km = totals.km { LabeledContent("Recorded distance", value: FuelFormat.number(km) + " km") }
                    }
                }
                Section { NavigationLink("Fill-ups & price history") { FillUpHistoryView(vehicleID: id) } }
                Section { Button(v.archived ? "Restore vehicle" : "Archive vehicle") { archive = true }.disabled(tracking.active?.vehicleID == id) }
            }.navigationTitle(v.name)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { editor = .garage }
                        .accessibilityLabel("Edit vehicle & fuel settings")
                }
            }
            .sheet(item: $editor) { purpose in VehicleForm(vehicle: v, purpose: purpose) }
            .confirmationDialog(v.archived ? "Restore this vehicle?" : "Archive this vehicle? Its trips stay in your history.", isPresented: $archive, titleVisibility: .visible) {
                Button(v.archived ? "Restore" : "Archive") {
                    var changed = v; changed.archived.toggle()
                    if store.save(changed), changed.archived, tracking.nextVehicleID == id { tracking.useNext(vehicleID: nil) }
                }
            }
        }
    }
}


struct CarPlayAutoStartToggle: View {
    @AppStorage private var enabled: Bool

    init(preferenceKey: String) {
        _enabled = AppStorage(wrappedValue: false, preferenceKey)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            let title = "Automatically start trip when CarPlay is connected using last used car (Automatic mode)."
            HStack(spacing: 12) {
                Text(title).frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
                Toggle(title, isOn: $enabled)
                    .labelsHidden()
                    .accessibilityLabel(title)
                    .accessibilityIdentifier("carPlayAutoStart")
            }
            if enabled && !hasCarPlayScene {
                Text("In Shortcuts, set CarPlay → Connects to run FuelTrax’s Show Start Recommendation action immediately.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var hasCarPlayScene: Bool {
        let manifest = Bundle.main.infoDictionary?["UIApplicationSceneManifest"] as? [String: Any]
        let roles = manifest?["UISceneConfigurations"] as? [String: Any]
        return roles?["CPTemplateApplicationSceneSessionRoleApplication"] != nil
    }
}

private struct GarageBackupFile: Transferable {
    let data: Data
    let filename: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { $0.data }
            .suggestedFileName { $0.filename }
    }
}

struct GarageBackupView: View {
    @EnvironmentObject private var store: GarageStore
    @EnvironmentObject private var runtime: FuelRuntime
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var tracking: TrackingController
    @State private var importing = false
    @State private var pendingImportData: Data?
    @State private var confirmClear = false
    @State private var statusMessage: String?

    private var cardBackground: Color {
        colorScheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.106) : Color(.secondarySystemGroupedBackground)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.primary.opacity(0.09)
    }

    private var backupFile: GarageBackupFile? {
        guard let data = try? store.exportBackupData() else { return nil }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let prefix = store.isDemo ? "FuelTrax-demo-backup-" : "FuelTrax-backup-"
        return GarageBackupFile(data: data, filename: "\(prefix)\(formatter.string(from: .now)).json")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 3-Column Bento Garage Summary
                HStack(spacing: 10) {
                    summaryTile(title: "Vehicles", value: "\(store.storedVehicles.count)", icon: "car.fill")
                    summaryTile(title: "Drives", value: "\(store.trips.count)", icon: "road.lanes")
                    summaryTile(title: "Fill-Ups", value: "\(store.fills.count)", icon: "fuelpump.fill")
                }

                Text("FuelTrax stores all data locally on your iPhone. Export a backup before switching phones or reinstalling.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)

                // Backup & Restore Actions Card
                VStack(spacing: 10) {
                    if let file = backupFile {
                        ShareLink(item: file, preview: SharePreview(file.filename, image: Image(systemName: "doc.text"))) {
                            HStack(spacing: 10) {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.subheadline.weight(.bold))
                                Text("Export Garage Backup")
                                    .font(.subheadline.weight(.bold))
                            }
                            .foregroundStyle(Color.fuelInk)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }

                    Button {
                        importing = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "square.and.arrow.down")
                                .font(.subheadline.weight(.bold))
                            Text("Import Garage Backup")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(tracking.active != nil)
                    .opacity(tracking.active != nil ? 0.45 : 1)
                }
                .padding(14)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))

                if let statusMessage {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color.fuelApproveGreen)
                        Text(statusMessage)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.fuelApproveGreen)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.fuelApproveGreen.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.fuelApproveGreen.opacity(0.45), lineWidth: 1))
                }

                // Danger Zone Card
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        confirmClear = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "trash.fill")
                                .font(.subheadline.weight(.bold))
                            Text("Delete All Garage Data")
                                .font(.subheadline.weight(.bold))
                        }
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Color.red.opacity(colorScheme == .dark ? 0.14 : 0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.red.opacity(0.42), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(tracking.active != nil)
                    .opacity(tracking.active != nil ? 0.45 : 1)

                    Text(tracking.active == nil
                         ? "Permanently removes all vehicles, drives, and fill-ups from this garage."
                         : "Stop your active drive before importing or deleting garage data.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 2)
                }
                .padding(14)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, InstrumentLayout.pageInset)
            .padding(.top, 10)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Backup & Restore")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    pendingImportData = data
                } else {
                    store.error = "Couldn’t read the selected backup file."
                }
            case .failure(let error):
                store.error = error.localizedDescription
            }
        }
        .confirmationDialog("Replace this garage with the selected backup?",
                            isPresented: Binding(get: { pendingImportData != nil }, set: { if !$0 { pendingImportData = nil } }),
                            titleVisibility: .visible) {
            Button("Restore Backup", role: .destructive) {
                if let data = pendingImportData, store.importBackupData(data) {
                    runtime.resetTodayVehicleSelection()
                    runtime.tripsFilter = nil
                    runtime.tripPath = []
                    statusMessage = "Garage backup restored."
                }
                pendingImportData = nil
            }
            Button("Cancel", role: .cancel) { pendingImportData = nil }
        } message: {
            Text("All existing vehicles, trips, and fill-ups in this garage will be replaced.")
        }
        .confirmationDialog("Delete all vehicles, trips, and fill-ups?",
                            isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Delete Everything", role: .destructive) {
                if store.clearAllData() {
                    runtime.resetTodayVehicleSelection()
                    runtime.tripsFilter = nil
                    runtime.tripPath = []
                    statusMessage = "All garage data deleted."
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func summaryTile(title: String, value: String, icon: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
            Text(value)
                .font(.fuelReading(.title3, weight: .bold))
                .lineLimit(1)
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }
}

struct CarPlaySetupGuideView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme

    private var cardBackground: Color {
        colorScheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.106) : Color(.secondarySystemGroupedBackground)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.primary.opacity(0.09)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Hero Overview Card
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Image(systemName: "bolt.car.fill")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Color.fuelInk)
                            .frame(width: 38, height: 38)
                            .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Apple CarPlay Automation")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Text("Auto-start drives & detect fill-ups")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    Text("FuelTrax detects CarPlay disconnects during an active drive automatically, and suggests the local pump price if you reconnect within 10 minutes near a fuel station. Adding Shortcuts below also enables hands-free start reminders when you plug in.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.78))
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.fuelInk, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.fuelYellow.opacity(0.32), lineWidth: 1))

                // Step Card 1
                VStack(alignment: .leading, spacing: 10) {
                    Text("1. When CarPlay Connects")
                        .font(.subheadline.weight(.bold))
                    stepRow("1", "Open the Apple Shortcuts app and tap Automation.")
                    stepRow("2", "Tap + and choose CarPlay → Connects.")
                    stepRow("3", "Select Run Immediately so it runs without asking.")
                    stepRow("4", "Add the FuelTrax action: Show Start Recommendation.")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))

                // Step Card 2
                VStack(alignment: .leading, spacing: 10) {
                    Text("2. When CarPlay Disconnects")
                        .font(.subheadline.weight(.bold))
                    stepRow("1", "In Shortcuts → Automation, tap + and choose CarPlay → Disconnects.")
                    stepRow("2", "Select Run Immediately.")
                    stepRow("3", "Add the FuelTrax action: End Start Recommendation.")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))

                Button {
                    if let url = URL(string: "shortcuts://") { openURL(url) }
                } label: {
                    Label("Open Shortcuts App", systemImage: "arrow.up.forward.app")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, InstrumentLayout.pageInset)
            .padding(.top, 10)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("CarPlay & Shortcuts")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func stepRow(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.caption.weight(.bold))
                .frame(width: 24, height: 24)
                .background(Color.fuelYellow, in: Circle())
                .foregroundStyle(Color.fuelInk)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}
