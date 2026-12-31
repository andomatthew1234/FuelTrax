import SwiftUI
import FuelCore

/// Only these display values can reach the shared image. It has no access to the saved route or trip tag.
struct ReceiptSummary {
    let reference: String
    let vehicle: String
    let appearance: VehicleAppearance?
    let date: String
    let time: String
    let cost: String
    let costValue: Double?
    let distance: String
    let fuel: String
    let duration: String
    let efficiency: String
    let unitPrice: String?
    var price: String { source == "Electric" ? "Not applicable" : (unitPrice ?? "Price needed") }
    let costPerKM: String
    let costPer100KM: String
    let source: String
    let hasGap: Bool
    let distanceIncomplete: Bool
    let fuelIsEstimated: Bool
    let isDemo: Bool

    init(trip: Trip, vehicle: String?, isDemo: Bool = false, appearance: VehicleAppearance? = nil) {
        reference = String(trip.id.uuidString.prefix(8))
        self.appearance = appearance
        self.vehicle = vehicle ?? "Unassigned vehicle"
        self.isDemo = isDemo
        date = trip.start.formatted(date: .abbreviated, time: .omitted)
        let sameDay = Calendar.current.isDate(trip.start, inSameDayAs: trip.end)
        time = trip.start.formatted(date: .omitted, time: .shortened) + " – " + trip.end.formatted(date: sameDay ? .omitted : .abbreviated, time: .shortened)
        costValue = trip.cost
        if let amount = trip.cost {
            cost = FuelFormat.money(amount)
        } else if trip.price == nil {
            cost = "Price needed"
        } else if trip.km == nil && trip.average != nil && trip.effectiveVehicleLitres == nil {
            cost = "Distance needed"
        } else {
            cost = "Fuel needed"
        }
        distance = trip.km.map { $0.formatted(.number.locale(Locale(identifier: "en_AU")).precision(.fractionLength(1))) + " km" } ?? "Distance needed"
        fuel = trip.litres.map { $0.formatted(.number.locale(Locale(identifier: "en_AU")).precision(.fractionLength(2))) + " L" } ?? "Fuel needed"
        let elapsed = Duration.seconds(max(0, trip.end.timeIntervalSince(trip.start)))
        duration = elapsed < .seconds(60)
            ? elapsed.formatted(.units(allowed: [.seconds], width: .abbreviated))
            : elapsed.formatted(.units(allowed: [.hours, .minutes], width: .abbreviated, fractionalPart: .hide(rounded: .down)))
        efficiency = Self.quantity(trip.efficiency, "L/100 km")
        unitPrice = trip.price.map { Self.quantity($0 * 100, "c/L", digits: 3) }
        if let amount = trip.cost, let km = trip.km, km > 0 {
            costPerKM = FuelFormat.money(amount / km)
            costPer100KM = FuelFormat.money(amount / km * 100)
        } else {
            costPerKM = "Unavailable"
            costPer100KM = "Unavailable"
        }
        switch trip.fuelSource {
        case "Vehicle": source = "Vehicle data"
        case "Incomplete": source = "Incomplete vehicle data"
        case "Unknown": source = "Fuel source unknown"
        default: source = trip.fuelSource
        }
        hasGap = trip.hasGap
        distanceIncomplete = trip.distanceGap == true && trip.manualKM == nil
        fuelIsEstimated = trip.fuelSource == "Estimated" || trip.fuelSource == "Automatic estimate" || trip.fuelSource == "Towing estimate" || trip.partial
    }

    static func quantity(_ value: Double?, _ unit: String, digits: Int = 2) -> String {
        value.map { FuelFormat.number($0, digits: digits) + " " + unit } ?? "Unknown"
    }
}

/// The same ticket face is used in the journal, the onboarding example and the exported receipt.
struct SignatureTripReceipt: View {
    let receipt: ReceiptSummary
    var isExample = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize = 48.0

    private var paper: Color {
        colorScheme == .dark ? Color(red: 0.155, green: 0.154, blue: 0.141)
                             : Color(red: 0.985, green: 0.967, blue: 0.917)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            masthead
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Fuel cost").font(.subheadline).foregroundStyle(secondaryInk)
                        Text(receipt.cost)
                            .font(receipt.costValue == nil ? .title2.weight(.semibold) :
                                  .system(size: amountSize, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .contentTransition(reduceMotion ? .identity : .numericText())
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: receipt.cost)
                            .accessibilityIdentifier("receiptCost")
                    }
                    .layoutPriority(1)
                    if let appearance = receipt.appearance, !typeSize.isAccessibilitySize {
                        Spacer(minLength: 0)
                        VehicleArtwork(appearance: appearance, size: 70, style: .thumbnail)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(receipt.vehicle).font(.headline).accessibilityAddTraits(.isHeader)
                    Text(receipt.date + " · " + receipt.time)
                        .font(.footnote).foregroundStyle(secondaryInk)
                }
                Canvas { context, size in
                    var cut = Path()
                    cut.move(to: CGPoint(x: 0, y: size.height / 2))
                    cut.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                    context.stroke(cut, with: .foreground, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                .frame(height: 1)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

                let readings = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
                readings {
                    reading("Distance", receipt.distance)
                    reading("Fuel used", receipt.fuel)
                    reading("Duration", receipt.duration)
                }
                if receipt.hasGap {
                    Label(receipt.distanceIncomplete
                          ? (receipt.fuelIsEstimated
                             ? "Location gap. Distance and estimated fuel may cover only part of this drive."
                             : "Location gap. Recorded distance may cover only part of this drive.")
                          : "Recording has a gap. Review the recorded distance and fuel.",
                          systemImage: "exclamationmark.circle")
                        .font(.footnote)
                }
                Divider()
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        measurementNote.fixedSize()
                        Spacer(minLength: 0)
                        reference.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        measurementNote
                        reference
                    }
                }
                .font(.footnote)
                .foregroundStyle(secondaryInk)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.primary)
            .background(paper)
        }
    }

    private var masthead: some View {
        HStack(spacing: 8) {
            FuelMark(size: 26)
            Text("FuelTrax").font(.headline.weight(.bold))
            Spacer(minLength: 8)
            Text(isExample ? "Example trip" : receipt.isDemo ? "Demo receipt" : "Trip receipt")
                .font(.subheadline)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .foregroundStyle(.white)
        .background(Color.fuelInstrument)
    }

    private var reference: some View {
        Text("#" + receipt.reference)
            .fontDesign(.monospaced)
            .accessibilityLabel("Receipt reference " + receipt.reference)
    }

    private var secondaryInk: Color { Color.primary.opacity(0.68) }

    @ViewBuilder private var measurementNote: some View {
        if let price = receipt.unitPrice {
            Text(receipt.source + " · " + price)
                .accessibilityLabel("Measurement source, " + receipt.source + ". Fuel price, " + price)
        } else {
            Text(receipt.source)
        }
    }

    private func reading(_ label: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption).foregroundStyle(secondaryInk)
            Text(value).font(.headline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct ReceiptStatistics: View {
    let receipt: ReceiptSummary
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, alignment: .leading, spacing: 15) {
            metric("Average consumption", receipt.efficiency)
            metric("Fuel price", receipt.price)
            metric("Cost per kilometre", receipt.costPerKM)
            metric("Cost per 100 km", receipt.costPer100KM)
        }
        .padding(.vertical, 6)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
