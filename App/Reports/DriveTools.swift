import SwiftUI
import FuelCore
import FuelReports

struct PlannerView: View {
    @EnvironmentObject private var store: GarageStore
    @State var vehicleID: UUID?
    @State private var distance = ""
    private var km: Double? { ReportFormat.parse(distance).flatMap { $0 >= 0 ? $0 : nil } }
    var body: some View {
        let vehicles = store.vehicles.filter { !$0.archived }
        let vehicle = store.vehicle(vehicleID)
        let price = vehicleID.flatMap { store.price(for: $0, at: .now) }
        let litres = km.flatMap { km in vehicle?.average.map { km * $0 / 100 } }
        Form {
            Text("Choose a car and enter the distance you plan to drive. The estimate uses its saved fuel average and pump price.")
                .font(.subheadline).foregroundStyle(.secondary).listRowBackground(Color.clear)
            Section("Journey") {
                ReportVehiclePicker(vehicles: vehicles, id: $vehicleID, includeAll: false)
                LabeledContent("Distance (km)") {
                    TextField("Required", text: $distance).multilineTextAlignment(.trailing)
                        .accessibilityLabel("Planned distance in kilometres")
                        .keyboardType(.decimalPad).accessibilityIdentifier("plannerDistance")
                }
            }
            if let vehicle {
                Section("Estimated cost") {
                    if let price, let litres {
                        Text(ReportFormat.dollars(litres * price))
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .accessibilityLabel("Estimated fuel cost " + ReportFormat.dollars(litres * price))
                            .accessibilityIdentifier("plannerCost")
                    } else {
                        Text(price == nil ? "Set a fuel price in Garage." :
                                vehicle.average == nil ? "Set a fuel average in Garage." : "Enter a distance to see the fuel cost.")
                            .foregroundStyle(.secondary)
                    }
                    if let litres {
                        LabeledContent("Fuel needed", value: ReportFormat.quantity(litres, unit: "L"))
                    }
                }
                Section("Vehicle settings") {
                    LabeledContent("Fuel average", value: ReportFormat.quantity(vehicle.average, unit: "L/100 km"))
                    LabeledContent("Pump price", value: ReportFormat.quantity(price.map { $0 * 100 }, unit: "c/L"))
                }
            }
        }
        .navigationTitle("Trip Planner")
        .onAppear { if vehicleID == nil || vehicle?.archived == true { vehicleID = vehicles.first?.id } }
    }
}

struct BudgetView: View {
    @EnvironmentObject private var store: GarageStore
    @State var vehicleID: UUID?
    var body: some View {
        let interval = ReportPeriod.month.range(anchor: .now, through: .now)
        let trips = store.trips.filter { interval.contains($0.start) && (vehicleID == nil || vehicleID == $0.vehicleID) }
        Form {
            Text("Choose a car or the whole garage, then set a monthly fuel limit to follow your spending.")
                .font(.subheadline).foregroundStyle(.secondary).listRowBackground(Color.clear)
            Section { ReportVehiclePicker(vehicles: store.vehicles, id: $vehicleID, includeAll: true) }
            BudgetLimit(key: FuelRuntime.testScopedPreferenceKey("fueltrax.budget.\(store.isDemo ? "demo" : "real").\(vehicleID?.uuidString ?? "household")"),
                        totals: TripSummary(trips))
                .id("\(store.isDemo)-\(vehicleID?.uuidString ?? "all")")
        }.navigationTitle("Fuel Budgets")
    }
}

private struct BudgetLimit: View {
    @AppStorage private var limit: Double
    @State private var input: String
    @FocusState private var editingLimit: Bool
    let totals: TripSummary
    init(key: String, totals: TripSummary) {
        let limit = UserDefaults.standard.double(forKey: key)
        _limit = AppStorage(wrappedValue: 0, key)
        _input = State(initialValue: limit > 0 ? ReportFormat.number(limit).replacingOccurrences(of: ",", with: "") : "")
        self.totals = totals
    }
    var body: some View {
        Section {
            LabeledContent("Monthly limit (AUD)") {
                TextField("Amount", text: $input).multilineTextAlignment(.trailing).keyboardType(.decimalPad)
                    .focused($editingLimit).accessibilityIdentifier("budgetLimit")
            }
            Button("Save budget") {
                if let parsed = ReportFormat.parse(input), parsed > 0 {
                    limit = parsed
                    editingLimit = false
                }
            }.disabled((ReportFormat.parse(input) ?? 0) <= 0 || ReportFormat.parse(input) == limit)
            if limit > 0 {
                Button("Remove budget", role: .destructive) { input = ""; limit = 0 }
            }
        } footer: { Text("This limit applies each calendar month to the selected vehicle or household.") }
        Section(Date.now.formatted(.dateTime.month(.wide).year())) {
            LabeledContent("Known trip spend", value: ReportFormat.dollars(totals.cost))
            if limit > 0 {
                LabeledContent("Monthly limit", value: ReportFormat.dollars(limit))
                if let cost = totals.cost {
                    ProgressView(value: min(cost, limit), total: limit)
                        .accessibilityLabel("Monthly budget used")
                        .accessibilityValue((cost / limit).formatted(.percent.precision(.fractionLength(0))))
                    LabeledContent(cost > limit ? "Over budget" : "Remaining", value: ReportFormat.dollars(abs(limit - cost)))
                }
            }
            ReportWarnings(totals: totals)
        }
    }
}

