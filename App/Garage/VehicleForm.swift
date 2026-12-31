import FuelCore
import FuelIntegrations
import SwiftUI

private enum VehicleChoice: Hashable {
    case preset(String), custom
}

private enum AppearancePage: String, CaseIterable, Identifiable {
    case finish = "Finish", wheels = "Wheels", gear = "Gear", details = "Details"
    var id: Self { self }
}

struct VehicleForm: View {
    enum Purpose: String, Identifiable {
        case garage, onboarding, appearance
        var id: Self { self }
    }

    let vehicle: Vehicle?
    let purpose: Purpose
    @Environment(\.dismiss) private var dismiss

    init(vehicle: Vehicle? = nil, purpose: Purpose = .garage) {
        self.vehicle = vehicle
        self.purpose = purpose
    }

    var body: some View {
        NavigationStack {
            if let vehicle {
                VehicleConfigurator(vehicle: vehicle, existing: true, purpose: purpose) { dismiss() }
            } else {
                VehicleCatalogue(onboarding: purpose == .onboarding)
                    .navigationDestination(for: VehicleChoice.self) { choice in
                        let preset: VehiclePreset? = switch choice {
                        case .preset(let id): VehiclePresetRegistry.preset(id: id)
                        case .custom: nil
                        }
                        VehicleConfigurator(vehicle: newVehicle(preset), existing: false, purpose: purpose) {
                            dismiss()
                        }
                    }
                    .navigationTitle("Add Car")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    }
            }
        }
    }

    private func newVehicle(_ preset: VehiclePreset?) -> Vehicle {
        guard let preset else { return Vehicle(name: "") }
        return VehiclePresetDefaults.forPreset(preset).makeVehicle(for: preset)
    }
}

private struct VehicleCatalogue: View {
    let onboarding: Bool
    @State private var search = ""

    private var results: [VehiclePreset] {
        let words = search.split(whereSeparator: \.isWhitespace)
        return VehiclePresetRegistry.models.compactMap { model in
            VehiclePresetRegistry.configurations(for: model).first { version in
                let description = [version.manufacturer, version.displayModel, String(version.modelYear),
                                   version.model.replacingOccurrences(of: "LandCruiser ", with: "LC"), version.trims.joined(separator: " ")].joined(separator: " ")
                return words.allSatisfy { description.localizedCaseInsensitiveContains(String($0)) }
            }
        }
    }

