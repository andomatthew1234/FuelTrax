import SwiftUI
import Charts
import CoreTransferable
import UniformTypeIdentifiers
import FuelCore
import FuelReports

private struct ExportedTrips: Transferable {
    let text: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { file in Data(file.text.utf8) }
            .suggestedFileName("FuelTrax-trips.csv")
    }
}

struct ReportsView: View {
    @EnvironmentObject private var store: GarageStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var vehicleID: UUID?
    @State private var period = ReportPeriod.week
    @State private var anchor = Date()
    @State private var through = Date()

    init(vehicleID: Binding<UUID?>, initialDate: Date = .now, initialPeriod: ReportPeriod = .week) {
        _vehicleID = vehicleID
        _period = State(initialValue: initialPeriod)
        _anchor = State(initialValue: initialDate)
        _through = State(initialValue: initialDate)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let range = period.range(anchor: anchor, through: through)
        let trips = store.trips.filter { range.contains($0.start) && (vehicleID == nil || vehicleID == $0.vehicleID) }
        let totals = TripSummary(trips)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                filterControls
                VStack(alignment: .leading, spacing: 13) {
                    ReportSpend(totals: totals, interval: intervalTitle(range))
                    SpendTrendChart(trips: trips, range: range, period: period)
                }
                .accessibilityElement(children: .contain)
                Divider()
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading),
                                         count: typeSize.isAccessibilitySize ? 1 : 2),
                          alignment: .leading, spacing: 18) {
                    reading("Distance", totals.km, unit: "km")
                    reading("Fuel used", totals.litres, unit: "L")
                    reading("Trips", Double(totals.count), unit: "", digits: 0)
                    reading("Average consumption", totals.efficiency, unit: "L/100 km")
                }
                if totals.hasIncompleteCost || totals.missingKM > 0 || totals.partial > 0 || totals.gaps > 0 {
                    Label("Some trips have missing measurements. Totals use available data.", systemImage: "info.circle")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Divider()
                NavigationLink {
                    ReportBreakdown(trips: trips, vehicles: store.vehicles)
                } label: {
                    HStack {
                        Text("Detailed Breakdown").font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("report.breakdown")
            }
            .frame(maxWidth: 680, alignment: .leading)
            .padding(.horizontal, 20).padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Reports")
        .toolbar {
            if !trips.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: ExportedTrips(text: TripExport.csv(trips, vehicles: store.storedVehicles)),
                              preview: SharePreview("FuelTrax trip report", image: Image(systemName: "tablecells"))) {
                        Label("Export report as CSV", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
    }

    private var filterControls: some View {
        VStack(alignment: .leading, spacing: 9) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    VehicleMenu(selection: $vehicleID)
                    Spacer(minLength: 12)
                    dateControl
                }
                VStack(alignment: .leading) {
                    VehicleMenu(selection: $vehicleID)
                    dateControl
                }
            }
            if period == .custom {
                DatePicker("Through", selection: $through, in: anchor..., displayedComponents: .date)
                    .accessibilityIdentifier("reportThroughDate")
            }
            let picker = Picker("Report period", selection: $period) {
                ForEach(ReportPeriod.allCases) { Text($0.rawValue).tag($0) }
            }
            if typeSize.isAccessibilitySize { picker.pickerStyle(.menu) }
            else { picker.pickerStyle(.segmented) }
        }
    }

    private var dateControl: some View {
        HStack(spacing: 6) {
            if period == .custom { Text("From").font(.subheadline).foregroundStyle(.secondary) }
            DatePicker("Report date", selection: $anchor, displayedComponents: .date)
                .labelsHidden()
                .onChange(of: anchor) { _, date in if through < date { through = date } }
        }
    }

    private func intervalTitle(_ range: Range<Date>) -> String {
        let start = range.lowerBound
        switch period {
        case .year: return start.formatted(.dateTime.year())
        case .month: return start.formatted(.dateTime.month(.wide).year())
        case .day: return start.formatted(.dateTime.weekday(.wide).day().month(.wide))
        case .week, .custom:
            let lastDay = range.upperBound.addingTimeInterval(-1)
            return start.formatted(.dateTime.day().month(.abbreviated)) + " – " + lastDay.formatted(.dateTime.day().month(.abbreviated).year())
        }
    }

    private func reading(_ title: String, _ value: Double?, unit: String, digits: Int = 2) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value.map { ReportFormat.number($0, digits) } ?? "—")
                        .font(.fuelReading(.title2))
                    if !unit.isEmpty { Text(unit).font(.subheadline).foregroundStyle(.secondary) }
                }
                Text(value.map { ReportFormat.quantity($0, unit: unit, digits: digits) } ?? "—").font(.headline)
            }
            .contentTransition(reduceMotion ? .identity : .numericText())
        }
        .accessibilityElement(children: .combine)
    }
}

