import SwiftUI
import FuelCore

private enum GarageSetupSheet: Identifiable {
    case chooseCar, editCar(Vehicle), confirmAverages

    var id: String {
        switch self {
        case .chooseCar: "choose"
        case .editCar(let vehicle): vehicle.id.uuidString
        case .confirmAverages: "averages"
        }
    }
}

struct OnboardingGarageStep: View {
    @EnvironmentObject private var runtime: FuelRuntime
    @EnvironmentObject private var store: GarageStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var sheet: GarageSetupSheet?
    let onContinue: () -> Void
    let onSkip: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Set up your car")
                        .font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Text("Your car’s fuel average helps estimate the cost of each drive.")
                        .foregroundStyle(.secondary)
                }
                if !store.activeVehicles.isEmpty {
                    let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top),
                                        count: typeSize.isAccessibilitySize ? 1 : 2)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                        ForEach(store.activeVehicles) { car in
                            Button { sheet = .editCar(car) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    VehicleArtwork(vehicle: car, size: 84, style: .hero)
                                        .frame(maxWidth: .infinity)
                                    Text(car.name).font(.headline)
                                    Text(car.year.isEmpty ? car.fuelType : "\(car.year) · \(car.fuelType)")
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 15))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("setupCar." + car.name)
                            .accessibilityHint("Edit this car")
                        }
                    }
                    Button("Add Car", systemImage: "plus") { sheet = .chooseCar }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("setupAddCar")
                }
                CarPlayAutoStartToggle(preferenceKey: runtime.carPlayAutoStartKey)
            }
            .frame(maxWidth: 550, alignment: .leading)
            .padding(.horizontal, 24).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if store.activeVehicles.isEmpty {
                SetupActions(primary: "Add Car", continueID: "setupAddCar", later: "Set up later", laterID: "setupCarsLater",
                             onContinue: { sheet = .chooseCar }, onLater: onSkip)
            } else {
                SetupActions(continueID: "setupCarsContinue", later: "Set up later", laterID: "setupCarsLater",
                             onContinue: { sheet = .confirmAverages }, onLater: onSkip)
            }
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .chooseCar: VehicleForm(purpose: .onboarding)
            case .editCar(let car): VehicleForm(vehicle: car, purpose: .onboarding)
            case .confirmAverages:
                AverageConfirmation {
                    sheet = nil
                    onContinue()
                }
            }
        }
    }
}

private struct AverageConfirmation: View {
    @EnvironmentObject private var store: GarageStore
    @Environment(\.dismiss) private var dismiss
    @State private var editCar: Vehicle?
    let confirm: () -> Void

    private func averageText(_ average: Double) -> String {
        FuelFormat.number(average, digits: 3) + " L/100 km"
    }

    private var actionTitle: String {
        if store.activeVehicles.allSatisfy({ $0.average == nil }) { return "Continue" }
        return store.activeVehicles.count == 1 ? "Use this estimate" : "Use these estimates"
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.activeVehicles) { car in
                    Section {
                        LabeledContent("Fuel average", value: car.average.map(averageText) ?? "Not set")
                        Button("Edit average") { editCar = car }
                            .accessibilityIdentifier("setupEditAverage." + car.name)
                            .accessibilityHint("Edit the fuel average for " + car.name)
                    } header: {
                        Text(car.name)
                    } footer: {
                        if car.average == nil {
                            Text("Add an average to estimate how much fuel this car uses.")
                        } else if car.id == store.activeVehicles.last?.id {
                            Text("Use the published estimate or enter the average shown on your dash.")
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                SetupActions(primary: actionTitle, continueID: "setupUseEstimate", onContinue: confirm)
            }
            .navigationTitle(store.activeVehicles.count == 1 ? "Fuel average" : "Fuel averages")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Back") { dismiss() } } }
            .sheet(item: $editCar) { OnboardingAverageEditor(vehicle: $0) }
        }
    }
}

private struct OnboardingAverageEditor: View {
    @EnvironmentObject private var store: GarageStore
    @Environment(\.dismiss) private var dismiss
    let vehicle: Vehicle
    @State private var average: String