    var body: some View {
        List {
            Section {
                NavigationLink(value: VehicleChoice.custom) {
                    Label("Add Another Car", systemImage: "plus")
                }
                .accessibilityIdentifier(onboarding ? "setupCustomCar" : "customCar")
            }
            if !results.isEmpty {
                Section("Vehicle catalogue") {
                    ForEach(results) { model in
                        let versions = VehiclePresetRegistry.configurations(for: model)
                        NavigationLink(value: VehicleChoice.preset(model.id)) {
                            HStack(spacing: 12) {
                                VehicleArtwork(appearance: model.defaultAppearance, size: 78, style: .thumbnail)
                                    .frame(width: 80, height: 52)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(model.manufacturer + " " + (versions.count == 1 ? model.displayModel : model.model))
                                        .font(.headline)
                                    Text(yearsDescription(versions))
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityIdentifier(model.id == VehiclePresetRegistry.prado250.id
                            ? (onboarding ? "setupPradoPreset" : "pradoPreset") : "catalogue." + model.model)
                    }
                }
            } else {
                ContentUnavailableView.search(text: search)
            }
        }
        .searchable(text: $search, prompt: "Make, model or year")
    }

    private func yearsDescription(_ versions: [VehiclePreset]) -> String {
        let years = Set(versions.map(\.modelYear)).sorted()
        let yearText: String
        if let first = years.first, let last = years.last, years.count > 1 && last - first + 1 == years.count {
            yearText = "\(first)–\(last)"
        } else {
            yearText = years.map(String.init).joined(separator: ", ")
        }
        let bodies = Set(versions.map(\.generation)).filter { !$0.isEmpty }.sorted()
        return years.count == 1 && bodies.count > 1 ? yearText + " · " + bodies.joined(separator: " / ") : yearText
    }
}

/// A newly imported file belongs to its editor until the garage has saved its ID.
/// A cancelled sheet or a popped configurator releases every uncommitted import.
final class VehiclePhotoDraft {
    var created: Set<String> = []
    func commit(_ keptID: String?) { if let keptID { created.remove(keptID) } }
    deinit { for id in created { VehiclePhotoFiles.remove(id: id) } }
}

struct VehicleAppearancePage: View {
    let vehicle: Vehicle
    var applyDraft: ((Vehicle) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VehicleConfigurator(vehicle: vehicle, existing: true, purpose: .appearance, applyDraft: applyDraft) { dismiss() }
            .toolbar(.hidden, for: .tabBar)
            .interactiveDismissDisabled()
    }
}

private struct VehicleConfigurator: View {
    @EnvironmentObject private var store: GarageStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var vehicle: Vehicle
    @State private var average: String
    @State private var cityAverage: String
    @State private var highwayAverage: String
    @State private var averageEdited = false
    @State private var fuelEdited = false
    @State private var price = ""
    @State private var priceDate: Date
    @State private var photoDraft = VehiclePhotoDraft()
    @State private var studioSelected = false
    @State private var showTowingPreview = false
    @State private var appearancePage: AppearancePage = .finish
    @State private var saved = false
    @State private var confirmingDiscard = false
    @State private var editingDraft = false
    let applyDraft: ((Vehicle) -> Void)?
    private let original: Vehicle
    let existing: Bool
    let purpose: VehicleForm.Purpose
    let close: () -> Void

    init(vehicle: Vehicle, existing: Bool, purpose: VehicleForm.Purpose, applyDraft: ((Vehicle) -> Void)? = nil, close: @escaping () -> Void) {
        self.existing = existing
        self.purpose = purpose
        self.applyDraft = applyDraft
        self.close = close
        original = vehicle
        _appearancePage = State(initialValue: vehicle.appearance.preset == nil ? .details : .finish)
        _vehicle = State(initialValue: vehicle)
        _average = State(initialValue: editable(vehicle.average))
        _cityAverage = State(initialValue: editable(vehicle.cityAverage))
        _highwayAverage = State(initialValue: editable(vehicle.highwayAverage))
        _priceDate = State(initialValue: existing ? .now : Calendar.current.startOfDay(for: .now))
        _studioSelected = State(initialValue: false)

    }

    private var appearancesVisible: Bool { !existing || purpose != .garage }
    private var fuelVisible: Bool { purpose != .appearance }
    private var valid: Bool {
        guard !vehicle.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        guard fuelVisible else { return true }
        return (average.isEmpty || (numeric(average) ?? 0) > 0)
            && (cityAverage.isEmpty || (numeric(cityAverage) ?? 0) > 0)
            && (highwayAverage.isEmpty || (numeric(highwayAverage) ?? 0) > 0)
            && (price.isEmpty || numeric(price) != nil)
    }

    var body: some View {
        Group {
            if purpose == .appearance {
                appearanceEditor
                    .accessibilityAction(.escape, requestExit)
            } else {
        Form {
            if appearancesVisible {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        VehicleStudioPreview(vehicle: previewVehicle, preferModel: studioSelected,
                                             preferArtwork: vehicle.appearance.isPrado && !studioSelected,
                                             trailer: showTowingPreview && vehicle.appearance.supportsTowingPreview
                                                ? vehicle.appearance.towVisualStyle : nil)
                            .frame(height: 194)
                        if let plate = vehicle.appearance.plateText, !plate.isEmpty {
                            Text(plate.uppercased()).font(.caption.monospaced().weight(.bold))
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 4))
                                .accessibilityLabel("Personalised plate, " + plate)
                        }
                        if let preset = vehicle.appearance.preset {
                            Text("\(preset.manufacturer) \(preset.displayModel)")
                                .font(.title3.weight(.semibold))
                            Text("\(String(preset.modelYear)) · \(preset.id.hasPrefix("us.") ? "US model" : "Australian model")")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 10, trailing: 16))
                    .listRowBackground(Color.clear)
                    if vehicle.appearance.photoID != nil, vehicle.appearance.preset != nil {
                        Picker("Preview", selection: $studioSelected) {
                            Text("My photo").tag(false)
                            Text("Studio preview").tag(true)
                        }.pickerStyle(.segmented)
                    }
                }
                if vehicle.appearance.preset == nil {
                    vehiclePhoto
                }
            }
            if let preset = vehicle.appearance.preset {
                Section {
                    if fuelVisible { configurationSelectors(preset) }
                    if fuelVisible || preset.artworkKey == nil {
                        gradeSelector(preset)
                    } else if let trim = vehicle.appearance.trimID {
                        LabeledContent("Variant", value: trim)
                    }
                    if appearancesVisible { paintSelector(preset) }
                } footer: {
                    if appearancesVisible {
                        Text("Studio models are illustrative. Colours and details may differ from your car.")
                    }
                }
            }
            if appearancesVisible {
                Section {
                    Button("Appearance & customisation") { editingDraft = true }
                        .accessibilityIdentifier("customiseAppearance")
                }
            }
            Section {
                TextField("Nickname", text: $vehicle.name)
                    .textInputAutocapitalization(.words)
                    .accessibilityLabel("Vehicle nickname").accessibilityIdentifier("vehicleName")
                if fuelVisible {
                    if vehicle.appearance.preset?.variants.allSatisfy({ $0.fuelType == "Electric" }) == true {
                        LabeledContent("Powertrain", value: "Electric")
                    } else {
                        Picker("Fuel", selection: Binding(get: { vehicle.fuelType }, set: {
                            vehicle.fuelType = $0
                            fuelEdited = true
                        })) {
                            ForEach(["Diesel", "Petrol", "Petrol hybrid", "LPG", "Ethanol", "Other"], id: \.self) { Text($0) }
                        }
                    }
                    if vehicle.appearance.preset == nil || (existing && vehicle.appearance.presetID == VehiclePresetRegistry.prado250.id) {
                        DisclosureGroup("Make, model & year") {
                            TextField("Make", text: $vehicle.make)
                            TextField("Model", text: $vehicle.model)
                            TextField("Year", text: $vehicle.year).keyboardType(.numberPad)
                        }
                    }
                }
            } header: { Text("Vehicle details") }
            if appearancesVisible && vehicle.appearance.preset != nil {
                vehiclePhoto
            }
            if fuelVisible && vehicle.fuelType != "Electric" { fuelSettings }
        }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(existing ? (purpose == .appearance ? "Customise car" : "Edit vehicle") :
                         (vehicle.appearance.preset.map { "Configure " + VehiclePresetDefaults.forPreset($0).nickname } ?? "Add Another Car"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if purpose != .appearance {
            VStack {
                Button(action: save) {
                    Text(existing ? "Save Changes" : "Add to My Garage")
                        .font(.headline).frame(maxWidth: .infinity)
                }
                .fuelPrimaryAction().disabled(!valid || saved)
                .accessibilityIdentifier("saveVehicle")
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, 20).padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(.bar)
            }
        }
        .toolbar {
            if purpose == .appearance {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Back", systemImage: "chevron.backward", action: requestExit)
                        .accessibilityIdentifier("leaveAppearance")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!appearanceChanged || !valid || saved)
                        .accessibilityIdentifier("saveVehicle")
                }
            } else if existing {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: close) }
            }
        }
        .navigationBarBackButtonHidden(purpose == .appearance)
        .alert("Leave without saving?", isPresented: $confirmingDiscard) {
            Button("Keep editing", role: .cancel) {}
            Button("Leave without saving", role: .destructive, action: close)
        } message: {
            Text("Your changes to this car will be discarded.")
        }
        .fullScreenCover(isPresented: $editingDraft) {
            NavigationStack {
                VehicleAppearancePage(vehicle: vehicle) { draft in
                    if draft.appearance.photoID != vehicle.appearance.photoID, let id = draft.appearance.photoID {
                        photoDraft.created.insert(id)
                    }
                    vehicle.name = draft.name
                    vehicle.appearance = draft.appearance
                    studioSelected = false
                }
            }
        }
        .onChange(of: vehicle.appearance.photoID) { _, _ in studioSelected = false }
    }

    private var appearanceChanged: Bool {
        vehicle.appearance != original.appearance || vehicle.name != original.name
    }

    private func requestExit() {
        if appearanceChanged { confirmingDiscard = true } else { close() }
    }

    private var previewVehicle: Vehicle {
        var copy = vehicle
        if studioSelected || (purpose == .appearance && appearancePage != .details && vehicle.appearance.preset != nil) {
            copy.appearance.photoID = nil
        }
        return copy
    }

    private var appearanceEditor: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(vehicle.appearance.preset?.displayModel ?? vehicle.model)
                        .font(.caption2.weight(.bold)).tracking(1.4)
                        .foregroundStyle(Color.fuelYellow)
                    Spacer()
                    if let preset = vehicle.appearance.preset {
                        Text((vehicle.year.isEmpty ? String(preset.modelYear) : vehicle.year) + " · " + (vehicle.appearance.trimID ?? preset.defaultTrim))
                            .font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.75))
                    }
                }
                .padding(.horizontal, 20).padding(.top, 14)

                VehicleStudioPreview(vehicle: previewVehicle, preferModel: studioSelected,
                                     preferArtwork: vehicle.appearance.preset != nil && !studioSelected,
                                     trailer: showTowingPreview && vehicle.appearance.supportsTowingPreview
                                        ? vehicle.appearance.towVisualStyle : nil)
                    .frame(maxHeight: 172)
                    .environment(\.colorScheme, .dark)
                    .tint(.fuelYellow)
                    .accessibilityIdentifier("appearancePreview")

                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(vehicle.name.isEmpty ? "Your car" : vehicle.name)
                            .font(.title3.weight(.semibold)).lineLimit(1)
                        if vehicle.appearance.preset != nil && appearancePage == .gear && !studioSelected {
                            let count = vehicle.appearance.availableAccessories.filter { vehicle.appearance.has($0) }.count
                            Text(count == 0 ? "Factory look" : "\(count) fitted")
                                .font(.caption).foregroundStyle(.white.opacity(0.72))
                        }
                        if let plate = vehicle.appearance.plateText, !plate.isEmpty {
                            Text(plate.uppercased())
                                .font(.caption.monospaced().weight(.bold))
                                .foregroundStyle(Color.fuelYellow)
                                .accessibilityLabel("Personalised plate, " + plate)
                        }
                    }
                    Spacer(minLength: 8)
                    Text(vehicle.appearance.paint?.name ?? "Custom finish")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.72)).lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 20).padding(.bottom, 14)
            }
            .frame(maxWidth: .infinity)
            .background(Color.fuelInk)

            if vehicle.appearance.preset != nil {
                Picker("Customise", selection: $appearancePage) {
                    ForEach(AppearancePage.allCases) { page in
                        Text(page.rawValue).tag(page)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(Color(uiColor: .systemGroupedBackground))
                .sensoryFeedback(.selection, trigger: appearancePage)
            }

            Form {
                if appearancePage == .finish { appearanceFinish }
                if appearancePage == .wheels { appearanceWheels }
                if appearancePage == .gear && vehicle.appearance.preset != nil { appearanceGear }
                if appearancePage == .details { appearanceDetails }
            }
        }
        .toolbarBackground(Color.fuelInk, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    @ViewBuilder private var appearanceFinish: some View {
        if let preset = vehicle.appearance.preset {
            Section("Paint") {
                if vehicle.appearance.isPrado { gradeSelector(preset) }
                paintSelector(preset, preferStudioOnChange: false)
            }
        }
        Section("Exterior details") {
            Picker("Window tint", selection: Binding(get: { vehicle.appearance.glassTintID ?? "light" },
                                                     set: { vehicle.appearance.glassTintID = $0 })) {
                Text("Light").tag("light")
                Text("Medium").tag("medium")
                Text("Dark").tag("dark")
            }
            .accessibilityIdentifier("windowTint")
            if vehicle.appearance.isPrado {
                Picker("Headlights", selection: Binding(get: { vehicle.appearance.lampStyleID ?? "clear" },
                                                       set: { vehicle.appearance.lampStyleID = $0 })) {
                    Text("Clear").tag("clear")
                    Text("Smoked").tag("smoked")
                }
                Picker("Trim finish", selection: Binding(get: { vehicle.appearance.trimFinishID ?? "accent" },
                                                         set: { vehicle.appearance.trimFinishID = $0 })) {
                    Text("Accent colour").tag("accent")
                    Text("Black").tag("black")
                    Text("Silver").tag("silver")
                }
            }
            Toggle("Bonnet stripe", isOn: Binding(get: { vehicle.appearance.bonnetStripe == true },
                                                  set: { vehicle.appearance.bonnetStripe = $0 }))
        }
        Section("Accent finish") {
            HStack(spacing: 12) {
                ForEach([0x303337, 0xB8BABC, 0xA77836, 0xA6372C, 0xF4C540] as [UInt32], id: \.self) { shade in
                    Button {
                        vehicle.appearance.accentRGB = shade
                    } label: {
                        Circle().fill(Color(swatch: shade))
                            .frame(width: 36, height: 36)
                            .overlay { Circle().strokeBorder(.primary.opacity(0.3), lineWidth: 1) }
                            .padding(4)
                            .overlay {
                                Circle().strokeBorder(Color.fuelAction,
                                    lineWidth: vehicle.appearance.accentRGB == shade ? 2 : 0)
                            }
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Accent colour \(String(format: "%06X", shade))")
                    .accessibilityAddTraits(vehicle.appearance.accentRGB == shade ? .isSelected : [])
                }
            }
            if vehicle.appearance.accentRGB != nil {
                Button("Restore factory accent") { vehicle.appearance.accentRGB = nil }
            }
        }
    }

    @ViewBuilder private var appearanceWheels: some View {
        Section("Wheel finish") {
            Picker("Wheel colour", selection: Binding(get: { vehicle.appearance.wheelStyleID ?? "silver" },
                                                      set: { vehicle.appearance.wheelStyleID = $0 })) {
                Text("Silver").tag("silver")
                Text("Dark").tag("dark")
                Text("Bronze").tag("bronze")
            }
            .accessibilityIdentifier("wheelColour")
            if vehicle.appearance.sportRimAsset != nil {
                Picker("Rim design", selection: Binding(get: { vehicle.appearance.wheelDesignID ?? "factory" },
                                                       set: { vehicle.appearance.wheelDesignID = $0 })) {
                    Text("Factory").tag("factory")
                    Text(vehicle.appearance.preset?.model == "Golf GTI" ? "Machined blade" : "Split spoke").tag("sport")
                }
            }
        }
        if vehicle.appearance.isPrado {
            Section("Wheels & tyres") {
                Picker("Rim design", selection: Binding(get: { vehicle.appearance.wheelDesignID ?? "five-spoke" },
                                                         set: { vehicle.appearance.wheelDesignID = $0 })) {
                    Text("Five spoke").tag("five-spoke")
                    Text("Multi spoke").tag("multi-spoke")
                    Text("Off-road look").tag("beadlock")
                }
                .accessibilityIdentifier("rimDesign")
                Picker("Wheel size", selection: Binding(get: { vehicle.appearance.wheelDiameterID ?? (vehicle.appearance.pradoPremiumWheels ? "20" : "18") },
                                                        set: { vehicle.appearance.wheelDiameterID = $0 })) {
                    Text("17 inch").tag("17")
                    Text("18 inch").tag("18")
                    Text("20 inch").tag("20")
                }
                Picker("Tyres", selection: Binding(get: { vehicle.appearance.tyreStyleID ?? (vehicle.appearance.pradoAllTerrainTyres ? "all-terrain" : "road") },
                                                  set: { vehicle.appearance.tyreStyleID = $0 })) {
                    Text("Road").tag("road")
                    Text("All terrain").tag("all-terrain")
                }
                Picker("Ride height", selection: Binding(get: { vehicle.appearance.rideHeightID ?? "standard" },
                                                         set: { vehicle.appearance.rideHeightID = $0 })) {
                    Text("Standard").tag("standard")
                    Text("Raised look").tag("lifted")
                }
            }
        }
    }

    private var appearanceGear: some View {
        Group {
            if vehicle.appearance.supportsTowingPreview {
                Section("Towing") {
                    ForEach([false, true], id: \.self) { caravan in
                        NavigationLink {
                            TowingModelPage(caravan: caravan, vehicle: $vehicle)
                                .onChange(of: vehicle.appearance) { _, _ in showTowingPreview = true }
                        } label: {
                            HStack {
                                Text(caravan ? "Caravan" : "Trailer")
                                Spacer()
                                if vehicle.appearance.towVisualStyle.isCaravan == caravan {
                                    Text(vehicle.appearance.towVisualStyle.title)
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityIdentifier(caravan ? "openCaravan" : "openTrailer")
                    }
                    Toggle("Preview towing setup", isOn: $showTowingPreview)
                }
            }
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), spacing: 10)], spacing: 10) {
                    ForEach(vehicle.appearance.availableAccessories) { accessory in
                        let selected = vehicle.appearance.has(accessory)
                        Button {
                            withAnimation(reduceMotion ? .easeOut(duration: 0.12) :
                                .spring(response: 0.36, dampingFraction: 0.78)) {
                                setAccessory(accessory, enabled: !selected)

                            }
                        } label: {
                            HStack(spacing: 9) {
                                Image(systemName: accessorySymbol(accessory))
                                    .font(.body.weight(.medium))
                                    .frame(width: 22)
                                    .foregroundStyle(selected ? Color.fuelAction : .secondary)
                                Text(accessory.title)
                                    .font(.subheadline.weight(selected ? .semibold : .regular))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption).foregroundStyle(Color.fuelAction)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                            .padding(.horizontal, 11)
                            .background(selected ? Color.fuelAction.opacity(0.11) : Color(uiColor: .secondarySystemGroupedBackground),
                                        in: RoundedRectangle(cornerRadius: 12))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(selected ? Color.fuelAction.opacity(0.55) : Color.primary.opacity(0.12), lineWidth: 1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(accessory.title)
                        .accessibilityValue(selected ? "Selected" : "Not selected")
                        .accessibilityIdentifier((vehicle.appearance.isPrado ? "pradoAccessory." : "vehicleAccessory.") + accessory.rawValue)
                    }
                }
                .padding(.vertical, 4)
                .sensoryFeedback(.selection, trigger: vehicle.appearance.accessories)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowBackground(Color.clear)
            } header: { Text("Accessories") }

        }
    }

    private var appearanceDetails: some View {
        Group {
            Section("Your car") {
                TextField("Nickname", text: $vehicle.name)
                    .textInputAutocapitalization(.words)
                    .accessibilityLabel("Vehicle nickname").accessibilityIdentifier("vehicleName")
                TextField("Personalised plate", text: Binding(get: { vehicle.appearance.plateText ?? "" },
                                                             set: { vehicle.appearance.plateText = String($0.prefix(8)).uppercased() }))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("vehiclePlate")
            }
            vehiclePhoto
            if vehicle.appearance.isPrado || (vehicle.appearance.preset != nil && vehicle.appearance.photoID != nil) {
                Section("Preview source") {
                    Picker("Preview", selection: $studioSelected) {
                        Text(vehicle.appearance.photoID == nil ? "Illustration" : "My photo").tag(false)
                        Text("Studio model").tag(true)
                    }.pickerStyle(.segmented)
                }
            }
        }
    }

    private func accessorySymbol(_ accessory: VehicleAccessory) -> String {
        switch accessory {
        case .surfboard: "water.waves"
        case .spareCover: "circle.circle"
        case .spoiler: "car.side.rear.open"
        case .canopy: "shippingbox"
        case .drivingLights: "light.beacon.max"
        case .roofBox: "shippingbox"
        case .kayak: "water.waves"
        case .mirrorCaps: "car.side"
        case .towingMirrors: "car.side"
        case .bullBar: "shield.lefthalf.filled"
        case .roofRack: "rectangle.topthird.inset.filled"
        case .snorkel: "wind"
        case .sideSteps: "figure.walk"
        case .roofBasket: "shippingbox"
        case .lightBar: "light.beacon.max"
        case .awning: "sun.max"
        case .rearLadder: "figure.stairs"
        case .spareWheel: "circle.circle"
        case .towHitch: "link"
        }
    }

    private func setAccessory(_ accessory: VehicleAccessory, enabled: Bool) {
        var choices = vehicle.appearance.accessories
        if enabled && accessory == .kayak { choices.remove(VehicleAccessory.roofBox.rawValue) }
        if enabled && accessory == .roofBox { choices.remove(VehicleAccessory.kayak.rawValue) }
        if enabled { choices.insert(accessory.rawValue) }
        else { choices.remove(accessory.rawValue) }
        vehicle.appearance.pradoAccessories = choices == original.appearance.accessories
            ? original.appearance.pradoAccessories : choices
        if accessory == .roofRack {
            vehicle.appearance.roofRack = enabled == original.appearance.has(.roofRack)
                ? original.appearance.roofRack : enabled
        }
    }

    private var vehiclePhoto: some View {
        Section("Vehicle photo") {
            VehiclePhotoEditor(photoID: $vehicle.appearance.photoID) { id in photoDraft.created.insert(id) }
        }
    }

    private func gradeSelector(_ preset: VehiclePreset) -> some View {
        Picker(preset.artworkKey == nil ? "Trim" : "Variant", selection: Binding(get: { vehicle.appearance.trimID }, set: {
            select(preset, trim: $0)
        })) {
            if preset.artworkKey == nil || vehicle.appearance.trimID == nil { Text("Unspecified").tag(nil as String?) }
            ForEach(preset.trims, id: \.self) { Text($0).tag(Optional($0)) }
        }
        .accessibilityIdentifier("vehicleTrim")
    }

    @ViewBuilder private func configurationSelectors(_ preset: VehiclePreset) -> some View {
        let family = VehiclePresetRegistry.configurations(for: preset)
        let years = Set(family.map(\.modelYear)).sorted(by: >)
        if years.count > 1 {
            Picker("Model year", selection: Binding(get: { preset.modelYear }, set: { year in
                let choices = family.filter { $0.modelYear == year }
                if let next = choices.first(where: { $0.generation == preset.generation }) ?? choices.first {
                    changeConfiguration(to: next)
                }
            })) {
                ForEach(years, id: \.self) { Text(String($0)).tag($0) }
            }
            .accessibilityIdentifier("vehicleYear")
        }
        let versions = family.filter { $0.modelYear == preset.modelYear }
        if versions.count > 1 {
            Picker(preset.model == "Q5" ? "Series" : "Body style", selection: Binding(get: { preset.id }, set: { id in
                if let next = versions.first(where: { $0.id == id }) { changeConfiguration(to: next) }
            })) {
                ForEach(versions) { Text($0.generation).tag($0.id) }
            }
            .accessibilityIdentifier("vehicleBody")
        }
    }

    private func changeConfiguration(to preset: VehiclePreset) {
        let trim = vehicle.appearance.trimID.flatMap { preset.trims.contains($0) ? $0 : nil }
        select(preset, trim: trim ?? preset.defaultTrim)
    }

    private func select(_ preset: VehiclePreset, trim: String?) {
        let oldPreset = vehicle.appearance.preset
        let oldTrim = vehicle.appearance.trimID
        guard oldPreset?.id != preset.id || oldTrim != trim else { return }
        vehicle.appearance.presetID = preset.id
        vehicle.appearance.trimID = trim
        if oldPreset?.id != preset.id {
            vehicle.make = preset.manufacturer
            vehicle.model = preset.displayModel
            vehicle.year = String(preset.modelYear)
        }
        let paints = preset.availablePaints(for: trim)
        if let selected = vehicle.appearance.paintID, !paints.contains(where: { $0.id == selected }) {
            vehicle.appearance.paintID = paints.first?.id
        }
        if vehicle.appearance.photoID == nil { studioSelected = !vehicle.appearance.isPrado }
        let defaults = VehiclePresetDefaults.forPreset(preset, trim: trim)
        if !existing {
            if !averageEdited {
                average = editable(defaults.average)
                cityAverage = editable(defaults.cityAverage)
                highwayAverage = editable(defaults.highwayAverage)
            }
            if !fuelEdited { vehicle.fuelType = defaults.fuelType }
            if vehicle.towCapacityKG == nil { vehicle.towCapacityKG = defaults.towCapacityKG }
        } else if fuelVisible, !fuelEdited, let oldPreset,
                  vehicle.fuelType == VehiclePresetDefaults.forPreset(oldPreset, trim: oldTrim).fuelType {
            vehicle.fuelType = defaults.fuelType
        }
    }

    private func paintSelector(_ preset: VehiclePreset, preferStudioOnChange: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            LabeledContent("Exterior colour", value: vehicle.appearance.paint?.name ?? "Unspecified")
                .accessibilityIdentifier("vehiclePaintLabel")
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(preset.availablePaints(for: vehicle.appearance.trimID)) { paint in
                        let selected = paint.id == vehicle.appearance.paintID
                        Button {
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                                vehicle.appearance.paintID = paint.id
                                if preferStudioOnChange { studioSelected = true }
                            }
                        } label: {
                            ZStack {
                                Circle().fill(Color(swatch: paint.swatchRGB)).frame(width: 29, height: 29)
                                    .overlay { Circle().strokeBorder(.primary.opacity(0.30), lineWidth: 1) }
                                if selected { Circle().strokeBorder(.primary, lineWidth: 2).frame(width: 37, height: 37) }
                            }
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(paint.name)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("paint." + paint.id)
                    }
                }
            }.scrollIndicators(.hidden)
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder private var fuelSettings: some View {
        Section {
            UnitField(label: "Fuel average", text: Binding(get: { average }, set: {
                average = $0
                averageEdited = true
            }), unit: "L/100 km", id: "vehicleAverage")
            if purpose == .garage {
                UnitField(label: "City average", text: $cityAverage, unit: "L/100 km")
                UnitField(label: "Highway/Freeway average", text: $highwayAverage, unit: "L/100 km")
                UnitField(label: existing ? "New price" : "Pump price", text: $price, unit: "c/L", id: "vehiclePrice")
                if !price.isEmpty { DatePicker("Price effective from", selection: $priceDate, in: ...Date()) }
            }
        } footer: {
            if let preset = vehicle.appearance.preset {
                if let estimate = VehiclePresetDefaults.forPreset(preset, trim: vehicle.appearance.trimID).average {
                    Text("The published combined figure is \(FuelFormat.number(estimate, digits: 2)) L/100 km. You can enter your dash average.")
                } else {
                    Text("Enter the average from your dash to estimate fuel use for this variant.")
                }
            }
            if purpose == .garage {
                Text("Enter your city and highway averages from your dash. An empty field uses the combined average.")
                Text("A new pump price applies from the date you choose. Saved trips keep their original price.")
            }
        }
        Section {
            Picker("Fuel measurement", selection: $vehicle.mode) {
                ForEach(TrackingMode.allCases, id: \.self) { Text($0.rawValue) }
            }
        } footer: {
            if vehicle.mode == .dongle {
                Text("Pair the adapter in Garage. Vehicle readings take priority. FuelTrax estimates gaps when it has enough data.")
            } else if vehicle.usesHybridPowertrain {
                Text("FuelTrax uses distance and your fuel average. A paired adapter can tell when the petrol engine runs at a stop.")
            } else if ["Petrol", "Diesel"].contains(vehicle.fuelType) {
                Text("FuelTrax uses your fuel average while moving and estimates idling fuel at GPS-detected stops.")
            } else {
                Text("FuelTrax uses distance and your fuel average.")
            }
        }
    }

    private func save() {
        guard valid, !saved else { return }
        var result = vehicle
        result.name = result.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let applyDraft {
            applyDraft(result)
            photoDraft.commit(result.appearance.photoID)
            saved = true
            close()
            return
        }
        if existing {
            // Merge into the current record to preserve unrelated settings changed since presentation.
            guard var current = store.vehicle(vehicle.id) else { return }
            current.name = result.name
            if appearancesVisible {
                current.appearance = result.appearance
            } else if original.appearance != result.appearance {
                current.appearance.presetID = result.appearance.presetID
                current.appearance.trimID = result.appearance.trimID
                current.appearance.paintID = result.appearance.paintID
            }
            if fuelVisible {
                current.fuelType = result.fuelType
                current.make = result.make
                current.model = result.model
                current.year = result.year
                current.mode = result.mode
                if average != editable(original.average) { current.average = numeric(average) }
                current.cityAverage = numeric(cityAverage)
                current.highwayAverage = numeric(highwayAverage)
            }
            result = current
        } else {
            result.average = numeric(average)
            result.cityAverage = numeric(cityAverage)
            result.highwayAverage = numeric(highwayAverage)
        }
        let entry = numeric(price).map { FillUp(vehicleID: result.id, date: priceDate, centsPerLitre: $0) }
        guard store.save(result, priceEntry: entry) else { return }
        saved = true
        photoDraft.commit(result.appearance.photoID)
        close()
    }
}

private extension Color {
    init(swatch rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
}

private struct TowingModelPage: View {
    let caravan: Bool
    @Binding var vehicle: Vehicle
    @Environment(\.dynamicTypeSize) private var dynamicType

    private var appearance: VehicleAppearance { vehicle.appearance }
    private var illustrated: Vehicle {
        var copy = vehicle
        copy.appearance.photoID = nil
        return copy
    }
    private var chosen: TowVisualStyle { appearance.towVisualStyle }
    private var paint: TowPaint { appearance.towPaint ?? .factory }

    var body: some View {
        VStack(spacing: 0) {
            if chosen.isCaravan == caravan {
                GeometryReader { proxy in
                    TowingConvoyArtwork(vehicle: illustrated, height: proxy.size.height, width: proxy.size.width)
                }
                .frame(height: 108)
                .background(Color.fuelInk)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicType.isAccessibilitySize ? 240 : 144), spacing: 12)], spacing: 12) {
                        ForEach(TowVisualStyle.allCases.filter { $0.isCaravan == caravan }) { model in
                            let selected = chosen == model
                            Button {
                                vehicle.appearance.towVisualStyleID = model.rawValue
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    TowBodyArtwork(style: model, prado: false, paint: selected ? paint : nil,
                                                   rim: selected ? appearance.towRim : nil)
                                        .frame(maxWidth: .infinity).frame(height: 48)
                                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                                        Text(model.title).font(.subheadline.weight(.semibold))
                                        Spacer(minLength: 0)
                                        if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.fuelAction) }
                                    }
                                }
                                .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
                                .overlay { if selected { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.fuelAction, lineWidth: 2) } }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(model.title)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .accessibilityIdentifier("towModel." + model.rawValue)
                        }
                    }
                    if chosen.isCaravan == caravan {
                        VStack(alignment: .leading, spacing: 8) {
                            LabeledContent("Body colour", value: paint.rawValue)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44, maximum: 52))], alignment: .leading) {
                                ForEach(TowPaint.allCases, id: \.self) { colour in
                                    Button {
                                        vehicle.appearance.towPaint = colour == .factory ? nil : colour
                                    } label: {
                                        Circle().fill(colour.bodyColour)
                                            .overlay { Circle().strokeBorder(.gray.opacity(0.65)) }
                                            .padding(5)
                                            .overlay { if colour == paint { Circle().strokeBorder(Color.fuelAction, lineWidth: 2) } }
                                            .frame(width: 44, height: 44)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(colour.rawValue)
                                    .accessibilityAddTraits(paint == colour ? .isSelected : [])
                                    .accessibilityIdentifier("towPaint." + colour.rawValue)
                                }
                            }
                            Divider()
                            LabeledContent("Wheel rims") {
                                Picker("Wheel rims", selection: Binding(get: { appearance.towRim ?? .factory }, set: {
                                    vehicle.appearance.towRim = $0 == .factory ? nil : $0
                                })) {
                                    ForEach(TowRim.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                                }
                                .pickerStyle(.menu).labelsHidden()
                                .accessibilityValue((appearance.towRim ?? .factory).rawValue)
                                .accessibilityIdentifier("towRim")
                            }
                        }
                        .padding(16)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
                    }
                }
                .padding(16)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .toolbarBackground(Color.fuelInk, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .navigationTitle(caravan ? "Caravan" : "Trailer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}
