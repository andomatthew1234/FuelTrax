import SwiftUI
import FuelCore
import FuelReports

enum ReportFormat {
    static func number(_ value: Double, _ digits: Int = 2) -> String {
        FuelFormat.number(value, digits: digits)
    }
    static func quantity(_ value: Double?, unit: String, digits: Int = 2) -> String {
        value.map { number($0, digits) + " " + unit } ?? "Unavailable"
    }
    static func dollars(_ amount: Double?) -> String {
        amount.map(FuelFormat.money) ?? "Unavailable"
    }
    static func parse(_ text: String) -> Double? {
        guard let value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)), value.isFinite else { return nil }
        return value
    }
}

struct ReportVehiclePicker: View {
    let vehicles: [Vehicle]
    @Binding var id: UUID?
    let includeAll: Bool
    var body: some View {
        Picker("Vehicle", selection: $id) {
            if includeAll { Text("All Cars").tag(UUID?.none) }
            else if id == nil { Text("Choose a vehicle").tag(UUID?.none) }
            ForEach(vehicles) { vehicle in
                VehiclePickerOption(vehicle: vehicle, showsArchived: true).tag(Optional(vehicle.id))
            }
        }
    }
}

struct ReportWarnings: View {
    let totals: TripSummary
    private var notes: [String] {
        var notes: [String] = []
        func add(_ n: Int, _ singular: String, _ plural: String) {
            if n > 0 { notes.append("\(n) " + (n == 1 ? singular : plural)) }
        }
        add(totals.missingPrices, "trip needs a price.", "trips need prices.")
        add(totals.missingLitres, "trip needs a fuel quantity.", "trips need fuel quantities.")
        add(totals.missingKM, "trip has unknown distance.", "trips have unknown distances.")
        add(totals.partial, "trip includes partial fuel data.", "trips include partial fuel data.")
        add(totals.gaps, "trip has a recording gap.", "trips have recording gaps.")
        return notes
    }
    @ViewBuilder var body: some View {
        if !notes.isEmpty {
            Label(notes.joined(separator: " "), systemImage: "info.circle")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

struct ReportSpend: View {
    let totals: TripSummary
    let interval: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 48

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(totals.hasIncompleteCost ? "Known fuel spend" : "Fuel spend")
                .font(.headline)
            Text(totals.cost.map(FuelFormat.money) ?? "—")
                .font(.system(size: amountSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(reduceMotion ? .identity : .numericText())
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: totals.cost)
                .accessibilityLabel(totals.cost.map(FuelFormat.money) ?? "Cost unavailable")
                .accessibilityIdentifier("report.cost")
            Text(interval).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

struct ReportOfferSheet: View {
    @Environment(\.dismiss) private var dismiss
    let isDemo: Bool
    var body: some View {
        NavigationStack {
            ProOfferView(isDemo: isDemo)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
