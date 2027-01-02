import SwiftUI
import FuelCore

struct TripDetail: View {
    let id: UUID
    @EnvironmentObject var store: GarageStore
    var body: some View {
        if let trip = store.trips.first(where: { $0.id == id }) {
            Receipt(trip: trip).id(id)
        } else {
            ContentUnavailableView("Trip unavailable", systemImage: "receipt")
        }
    }
}

struct Receipt: View {
    let trip: Trip
    private let isExample: Bool
    private let route: ReceiptRoute
    @Environment(\.tourLandmarks) private var tour
    @EnvironmentObject private var store: GarageStore
    @Environment(\.dismiss) private var dismiss
    @State private var distanceEdit: String?
    @State private var fuelEdit: String?
    @State private var tagEdit: String?
    @State private var editingPrice = false
    @State private var price = ""
    @State private var reassign = false
    @State private var delete = false
    @State private var expandedMap = false
    @State private var showEditAndDetails = false
    @State private var savedRevision = 0
    @State private var didApplyMagicFix = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(trip: Trip, isExample: Bool = false) {
        self.trip = trip
        self.isExample = isExample
        self.route = ReceiptRoute(trip.route)
    }

    /// Only touched fields become overrides. The unedited fuel field follows distance-based estimates live.
    private var edited: Trip {
        var result = trip
        if let distanceEdit { result.manualKM = numeric(distanceEdit) }
        if let fuelEdit { result.manualLitres = numeric(fuelEdit) }
        if let tagEdit { result.tag = tagEdit.trimmingCharacters(in: .whitespacesAndNewlines) }
        return result
    }

    private var hasValidEdits: Bool {
        ![distanceEdit, fuelEdit].compactMap { $0 }.contains { !$0.isEmpty && numeric($0) == nil }
    }
    private var hasEdit: Bool { distanceEdit != nil || fuelEdit != nil || tagEdit != nil }
    private var canSave: Bool { !isExample && hasEdit && hasValidEdits }

    private var summary: ReceiptSummary {
        let car = store.vehicle(trip.vehicleID)
        return ReceiptSummary(trip: edited, vehicle: isExample ? tour?.exampleVehicleName : car?.name,
                              isDemo: store.isDemo, appearance: isExample ? tour?.exampleAppearance : car?.appearance)
    }

    // Keep recorded precision in Trip. Rounding here only determines the resting text in the editor.
    private func fieldValue(_ value: Double?) -> String {
        value?.formatted(.number.locale(Locale(identifier: "en_AU")).grouping(.never).precision(.fractionLength(0...3))) ?? ""
    }