struct ReportBreakdown: View {
    let trips: [Trip]
    let vehicles: [Vehicle]
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showMissingPriceTrips = false

    private var cardBackground: Color {
        colorScheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.106) : Color(.secondarySystemGroupedBackground)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.primary.opacity(0.09)
    }

    private var accentGreen: Color {
        colorScheme == .dark
            ? Color(red: 0.24, green: 0.84, blue: 0.44)
            : Color(red: 0.08, green: 0.56, blue: 0.25)
    }

    var body: some View {
        let totals = TripSummary(trips)
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: 12),
            count: typeSize.isAccessibilitySize ? 1 : 2
        )

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 1. Hero Efficiency Bento (Weighted Average + Cost per 100 km)
                LazyVGrid(columns: columns, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "leaf.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(accentGreen)
                            Text("Weighted Avg")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(totals.efficiency.map { ReportFormat.number($0, 1) } ?? "—")
                                .font(.fuelReading(.title2, weight: .bold))
                                .foregroundStyle(accentGreen)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            if totals.efficiency != nil {
                                Text("L/100")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(accentGreen.opacity(0.85))
                            }
                        }
                        Text("Measured drives")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 94, alignment: .leading)
                    .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "dollarsign.circle.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                            Text("Cost / 100 km")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        Text(totals.costPer100.map { ReportFormat.dollars($0) } ?? "—")
                            .font(.fuelReading(.title2, weight: .bold))
                            .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text("\(totals.count) \(totals.count == 1 ? "drive" : "drives") analysed")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 94, alignment: .leading)
                    .background(
                        LinearGradient(
                            colors: colorScheme == .dark
                                ? [Color(red: 0.14, green: 0.145, blue: 0.125), Color(red: 0.10, green: 0.11, blue: 0.106)]
                                : [Color.fuelYellow.opacity(0.14), Color(.secondarySystemGroupedBackground)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                    )
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.fuelYellow.opacity(0.32), lineWidth: 1))
                }

                // 2. Vehicle Comparison Card
                if !trips.isEmpty {
                    VehicleComparison(
                        trips: trips,
                        vehicles: vehicles,
                        cardBackground: cardBackground,
                        cardBorder: cardBorder,
                        accentGreen: accentGreen
                    )
                }

                // 3. Measurement Coverage Card
                coverageCard(totals: totals)

                // 4. Fuel & Distance Sources Card
                if !trips.isEmpty {
                    SourceBreakdown(
                        trips: trips,
                        cardBackground: cardBackground,
                        cardBorder: cardBorder
                    )
                }
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, InstrumentLayout.pageInset)
            .padding(.top, 10)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Detailed Breakdown")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func coverageCard(totals: TripSummary) -> some View {
        let issues = totals.missingKM + totals.unpricedOrUnknown + totals.partial + totals.gaps
        let isClean = issues == 0

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: isClean ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(isClean ? accentGreen : Color.fuelYellow)
                Text("Measurement Coverage")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text(isClean ? "Complete" : "Partial")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(isClean ? accentGreen : (colorScheme == .dark ? Color.fuelYellow : Color.fuelAction))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background((isClean ? accentGreen : Color.fuelYellow).opacity(0.15), in: Capsule())
            }

            if isClean {
                Text(trips.isEmpty ? "No drives in this period." : "All recorded drives have complete fuel and distance readings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ReportWarnings(totals: totals)
                    .font(.caption)
            }

            if totals.missingPrices > 0 {
                Divider()
                Button {
                    withAnimation(.snappy(duration: 0.24)) {
                        showMissingPriceTrips.toggle()
                    }
                } label: {
                    HStack {
                        Text("Review \(totals.missingPrices) \(totals.missingPrices == 1 ? "drive" : "drives") needing a price")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                        Spacer()
                        Image(systemName: showMissingPriceTrips ? "chevron.up" : "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showMissingPriceTrips {
                    VStack(spacing: 0) {
                        ForEach(trips.filter { $0.price == nil }) { trip in
                            NavigationLink { TripDetail(id: trip.id) } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(vehicles.first { $0.id == trip.vehicleID }?.name ?? "Unassigned vehicle")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                        Text(trip.start.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }
}

private struct VehicleComparison: View {
    let trips: [Trip]
    let vehicles: [Vehicle]
    let cardBackground: Color
    let cardBorder: Color
    let accentGreen: Color
    @Environment(\.colorScheme) private var colorScheme

    struct CarTotal: Identifiable {
        let id: UUID?
        let vehicle: Vehicle?
        var name: String { vehicle?.name ?? "Unassigned vehicle" }
        let stats: TripSummary
    }

    private var cars: [CarTotal] {
        Dictionary(grouping: trips, by: \.vehicleID).map { id, items in
            CarTotal(id: id, vehicle: vehicles.first { $0.id == id }, stats: TripSummary(items))
        }.sorted { ($0.stats.cost ?? 0) > ($1.stats.cost ?? 0) }
    }

    var body: some View {
        let totals = cars
        let maxSpend = max(0.01, totals.compactMap(\.stats.cost).max() ?? 1)

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Vehicle Comparison")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("\(totals.count) \(totals.count == 1 ? "vehicle" : "vehicles")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 14) {
                ForEach(Array(totals.enumerated()), id: \.element.id) { idx, car in
                    let spend = car.stats.cost ?? 0
                    let ratio = max(0.06, min(1.0, spend / maxSpend))
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            VehicleArtwork(vehicle: car.vehicle, size: 42, style: .thumbnail)
                                .frame(width: 50, height: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(car.name)
                                    .font(.subheadline.weight(.bold))
                                    .lineLimit(1)
                                Text(ReportFormat.quantity(car.stats.km, unit: "km") + " · " + ReportFormat.quantity(car.stats.litres, unit: "L"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 6)
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(ReportFormat.dollars(car.stats.cost))
                                    .font(.fuelReading(.subheadline, weight: .bold))
                                if let eff = car.stats.efficiency {
                                    Text(String(format: "%.1f L/100", eff))
                                        .font(.caption2.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(accentGreen)
                                }
                            }
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.primary.opacity(0.08))
                                Capsule()
                                    .fill(idx == 0 ? Color.fuelYellow : accentGreen)
                                    .frame(width: max(10, geo.size.width * ratio))
                            }
                        }
                        .frame(height: 6)

                        ReportWarnings(totals: car.stats)
                    }
                    .accessibilityElement(children: .combine)
                    if car.id != totals.last?.id {
                        Divider()
                    }
                }
            }
        }
        .padding(16)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }
}

private struct SourceBreakdown: View {
    let trips: [Trip]
    let cardBackground: Color
    let cardBorder: Color
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let fuelGroups = Dictionary(grouping: trips, by: \.fuelSource)
        let distanceGroups = Dictionary(grouping: trips, by: \.distanceSource)
        let totalTrips = max(1, trips.count)

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Fuel Sources")
                    .font(.subheadline.weight(.bold))
                ForEach(fuelGroups.keys.sorted(), id: \.self) { source in
                    let group = fuelGroups[source, default: []]
                    let ratio = Double(group.count) / Double(totalTrips)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(source)
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Text("\(group.count) \(group.count == 1 ? "drive" : "drives") · \(ReportFormat.quantity(TripSummary(group).litres, unit: "L"))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.primary.opacity(0.08))
                                Capsule().fill(Color.fuelYellow).frame(width: max(8, geo.size.width * ratio))
                            }
                        }
                        .frame(height: 5)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Text("Distance Sources")
                    .font(.subheadline.weight(.bold))
                ForEach(distanceGroups.keys.sorted(), id: \.self) { source in
                    let group = distanceGroups[source, default: []]
                    HStack {
                        Text(source)
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Text(ReportFormat.quantity(TripSummary(group).km, unit: "km"))
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(16)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }
}