    init(vehicle: Vehicle) {
        self.vehicle = vehicle
        _average = State(initialValue: editable(vehicle.average))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(vehicle.name) {
                    UnitField(label: "Fuel average", text: $average, unit: "L/100 km", id: "vehicleAverage")
                }
            }
            .navigationTitle("Edit average for this car").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard var car = store.vehicle(vehicle.id) else { return }
                        car.average = numeric(average)
                        if store.save(car) { dismiss() }
                    }
                    .disabled(!average.isEmpty && (numeric(average) ?? 0) <= 0)
                    .accessibilityIdentifier("saveAverage")
                }
            }
        }
    }
}

struct OnboardingFuelPriceStep: View {
    @EnvironmentObject private var store: GarageStore
    @EnvironmentObject private var state: OnboardingState
    @FocusState private var focusedVehicle: UUID?
    let onContinue: () -> Void

    private func entry(for id: UUID) -> String {
        state.priceDrafts[id.uuidString] ?? editable(store.centsPerLitre(for: id, at: .now))
    }

    private var valid: Bool {
        store.activeVehicles.allSatisfy { car in
            let text = entry(for: car.id)
            return text.isEmpty || numeric(text) != nil
        }
    }

    private func save() {
        guard valid else { return }
        var prices = [UUID: Double]()
        for car in store.activeVehicles {
            if let draft = state.priceDrafts[car.id.uuidString], let cents = numeric(draft) {
                prices[car.id] = cents
            }
        }
        guard store.saveOnboardingPrices(prices) else { return }
        advance()
    }

    private func advance() {
        focusedVehicle = nil
        state.priceDrafts.removeAll()
        onContinue()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("What’s the cost of fuel?")
                    .font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                ForEach(store.activeVehicles) { car in
                    priceEntry(for: car)
                }
            }
            .frame(maxWidth: 550, alignment: .leading)
            .padding(.horizontal, 24).padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SetupActions(continueID: "setupPricesContinue", later: "I’ll add it later", laterID: "setupPricesLater",
                         isValid: valid, onContinue: save, onLater: advance)
        }
        .onAppear {
            if store.activeVehicles.isEmpty { onContinue() }
        }
    }

    private func priceEntry(for car: Vehicle) -> some View {
        let text = entry(for: car.id)
        return VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text(car.name).font(.headline)
                    Spacer()
                    Text(car.fuelType).font(.subheadline).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading) {
                    Text(car.name).font(.headline)
                    Text(car.fuelType).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("Enter price", text: Binding(
                    get: { entry(for: car.id) },
                    set: { state.priceDrafts[car.id.uuidString] = $0 }
                ))
                .keyboardType(.decimalPad)
                .focused($focusedVehicle, equals: car.id)
                .font(.largeTitle.bold()).monospacedDigit()
                .accessibilityLabel("Pump price for \(car.name), cents per litre")
                .accessibilityIdentifier("setupPrice." + car.name)
                Text("c/L").font(.title2.weight(.semibold)).foregroundStyle(.secondary)
            }
            if let cents = numeric(text) {
                let dollars = (cents / 100).formatted(.number.locale(Locale(identifier: "en_AU")).precision(.fractionLength(2...6)))
                Text(FuelFormat.number(cents, digits: 4) + " c/L = A$" + dollars + "/L")
                    .font(.subheadline).monospacedDigit()
                    .accessibilityIdentifier("setupConversion." + car.name)
            } else if !text.isEmpty {
                Label("Enter a price of zero or more in cents per litre.", systemImage: "exclamationmark.circle")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Divider() }
    }
}

struct SetupActions: View {
    var primary = "Continue"
    let continueID: String
    var later: String?
    var laterID: String?
    var isValid = true
    let onContinue: () -> Void
    var onLater: (() -> Void)?

    var body: some View {
        VStack(spacing: 4) {
            Button(action: onContinue) {
                Text(primary).font(.headline).frame(maxWidth: .infinity)
            }
            .fuelPrimaryAction()
            .disabled(!isValid)
            .accessibilityIdentifier(continueID)
            if let later, let onLater {
                Button(later, action: onLater)
                    .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                    .accessibilityIdentifier(laterID ?? later)
            }
        }
        .frame(maxWidth: 550)
        .padding(.horizontal, 24).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(.background)
    }
}