struct CommuteView: View {
    @EnvironmentObject private var store: GarageStore
    @State var vehicleID: UUID?
    private struct Group: Identifiable {
        let name: String
        let trips: [Trip]
        var id: String { name }
    }
    private var groups: [Group] {
        let tagged = store.trips.filter {
            (vehicleID == nil || $0.vehicleID == vehicleID) && !$0.tag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let grouped = Dictionary(grouping: tagged) { $0.tag.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        return grouped.values.filter { $0.count >= 2 }.map { rows in
            let sorted = rows.sorted { $0.start > $1.start }
            return Group(name: sorted[0].tag, trips: sorted)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    var body: some View {
        let groups = self.groups
        List {
            Text("Give repeated journeys the same trip tag to compare their average fuel costs.")
                .font(.subheadline).foregroundStyle(.secondary).listRowBackground(Color.clear)
            ReportVehiclePicker(vehicles: store.vehicles, id: $vehicleID, includeAll: true)
            if groups.isEmpty {
                ContentUnavailableView("No repeated routes", systemImage: "arrow.triangle.swap",
                                       description: Text("Give two or more trips the same tag in their trip receipts."))
            }
            ForEach(groups) { group in
                Section(group.name) {
                    let priced = group.trips.compactMap(\.cost)
                    LabeledContent("Average priced drive", value: ReportFormat.dollars(priced.isEmpty ? nil : priced.reduce(0, +) / Double(priced.count)))
                        .font(.headline).monospacedDigit()
                    ForEach(group.trips) { trip in
                        VStack(alignment: .leading, spacing: 3) {
                            LabeledContent(trip.start.formatted(date: .abbreviated, time: .shortened),
                                           value: trip.cost == nil && trip.price == nil ? "Price needed" : ReportFormat.dollars(trip.cost))
                            Text(ReportFormat.quantity(trip.km, unit: "km") + " · " + ReportFormat.quantity(trip.litres, unit: "L"))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }.accessibilityElement(children: .combine)
                    }
                }
            }
        }.navigationTitle("Commute Comparison")
    }
}

struct LearnMyCarView: View {
    @EnvironmentObject private var store: GarageStore
    @State var vehicleID: UUID?
    @State private var intervalID: UUID?
    @State private var acceptedID: UUID?
    var body: some View {
        let vehicles = store.vehicles.filter { !$0.archived }
        let intervals = vehicleID.map { FullTankInterval.intervals(in: store.fills, for: $0) } ?? []
        let selected = intervals.first { $0.id == intervalID } ?? intervals.first
        List {
            Text("Choose a car to measure its fuel average between two full tanks with odometer readings.")
                .font(.subheadline).foregroundStyle(.secondary).listRowBackground(Color.clear)
            Section {
                ReportVehiclePicker(vehicles: vehicles, id: $vehicleID, includeAll: false)
                    .onChange(of: vehicleID) { _, _ in intervalID = nil; acceptedID = nil }
                if intervals.count > 1 {
                    Picker("Full-to-full interval", selection: Binding(get: { selected?.id }, set: { intervalID = $0 })) {
                        ForEach(intervals) { interval in
                            Text(interval.end.date.formatted(date: .abbreviated, time: .shortened)).tag(Optional(interval.id))
                        }
                    }
                }
            }
            if let selected, var vehicle = store.vehicle(vehicleID) {
                Section("Fuel average") {
                    LabeledContent("Measured average", value: ReportFormat.quantity(selected.average, unit: "L/100 km"))
                        .font(.headline).monospacedDigit()
                    LabeledContent("Current setting", value: ReportFormat.quantity(vehicle.average, unit: "L/100 km"))
                    Button(acceptedID == selected.id ? "Average saved" : "Use for future trips") {
                        vehicle.useMeasuredAverage(selected.average)
                        if store.save(vehicle) { acceptedID = selected.id }
                    }.disabled(acceptedID == selected.id)
                    if vehicle.cityAverage != nil || vehicle.highwayAverage != nil {
                        Text("This also adjusts your saved city and freeway averages by the same proportion. Earlier trips keep their original estimates.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Text("Automatic drives will use this measured average as their baseline. Earlier trips keep their original estimates.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Starting full tank") {
                    LabeledContent(selected.start.date.formatted(date: .abbreviated, time: .shortened),
                                   value: ReportFormat.quantity(selected.start.odometer, unit: "km"))
                }
                Section("Fill-ups in this interval") {
                    ForEach(selected.additions) { fill in
                        VStack(alignment: .leading, spacing: 3) {
                            LabeledContent(fill.full ? "Full tank" : "Partial fill", value: ReportFormat.quantity(fill.litres, unit: "L"))
                            Text(fill.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    LabeledContent("Closing odometer", value: ReportFormat.quantity(selected.end.odometer, unit: "km"))
                    LabeledContent("Distance driven", value: ReportFormat.quantity(selected.distance, unit: "km"))
                    LabeledContent("Fuel added", value: ReportFormat.quantity(selected.litres, unit: "L"))
                }

            } else {
                ContentUnavailableView("Two full tanks needed", systemImage: "fuelpump",
                                       description: Text("Log two full tanks with odometer readings. Record the litres at each fill-up between them, including the final full tank."))
            }
        }
        .navigationTitle("Learn My Car")
        .onAppear { if vehicleID == nil || store.vehicle(vehicleID)?.archived == true { vehicleID = vehicles.first?.id } }
    }
}