    var body: some View {
        ScrollViewReader { scroll in
            receiptList.onChange(of: savedRevision) {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.22)) {
                    scroll.scrollTo("receiptSummary", anchor: .top)
                }
            }
        }
    }

    private var receiptList: some View {
        let receipt = summary
        return List {
            Section {
                SignatureTripReceipt(receipt: receipt, isExample: isExample)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .id("receiptSummary")
            }
            if !isExample {
                Section {
                    TripReceiptSplitCard(trip: edited, vehicleName: receipt.vehicle)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                if !neededFixes.isEmpty || didApplyMagicFix {
                    Section {
                        magicFixesCard
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }
            }
            if trip.drivingCondition == .manualInput && trip.litres == nil {
                Section("Enter fuel used") {
                    Text("Enter the litres used to calculate this drive’s fuel cost.")
                        .foregroundStyle(.secondary)
                    UnitField(label: "Fuel used", text: Binding(
                        get: { fuelEdit ?? fieldValue(edited.litres) },
                        set: { if $0 != (fuelEdit ?? fieldValue(edited.litres)) { fuelEdit = $0 } }
                    ), unit: "L", id: "receiptL", showsEditButton: true)
                    .tourTarget(.receiptLitres)
                    if hasEdit {
                        Button("Save changes", action: applyEdits)
                            .disabled(!canSave).accessibilityIdentifier("saveCorrections")
                    }
                }
            }
            if !route.segments.isEmpty {
                Section("Saved route") {
                    ReceiptRouteMap(route: route, expanded: false).frame(height: 165)
                        .listRowInsets(EdgeInsets())
                    if !isExample {
                        Button { expandedMap = true } label: {
                            Label("Expand map", systemImage: "arrow.up.left.and.arrow.down.right")
                        }
                        .accessibilityIdentifier("receiptExpandMap")
                    }
                }
            }
            if !isExample {
                Section {
                    Button {
                        showEditAndDetails = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .frame(width: 28, height: 28)
                                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Edit & Details")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text("Measurements, stats, price, vehicle & calculation")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("receiptEditAndDetails")

                    if trip.needsReview, trip.vehicleID != nil {
                        Button("Confirm this drive") {
                            var confirmed = trip
                            confirmed.needsReview = false
                            store.save(confirmed)
                        }
                    }
                }
            } else {
                Section("Trip statistics") { ReceiptStatistics(receipt: receipt) }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .keepTourTargetVisible(.receiptDistance)
        .navigationTitle("Trip receipt").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isExample {
                ToolbarItemGroup(placement: .keyboard) {
                    Text(receipt.cost)
                        .font(.headline.monospacedDigit())
                        .accessibilityLabel("Trip cost, " + receipt.cost)
                        .accessibilityIdentifier("receiptEditingCost")
                    Spacer()
                    Button("Done", action: endEditing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    let item = SharedReceiptImage(receipt: receipt)
                    ShareLink(item: item, preview: SharePreview("FuelTrax trip receipt", image: item)) {
                        Label("Share receipt", systemImage: "square.and.arrow.up")
                    }
                    .disabled(!hasValidEdits)
                    .accessibilityIdentifier("shareReceipt")
                }
                if hasEdit {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: applyEdits).disabled(!canSave).accessibilityIdentifier("receiptToolbarSave")
                    }
                }
            }
        }
        .sheet(isPresented: $editingPrice) { priceSheet }
        .sheet(isPresented: $reassign) {
            VehicleReassignment(trip: edited) { save($0) }
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $expandedMap) {
            NavigationStack {
                ReceiptRouteMap(route: route, expanded: true)
                    .navigationTitle("Saved route").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { expandedMap = false } } }
            }
        }
        .sheet(isPresented: $showEditAndDetails) {
            editAndDetailsSheet(receipt: receipt)
        }
        .confirmationDialog("Delete this trip from your history?", isPresented: $delete, titleVisibility: .visible) {
            Button("Delete trip", role: .destructive) {
                guard !isExample else { return }
                store.delete(trip)
                if !store.trips.contains(where: { $0.id == trip.id }) { dismiss() }
            }
        }
    }

    // MARK: - Magic Fixes Card (same sizing as Split this drive; hidden when not needed; green with tick when fixed)

    private struct MagicFixItem: Identifiable {
        let id: String
        let title: String
        let action: () -> Void
    }

    private var neededFixes: [MagicFixItem] {
        var items: [MagicFixItem] = []
        if trip.vehicleID == nil {
            items.append(MagicFixItem(id: "vehicle", title: "Assign a vehicle") {
                if store.activeVehicles.count == 1, let onlyCar = store.activeVehicles.first {
                    var updated = edited
                    updated.vehicleID = onlyCar.id
                    if updated.price == nil, let carPrice = store.price(for: onlyCar.id, at: updated.start) {
                        updated.price = carPrice
                    }
                    save(updated)
                    withAnimation(.snappy(duration: 0.28)) { didApplyMagicFix = true }
                } else {
                    reassign = true
                }
            })
        }
        if trip.price == nil {
            items.append(MagicFixItem(id: "price", title: "Add pump price") {
                if let vid = trip.vehicleID, let carPrice = store.price(for: vid, at: trip.start) {
                    var updated = edited
                    updated.price = carPrice
                    save(updated)
                    withAnimation(.snappy(duration: 0.28)) { didApplyMagicFix = true }
                } else {
                    price = editable(trip.price.map { $0 * 100 })
                    editingPrice = true
                }
            })
        }
        if trip.km == nil || (trip.km ?? 0) <= 0 {
            items.append(MagicFixItem(id: "distance", title: "Add trip distance") {
                showEditAndDetails = true
            })
        }
        if trip.litres == nil && trip.drivingCondition == .manualInput {
            items.append(MagicFixItem(id: "fuel", title: "Enter litres used") {
                showEditAndDetails = true
            })
        }
        if trip.needsReview && trip.vehicleID != nil {
            items.append(MagicFixItem(id: "review", title: "Confirm recorded drive") {
                var confirmed = edited
                confirmed.needsReview = false
                store.save(confirmed)
                withAnimation(.snappy(duration: 0.28)) { didApplyMagicFix = true }
            })
        }
        return items
    }

    private var magicFixesCard: some View {
        let isFixed = neededFixes.isEmpty && didApplyMagicFix
        let accentGreen: Color = colorScheme == .dark
            ? Color(red: 0.24, green: 0.84, blue: 0.44)
            : Color(red: 0.08, green: 0.56, blue: 0.25)
        let cardBg = colorScheme == .dark
            ? Color(red: 0.10, green: 0.11, blue: 0.106)
            : Color(.secondarySystemGroupedBackground)
        let border = isFixed
            ? accentGreen.opacity(0.55)
            : Color.fuelYellow.opacity(colorScheme == .dark ? 0.35 : 0.45)

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill((isFixed ? accentGreen : Color.fuelYellow).opacity(0.16))
                    .frame(width: 42, height: 42)
                Image(systemName: isFixed ? "checkmark.circle.fill" : "wand.and.stars")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(isFixed ? accentGreen : (colorScheme == .dark ? Color.fuelYellow : Color.fuelInk))
                    .contentTransition(.symbolEffect(.replace))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(isFixed ? "Receipt fixed" : (neededFixes.count == 1 ? "1 quick fix available" : "\(neededFixes.count) quick fixes available"))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(isFixed ? accentGreen : .primary)
                Text(isFixed
                     ? "All details look complete and ready."
                     : neededFixes.map(\.title).joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            if isFixed {
                Label("Fixed", systemImage: "checkmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(accentGreen, in: Capsule())
            } else if let firstFix = neededFixes.first {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    firstFix.action()
                } label: {
                    Text("Fix")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Color.fuelYellow, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("receiptMagicFixButton")
            }
        }
        .padding(16)
        .background(isFixed ? accentGreen.opacity(colorScheme == .dark ? 0.12 : 0.08) : cardBg, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(border, lineWidth: 1))
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: isFixed)
        .onChange(of: neededFixes.count) { oldCount, newCount in
            if newCount < oldCount && newCount == 0 {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) {
                    didApplyMagicFix = true
                }
            }
        }
    }

    @ViewBuilder
    private func editAndDetailsSheet(receipt: ReceiptSummary) -> some View {
        NavigationStack {
            List {
                Section("Trip measurements") {
                    UnitField(label: "Distance", text: Binding(
                        get: { distanceEdit ?? fieldValue(trip.km) },
                        set: { if $0 != (distanceEdit ?? fieldValue(trip.km)) { distanceEdit = $0 } }
                    ), unit: "km", id: "receiptKM", showsEditButton: true)
                    UnitField(label: "Fuel used", text: Binding(
                        get: { fuelEdit ?? fieldValue(edited.litres) },
                        set: { if $0 != (fuelEdit ?? fieldValue(edited.litres)) { fuelEdit = $0 } }
                    ), unit: "L", id: "receiptL", showsEditButton: true)
                    LabeledContent("Trip tag") {
                        TextField("Optional", text: Binding(
                            get: { tagEdit ?? trip.tag },
                            set: { if $0 != (tagEdit ?? trip.tag) { tagEdit = $0 } }
                        ))
                        .multilineTextAlignment(.trailing)
                    }
                    if hasEdit {
                        Button("Save changes", action: applyEdits).disabled(!canSave)
                    }
                    if trip.manualKM != nil || distanceEdit != nil {
                        Button("Undo distance override") { undoDistance() }
                    }
                    if trip.manualLitres != nil || fuelEdit != nil {
                        Button("Undo litres override") { undoFuel() }
                    }
                }
                Section("Trip statistics") { ReceiptStatistics(receipt: receipt) }
                Section("Trip actions") {
                    Button {
                        showEditAndDetails = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { reassign = true }
                    } label: { LabeledContent("Assign vehicle", value: receipt.vehicle) }
                    .disabled(!hasValidEdits)
                    Button(trip.price == nil ? "Add historical price" : "Correct trip price") {
                        price = editable(trip.price.map { $0 * 100 })
                        showEditAndDetails = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { editingPrice = true }
                    }
                }
                Section {
                    DisclosureGroup("Calculation details") { calculation }
                    DisclosureGroup("Original measurements") {
                        LabeledContent("Distance", value: ReceiptSummary.quantity(trip.originalKM, "km"))
                        LabeledContent("Vehicle fuel", value: ReceiptSummary.quantity(trip.vehicleLitres, "L", digits: 3))
                        LabeledContent("Entered fuel", value: ReceiptSummary.quantity(trip.enteredLitres, "L"))
                        if let vehicle = store.vehicle(trip.readingVehicleID) {
                            LabeledContent("Recorded vehicle", value: vehicle.name)
                        }
                    }
                }
                Section {
                    Button("Delete trip", role: .destructive) {
                        showEditAndDetails = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { delete = true }
                    }
                }
            }
            .navigationTitle("Edit & Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if canSave { applyEdits() }
                        showEditAndDetails = false
                    }
                }
            }
        }
    }

    @ViewBuilder private var calculation: some View {
        LabeledContent("Distance source", value: edited.distanceSource)
        LabeledContent("Fuel source", value: summary.source)
        if let condition = edited.drivingCondition { LabeledContent("Driving mode", value: condition.title) }
        if let towWeight = edited.towWeightKG, edited.drivingCondition == .towing {
            LabeledContent("Trailer weight", value: "\(Int(towWeight)) kg")
        }
        if edited.fuelSource == "Estimated" || edited.fuelSource == "Automatic estimate" || edited.fuelSource == "Towing estimate" || edited.partial {
            if let average = edited.average {
                LabeledContent("Saved average", value: ReceiptSummary.quantity(average, "L/100 km"))
            }
            if edited.fuelSource == "Automatic estimate" || edited.fuelSource == "Towing estimate", let covered = edited.dynamicCoveredKM, covered > 0 {
                LabeledContent("Driving pattern used", value: ReceiptSummary.quantity(covered, "km"))
                Text(edited.drivingCondition == .towing
                     ? "Towing adds estimated rolling, acceleration and air resistance for the selected trailer weight. Trailer shape, wind and hills can change actual fuel use."
                     : "Speed and acceleration adjust the saved fuel averages. This is an estimate, not a fuel sensor reading.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if edited.drivingCondition == .towing, (edited.dynamicCoveredKM ?? 0) == 0,
               edited.fuelSource == "Towing estimate" {
                Text("No driving pattern was recorded. Towing fuel uses a steady-speed assumption for the entered distance.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let estimable = edited.estimatedKM, estimable > 0 {
                LabeledContent("Estimated portion", value: ReceiptSummary.quantity(estimable, "km"))
            }
            if let litres = edited.estimatedIdleLitres, litres > 0,
               let idle = edited.idleFuel, let rate = idle.litresPerHour {
                let duration = Duration.seconds(idle.estimatedSeconds).formatted(.units(
                    allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2
                ))
                LabeledContent("Estimated idling", value: ReceiptSummary.quantity(litres, "L", digits: 3))
                Text("\(duration) at \(FuelFormat.number(rate, digits: 2)) L/h")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        if let measured = edited.effectiveVehicleLitres {
            LabeledContent(edited.fuelMethod.isEmpty ? "Vehicle fuel" : edited.fuelMethod, value: ReceiptSummary.quantity(measured, "L", digits: 3))
        }
        if trip.vehicleLitres != nil && !trip.compatibleReading {
            Text("The original vehicle’s reading is preserved below. This car uses its own estimate or your entered litres.")
        }
        if edited.partial && edited.litres == nil {
            Text("The distance without a fuel reading is uncertain. Enter total litres to complete the cost.")
        }
        if edited.distanceGap == true && edited.manualKM == nil {
            Text("Location was unavailable for part of this drive. The recorded distance may be incomplete. Enter the full distance or litres if you know them.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var priceSheet: some View {
        NavigationStack {
            Form {
                Section { UnitField(label: "Historical price", text: $price, unit: "c/L", placeholder: "Required") }
                footer: { Text("This correction applies only to this trip.") }
            }
            .navigationTitle("Trip price").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { editingPrice = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard !isExample, let cents = numeric(price) else { return }
                        var updated = trip
                        updated.price = cents / 100
                        if store.save(updated) { editingPrice = false }
                    }.disabled(numeric(price) == nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func applyEdits() {
        guard canSave, save(edited) else { return }
        endEditing()
        savedRevision += 1
    }

    private func endEditing() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    @discardableResult private func save(_ updated: Trip) -> Bool {
        guard !isExample, store.save(updated) else { return false }
        distanceEdit = nil
        fuelEdit = nil
        tagEdit = nil
        return true
    }

    private func undoDistance() {
        guard !isExample else { return }
        var updated = trip
        updated.manualKM = nil
        if updated == trip || store.save(updated) { distanceEdit = nil }
    }

    private func undoFuel() {
        guard !isExample else { return }
        var updated = trip
        updated.manualLitres = nil
        if updated == trip || store.save(updated) { fuelEdit = nil }
    }

}

private struct VehicleReassignment: View {
    let trip: Trip
    let apply: (Trip) -> Bool
    @EnvironmentObject var store: GarageStore
    @Environment(\.dismiss) var dismiss
    @State private var selected: UUID?
    private var proposed: Trip? {
        guard let v = store.vehicle(selected) else { return nil }
        var updated = trip; updated.reassign(to: v, price: store.price(for: v.id, at: trip.start)); return updated
    }
    var body: some View {
        NavigationStack {
            Form {
                Picker("Assign to", selection: $selected) {
                    Text("Choose vehicle").tag(nil as UUID?)
                    ForEach(store.vehicles) { VehiclePickerOption(vehicle: $0).tag(Optional($0.id)) }
                }
                if let p = proposed {
                    Section("Review change") {
                        LabeledContent("Previous cost", value: trip.cost.map(FuelFormat.money) ?? "Unavailable")
                        LabeledContent("New cost", value: p.cost.map(FuelFormat.money) ?? "Unavailable")
                        LabeledContent("Fuel", value: (p.litres.map { FuelFormat.number($0, digits: 2) + " L" } ?? "Unknown") + " · " + p.fuelSource)
                        if !p.compatibleReading && trip.vehicleLitres != nil { Text("Sensor readings from the original vehicle will be excluded from this car’s estimate.") }
                        Button("Confirm assignment") { if apply(p) { dismiss() } }
                    }
                }
            }.navigationTitle("Assign vehicle").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
