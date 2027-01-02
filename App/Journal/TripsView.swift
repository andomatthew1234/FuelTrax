import SwiftUI
import CoreLocation
import CoreTransferable
import UniformTypeIdentifiers
import FuelCore
import FuelReports
import FuelIntegrations

private struct HistoryExportCSV: Transferable {
    let text: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { file in Data(file.text.utf8) }
            .suggestedFileName("FuelTrax-trips.csv")
    }
}

struct TripRow: View {
    let trip: Trip
    var includesDate = true
    var showEfficiencyPill = false
    @EnvironmentObject private var store: GarageStore
    @ObservedObject private var social = SocialStore.shared
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme

    private var accentGreen: Color {
        colorScheme == .dark
            ? Color(red: 0.24, green: 0.84, blue: 0.44)
            : Color(red: 0.08, green: 0.56, blue: 0.25)
    }

    private var efficiencyReading: (value: Double, betterThanAverage: Bool)? {
        guard showEfficiencyPill, let km = trip.km, km >= 1, let litres = trip.litres, litres > 0 else { return nil }
        let lPer100 = (litres / km) * 100.0
        guard lPer100.isFinite, lPer100 > 0, lPer100 < 60 else { return nil }
        let baseline = store.vehicle(trip.vehicleID)?.average ?? 8.5
        return (lPer100, lPer100 <= baseline)
    }

    var body: some View {
        let vehicle = store.vehicle(trip.vehicleID)
        let vehicleName = vehicle?.name ?? "Unassigned vehicle"
        let timestamp = trip.start.formatted(date: includesDate ? .abbreviated : .omitted, time: .shortened)
        let primary = trip.tag.isEmpty ? vehicleName : trip.tag
        let subtitle = trip.tag.isEmpty ? timestamp : vehicleName + " · " + timestamp
        let cost = trip.cost.map(FuelFormat.money) ?? (trip.price == nil ? "Price needed" : "Fuel needed")
        let distance = trip.km.map { FuelFormat.number($0) + " km" } ?? "Distance needed"
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))

        layout {
            if !typeSize.isAccessibilitySize {
                VehicleArtwork(vehicle: vehicle, size: 42, style: .thumbnail)
                    .frame(width: 48, height: 34)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(primary)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if trip.needsReview {
                    Text("Needs review")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.fuelAction)
                }
                if let split = social.split(for: trip.id) {
                    Text(split.isAllSettled ? "Split · Settled" : "Split · \(split.openCount) open")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(split.isAllSettled ? accentGreen : .orange)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background((split.isAllSettled ? accentGreen : Color.orange).opacity(0.14), in: Capsule())
                }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 4) }
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 3) {
                Text(cost)
                    .font(.fuelReading(.subheadline, weight: .bold))
                    .foregroundStyle(.primary)
                HStack(spacing: 5) {
                    Text(distance)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    if let eff = efficiencyReading {
                        Text(String(format: "%.1f L", eff.value))
                            .font(.system(size: 10, weight: .bold).monospacedDigit())
                            .foregroundStyle(eff.betterThanAverage ? accentGreen : (colorScheme == .dark ? Color.fuelYellow : Color.fuelAction))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                (eff.betterThanAverage ? accentGreen : Color.fuelYellow).opacity(colorScheme == .dark ? 0.16 : 0.14),
                                in: Capsule()
                            )
                    }
                }
            }
            if !typeSize.isAccessibilitySize && showEfficiencyPill {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Merged History Tab (M4 Bento Telemetry + M5 Tap-to-Filter Chart + Polished Trip Log)

struct MergedHistoryView: View {
    @EnvironmentObject private var store: GarageStore
    @EnvironmentObject private var runtime: FuelRuntime
    @Environment(\.tourLandmarks) private var tour
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    @Namespace private var periodPillNamespace

    @Binding var vehicleID: UUID?
    @State private var period: ReportPeriod
    @State private var anchor: Date
    @State private var through: Date
    @State private var selectedBucketID: Date?
    @State private var search = ""
    @State private var showMissedTrip = false
    @State private var quickSplitTrip: Trip?

    init(vehicleID: Binding<UUID?>, initialDate: Date = .now, initialPeriod: ReportPeriod = .week) {
        _vehicleID = vehicleID
        _period = State(initialValue: initialPeriod)
        _anchor = State(initialValue: initialDate)
        _through = State(initialValue: initialDate)
    }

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
        if let tour {
            Receipt(trip: tour.exampleTrip, isExample: true)
        } else {
            mergedContent
        }
    }

    private var mergedContent: some View {
        let range = period.range(anchor: anchor, through: through)
        let periodTrips = store.trips.filter {
            range.contains($0.start) && (vehicleID == nil || vehicleID == $0.vehicleID)
        }
        let totals = TripSummary(periodTrips)
        let series = SpendingSeries(trips: periodTrips, range: range, period: period)
        let selectedBucket = selectedBucketID.flatMap { id in series.buckets.first { $0.id == id } }

        let displayedTrips = periodTrips.filter { trip in
            let matchesBucket: Bool
            if let bucket = selectedBucket {
                matchesBucket = trip.start >= bucket.start && trip.start < bucket.end
            } else {
                matchesBucket = true
            }
            let matchesSearch: Bool
            if search.isEmpty {
                matchesSearch = true
            } else {
                let carName = store.vehicle(trip.vehicleID)?.name ?? "Unassigned vehicle Needs Vehicle"
                matchesSearch = (trip.tag + " " + carName).localizedCaseInsensitiveContains(search)
            }
            return matchesBucket && matchesSearch
        }

        let groupedDays = Dictionary(grouping: displayedTrips) { Calendar.current.startOfDay(for: $0.start) }

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                filterBar(periodTrips: periodTrips)

                bentoMetricsGrid(totals: totals, periodTrips: periodTrips, range: range)

                interactiveChartCard(
                    series: series,
                    range: range,
                    periodTrips: periodTrips,
                    selectedBucket: selectedBucket
                )

                if totals.hasIncompleteCost || totals.missingKM > 0 || totals.partial > 0 || totals.gaps > 0 {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(Color.fuelYellow)
                        Text("Some drives have missing measurements. Totals use available data.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                }

                searchAndAddBar

                tripListSection(
                    displayedTrips: displayedTrips,
                    groupedDays: groupedDays,
                    selectedBucket: selectedBucket,
                    periodTripsEmpty: periodTrips.isEmpty
                )
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, InstrumentLayout.pageInset)
            .padding(.top, 8)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: selectedBucketID)
            .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: period)
        }
        .background(Color(.systemGroupedBackground))
        .onChange(of: period) { _, _ in selectedBucketID = nil }
        .onChange(of: anchor) { _, date in
            selectedBucketID = nil
            if through < date { through = date }
        }
        .onChange(of: vehicleID) { _, _ in selectedBucketID = nil }
        .sheet(isPresented: $showMissedTrip) {
            MissedTripForm(initial: vehicleID)
        }
        .sheet(item: $quickSplitTrip) { trip in
            TripSplitSheet(
                tripID: trip.id,
                defaultTitle: trip.tag.isEmpty ? (store.vehicle(trip.vehicleID)?.name ?? "Drive") : trip.tag,
                defaultFuelCost: trip.cost ?? 0,
                distanceKM: trip.km,
                existingSplit: SocialStore.shared.split(for: trip.id)
            )
        }
    }

    // MARK: Filter Bar (Vehicle Pill + Date + CSV + Morphing Period Strip)

    private func filterBar(periodTrips: [Trip]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Menu {
                    Picker("Vehicle", selection: $vehicleID) {
                        Text("All vehicles").tag(nil as UUID?)
                        ForEach(store.vehicles) { car in
                            VehiclePickerOption(vehicle: car).tag(Optional(car.id))
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "car.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                        Text(vehicleID.flatMap { store.vehicle($0)?.name } ?? "All vehicles")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(cardBackground, in: Capsule())
                    .overlay(Capsule().strokeBorder(cardBorder, lineWidth: 1))
                }
                .accessibilityIdentifier("vehicleFilter")

                Spacer(minLength: 4)

                DatePicker("Report date", selection: $anchor, displayedComponents: .date)
                    .labelsHidden()
                    .scaleEffect(0.92, anchor: .trailing)

                if !periodTrips.isEmpty {
                    ShareLink(
                        item: HistoryExportCSV(text: TripExport.csv(periodTrips, vehicles: store.storedVehicles)),
                        preview: SharePreview("FuelTrax trip report", image: Image(systemName: "tablecells"))
                    ) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                            .frame(width: 36, height: 36)
                            .background(cardBackground, in: Circle())
                            .overlay(Circle().strokeBorder(cardBorder, lineWidth: 1))
                    }
                    .accessibilityLabel("Export report as CSV")
                }
            }

            if period == .custom {
                HStack {
                    Text("Through")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    DatePicker("Through", selection: $through, in: anchor..., displayedComponents: .date)
                        .labelsHidden()
                        .accessibilityIdentifier("reportThroughDate")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
            }

            // Morphing Period Selector Pill Strip
            if typeSize.isAccessibilitySize {
                Picker("Report period", selection: $period) {
                    ForEach(ReportPeriod.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu)
            } else {
                HStack(spacing: 2) {
                    ForEach(ReportPeriod.allCases) { item in
                        let active = period == item
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.78)) {
                                period = item
                            }
                        } label: {
                            Text(item.rawValue)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(active ? Color.fuelInk : .secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background {
                                    if active {
                                        Capsule()
                                            .fill(Color.fuelYellow)
                                            .matchedGeometryEffect(id: "activeHistoryPeriod", in: periodPillNamespace)
                                    }
                                }
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(cardBackground, in: Capsule())
                .overlay(Capsule().strokeBorder(cardBorder, lineWidth: 1))
            }
        }
    }

    // MARK: M4 2×2 Bento Telemetry Grid (Icon-Badged + Numeric Transitions)

    private func bentoMetricsGrid(totals: TripSummary, periodTrips: [Trip], range: Range<Date>) -> some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: 12),
            count: typeSize.isAccessibilitySize ? 1 : 2
        )

        return LazyVGrid(columns: columns, spacing: 12) {
            // Tile 1: Total Spend (Primary Hero Tile)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "dollarsign.circle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                    Text("Total Spend")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Text(totals.cost.map(FuelFormat.money) ?? "—")
                    .font(.fuelReading(.title2, weight: .bold))
                    .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .contentTransition(reduceMotion ? .identity : .numericText())
                Text(intervalTitle(range))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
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
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.fuelYellow.opacity(colorScheme == .dark ? 0.30 : 0.38), lineWidth: 1)
            )

            // Tile 2: Avg Economy
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "leaf.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accentGreen)
                    Text("Avg Economy")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(totals.efficiency.map { ReportFormat.number($0, 1) } ?? "—")
                        .font(.fuelReading(.title2, weight: .bold))
                        .foregroundStyle(accentGreen)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .contentTransition(reduceMotion ? .identity : .numericText())
                    if totals.efficiency != nil {
                        Text("L/100")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(accentGreen.opacity(0.85))
                    }
                }
                Text(totals.litres.map { ReportFormat.number($0, 1) + " L used" } ?? "No fuel data")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))

            // Tile 3: Distance
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                    Text("Distance")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Text(totals.km.map { ReportFormat.number($0, 1) + " km" } ?? "—")
                    .font(.fuelReading(.headline, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .contentTransition(reduceMotion ? .identity : .numericText())
                if let c100 = totals.costPer100 {
                    Text(ReportFormat.dollars(c100) + " / 100 km")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))

            // Tile 4: Detailed Breakdown Link
            NavigationLink {
                ReportBreakdown(trips: periodTrips, vehicles: store.vehicles)
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Image(systemName: "chart.pie.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                        Text("Breakdown")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                    }
                    Text("\(totals.count) \(totals.count == 1 ? "drive" : "drives")")
                        .font(.fuelReading(.headline, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .contentTransition(reduceMotion ? .identity : .numericText())
                    Text("Vehicles & sources")
                        .font(.caption2)
                        .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                        .lineLimit(1)
                }
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("report.breakdown")
        }
    }

    // MARK: M5 Interactive Tap-to-Filter Spend Chart (With Average Reference Line)

    private func interactiveChartCard(
        series: SpendingSeries,
        range: Range<Date>,
        periodTrips: [Trip],
        selectedBucket: SpendingSeries.Bucket?
    ) -> some View {
        let buckets = series.buckets
        let nonZeroCosts = buckets.compactMap(\.cost).filter { $0 > 0 }
        let peak = max(1.0, nonZeroCosts.max() ?? 1.0)
        let averageCost: Double? = nonZeroCosts.isEmpty ? nil : (nonZeroCosts.reduce(0, +) / Double(nonZeroCosts.count))
        let hasAnySpend = buckets.contains { ($0.cost ?? 0) > 0 || $0.trips > 0 }
        let labelStep = max(1, Int(ceil(Double(buckets.count) / (period == .week ? 7.0 : 6.0))))

        let selectedBucketKm: Double? = selectedBucket.flatMap { bucket in
            let kms = periodTrips.filter { $0.start >= bucket.start && $0.start < bucket.end }.compactMap(\.km)
            return kms.isEmpty ? nil : kms.reduce(0, +)
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                if let bucket = selectedBucket {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SELECTED · \(bucketLabel(bucket.start, unit: series.unit, full: true).uppercased())")
                            .font(.caption2.weight(.bold))
                            .tracking(0.6)
                            .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                        HStack(spacing: 6) {
                            Text(bucket.cost.map(FuelFormat.money) ?? "—")
                                .font(.fuelReading(.headline, weight: .bold))
                            if let km = selectedBucketKm {
                                Text("· \(FuelFormat.number(km)) km")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                            Text("· \(bucket.trips) \(bucket.trips == 1 ? "drive" : "drives")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button("Show All") {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
                            selectedBucketID = nil
                        }
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.10), in: Capsule())
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Spend Timeline")
                            .font(.subheadline.weight(.bold))
                        Text("Tap any bar to filter drives below")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let avg = averageCost {
                        Text("Avg \(FuelFormat.money(avg))")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    }
                }
            }

            if hasAnySpend {
                ZStack(alignment: .bottom) {
                    // Subtle dashed average spend reference line
                    if let avg = averageCost {
                        let avgRatio = max(0.10, min(0.95, avg / peak))
                        GeometryReader { geo in
                            let yPos = geo.size.height * (1.0 - avgRatio)
                            Path { path in
                                path.move(to: CGPoint(x: 0, y: yPos))
                                path.addLine(to: CGPoint(x: geo.size.width, y: yPos))
                            }
                            .stroke(
                                Color.primary.opacity(0.18),
                                style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                            )
                        }
                        .frame(height: 92)
                        .padding(.bottom, 18)
                        .allowsHitTesting(false)
                    }

                    HStack(alignment: .bottom, spacing: buckets.count > 16 ? 3 : 6) {
                        ForEach(Array(buckets.enumerated()), id: \.element.id) { idx, bucket in
                            let cost = bucket.cost ?? 0
                            let ratio = cost > 0 ? max(0.10, min(1.0, cost / peak)) : (bucket.trips > 0 ? 0.08 : 0.04)
                            let isSelected = selectedBucketID == bucket.id
                            let isDimmed = selectedBucketID != nil && !isSelected
                            let isPeak = selectedBucketID == nil && cost > 0 && cost >= peak * 0.98

                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(reduceMotion ? nil : .snappy(duration: 0.24)) {
                                    selectedBucketID = (selectedBucketID == bucket.id) ? nil : bucket.id
                                }
                            } label: {
                                VStack(spacing: 5) {
                                    GeometryReader { barGeo in
                                        let barHeight = max(4, barGeo.size.height * ratio)
                                        VStack {
                                            Spacer(minLength: 0)
                                            RoundedRectangle(cornerRadius: buckets.count > 16 ? 3 : 6, style: .continuous)
                                                .fill(barFill(isSelected: isSelected, isDimmed: isDimmed, isPeak: isPeak, hasData: cost > 0 || bucket.trips > 0))
                                                .frame(height: barHeight)
                                                .shadow(
                                                    color: isSelected ? Color.fuelYellow.opacity(0.45) : .clear,
                                                    radius: isSelected ? 6 : 0,
                                                    y: 0
                                                )
                                        }
                                    }
                                    .frame(height: 92)

                                    Text(idx.isMultiple(of: labelStep) ? bucketLabel(bucket.start, unit: series.unit, full: false) : "")
                                        .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                                        .foregroundStyle(isSelected ? (colorScheme == .dark ? Color.fuelYellow : Color.fuelAction) : .secondary)
                                        .lineLimit(1)
                                        .frame(height: 13)
                                }
                                .frame(maxWidth: .infinity)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(bucketLabel(bucket.start, unit: series.unit, full: true)): \(bucket.cost.map(FuelFormat.money) ?? "No spend"), \(bucket.trips) drives")
                        }
                    }
                }
            } else {
                VStack(spacing: 4) {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.title3)
                        .foregroundStyle(.tertiary)
                    Text("No drives recorded in this period")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 86)
            }
        }
        .padding(16)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    private func barFill(isSelected: Bool, isDimmed: Bool, isPeak: Bool, hasData: Bool) -> Color {
        if isSelected { return Color.fuelYellow }
        if !hasData { return Color.primary.opacity(0.08) }
        if isDimmed { return Color.primary.opacity(0.15) }
        if isPeak { return Color.fuelYellow }
        return Color.fuelAction.opacity(0.84)
    }

    // MARK: Search & Log Trip Strip

    private var searchAndAddBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TextField("Search drives or tags…", text: $search)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))

            Button { showMissedTrip = true } label: {
                Label("Add", systemImage: "plus")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Date-Grouped Bordered Trip List

    private func tripListSection(
        displayedTrips: [Trip],
        groupedDays: [Date: [Trip]],
        selectedBucket: SpendingSeries.Bucket?,
        periodTripsEmpty: Bool
    ) -> some View {
        Group {
            if displayedTrips.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: selectedBucket != nil ? "calendar.badge.exclamationmark" : "road.lanes")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text(selectedBucket != nil ? "No drives in this slot" : (periodTripsEmpty ? "No drives in this period" : "No matching drives"))
                        .font(.headline)
                    if selectedBucket != nil {
                        Button("Show all drives in period") {
                            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                                selectedBucketID = nil
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.fuelAction)
                    } else if store.trips.isEmpty {
                        Button("Log a Trip") { showMissedTrip = true }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.fuelAction)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(groupedDays.keys.sorted(by: >), id: \.self) { day in
                        let dayTrips = groupedDays[day, default: []]
                        let dayCost = TripSummary(dayTrips).cost
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(day, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).year())
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if let dayCost {
                                    Text(FuelFormat.money(dayCost))
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2)
                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                }
                            }
                            .padding(.horizontal, 4)

                            VStack(spacing: 0) {
                                ForEach(dayTrips) { trip in
                                    NavigationLink(value: trip.id) {
                                        TripRow(trip: trip, includesDate: false, showEfficiencyPill: true)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button {
                                            quickSplitTrip = trip
                                        } label: {
                                            Label("Split fuel bill", systemImage: "person.2.fill")
                                        }
                                    }
                                    if trip.id != dayTrips.last?.id {
                                        Divider().padding(.leading, 14)
                                    }
                                }
                            }
                            .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                        }
                    }
                }
            }
        }
    }

    private func intervalTitle(_ range: Range<Date>) -> String {
        let start = range.lowerBound
        switch period {
        case .year: return start.formatted(.dateTime.year())
        case .month: return start.formatted(.dateTime.month(.wide).year())
        case .day: return start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        case .week, .custom:
            let lastDay = range.upperBound.addingTimeInterval(-1)
            return start.formatted(.dateTime.day().month(.abbreviated)) + " – " + lastDay.formatted(.dateTime.day().month(.abbreviated))
        }
    }

    private func bucketLabel(_ date: Date, unit: Calendar.Component, full: Bool) -> String {
        switch unit {
        case .hour: return date.formatted(.dateTime.hour(.defaultDigits(amPM: .abbreviated)))
        case .month: return full ? date.formatted(.dateTime.month(.wide).year()) : date.formatted(.dateTime.month(.abbreviated))
        case .year: return date.formatted(.dateTime.year())
        default:
            if full { return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }
            return period == .week ? date.formatted(.dateTime.weekday(.narrow)) : date.formatted(.dateTime.day())
        }
    }
}

// MARK: - Default Feed Tab (Polished F4 Milestones & Journal + Dynamic Live Widgets)

struct HistoryFeedView: View {
    @EnvironmentObject private var store: GarageStore
    @EnvironmentObject private var runtime: FuelRuntime
    @ObservedObject var tracking: TrackingController
    @ObservedObject private var social = SocialStore.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var biggestDrop: PriceDropHighlight?
    @State private var showFillUp = false

    private struct PriceDropHighlight: Equatable {
        let stationName: String
        let distanceMeters: Double
        let previousCents: Double
        let currentCents: Double
        let dropCents: Double
        let gradeLabel: String
    }

    private static let melbourneCenter = CLLocationCoordinate2D(latitude: -37.8136, longitude: 144.9631)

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

    private var activeVehicle: Vehicle? {
        store.vehicle(runtime.todaySelectedVehicleID) ?? store.activeVehicles.first
    }

    private var preferredGradeID: String {
        guard let fuel = activeVehicle?.fuelType.lowercased() else { return "U91" }
        if fuel == "diesel" { return StationPumpPrices.allDieselGradeID }
        return StationPumpPrices.preferredGradeID(for: fuel)
    }

    private var dropTaskKey: String {
        let loc = tracking.latestAvailableLocation?.coordinate
        let latBucket = loc.map { Int(($0.latitude * 200).rounded()) } ?? 0
        let lngBucket = loc.map { Int(($0.longitude * 200).rounded()) } ?? 0
        return "\(preferredGradeID)-\(latBucket)-\(lngBucket)-\(tracking.isDemo)"
    }

    var body: some View {
        let unassignedTrips = store.trips.filter { $0.vehicleID == nil }
        let activeStop = (runtime.activeFuelStop?.phase != .approved) ? runtime.activeFuelStop : nil
        let deferredStop = runtime.deferredFillUps.first
        let unsettledSplits = social.splits.filter { !$0.isAllSettled }
        let recentPreview = Array(store.trips.prefix(2))

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // DYNAMIC WIDGET 1: Possible Fill-Up Detected
                if let stop = activeStop {
                    detectedFillUpWidget(stop: stop)
                        .transition(.move(edge: .top).combined(with: .opacity))
                } else if let deferred = deferredStop {
                    deferredFillUpWidget(deferred: deferred)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                // DYNAMIC WIDGET 2: Unassigned Drive(s)
                if !unassignedTrips.isEmpty {
                    unassignedDrivesWidget(unassignedTrips: unassignedTrips)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                // DYNAMIC WIDGET 3: Unsettled Splits Card
                if !unsettledSplits.isEmpty {
                    unsettledSplitsWidget(splits: unsettledSplits)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                // DYNAMIC WIDGET 4: Biggest Fuel Price Drop Near You
                if let drop = biggestDrop {
                    biggestPriceDropWidget(drop: drop)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                // F4 CARD 1: Personal Best
                personalBestCard

                // F4 CARD 2: Quick Navigation Hub (Splits / My History / Log fill up)
                quickHubNavigationCard

                garageMilestoneCard

                monthlyRecapCard

                trackingStreakCard

                if !recentPreview.isEmpty {
                    recentPreviewCard(trips: recentPreview)
                }
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, InstrumentLayout.pageInset)
            .padding(.top, 8)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : .snappy(duration: 0.30), value: activeStop?.id)
            .animation(reduceMotion ? nil : .snappy(duration: 0.30), value: unassignedTrips.count)
            .animation(reduceMotion ? nil : .snappy(duration: 0.30), value: biggestDrop)
        }
        .background(Color(.systemGroupedBackground))
        .task(id: dropTaskKey) {
            await loadBiggestPriceDrop()
        }
        .fullScreenCover(isPresented: $showFillUp) {
            FillUpForm(vehicleID: activeVehicle?.id)
        }
        .sheet(item: $activeShareDriveSplitPrompt) { prompt in
            let people = Array(zip(prompt.participantIDs, prompt.participantNames)).map { (id: $0.0, name: $0.1) }
            TripSplitSheet(
                defaultTitle: prompt.title,
                defaultFuelCost: prompt.costAUD,
                distanceKM: prompt.distanceKM,
                preselectedPeople: people
            )
        }
    }

    @State private var activeShareDriveSplitPrompt: PendingShareDriveSplitPrompt?

    private func shareDriveSplitBanner(prompt: PendingShareDriveSplitPrompt) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "person.2.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.fuelYellow)
                Text("SPLIT YOUR SHAREDRIVE")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(Color.fuelYellow)
                Spacer()
                Text(FuelFormat.money(prompt.costAUD))
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text("Split \(prompt.title) (\(FuelFormat.number(prompt.distanceKM)) km) across \(prompt.participantIDs.count + 1) people?")
                .font(.subheadline.weight(.semibold))
            HStack(spacing: 10) {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    activeShareDriveSplitPrompt = prompt
                    social.pendingShareDriveSplit = nil
                } label: {
                    Text("Split Now")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    social.pendingShareDriveSplit = nil
                } label: {
                    Text("Dismiss")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 40)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.fuelYellow.opacity(0.45), lineWidth: 1))
    }

    // MARK: Dynamic Widget 0 — Incoming ShareDrive Invite Banner

    private func shareDriveInviteBanner(invite: ShareDriveInvite) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "car.2.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.fuelYellow)
                Text("SHAREDRIVE INVITE")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(Color.fuelYellow)
                Spacer()
                Text("Code \(invite.code)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Text("\(invite.hostName) invited you to join a live ShareDrive!")
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 10) {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    social.acceptPendingShareDriveInvite()
                    withAnimation(.snappy(duration: 0.30)) {
                        runtime.historySection = .shareDrive
                    }
                } label: {
                    Text("Join ShareDrive")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    social.declinePendingShareDriveInvite()
                } label: {
                    Text("Decline")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 40)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(Color.fuelYellow.opacity(colorScheme == .dark ? 0.14 : 0.16), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.fuelYellow.opacity(0.45), lineWidth: 1))
    }

    // MARK: Dynamic Widget 1 — Possible Fill-Up Detected

    private func detectedFillUpWidget(stop: FuelStopSuggestion) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle()
                    .fill(accentGreen)
                    .frame(width: 8, height: 8)
                Text("POSSIBLE FILL-UP DETECTED")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(accentGreen)
                Spacer()
                Text(stop.date, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Image(systemName: "fuelpump.fill")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .frame(width: 42, height: 42)
                    .background(accentGreen, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(stop.station)
                        .font(.headline)
                        .lineLimit(1)
                    if let cents = stop.suggestedCentsPerLitre {
                        Text("Suggested \(stop.fuelType ?? "fuel"): \(String(format: "%.1f", cents)) c/L")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Detected a fuel stop on your active drive.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    runtime.beginEnteringFuelStopOnPhone(stop.id)
                } label: {
                    Text("Enter Total")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(accentGreen, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    runtime.dismissFuelStop(stop.id)
                } label: {
                    Text("Dismiss")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 42)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(accentGreen.opacity(colorScheme == .dark ? 0.14 : 0.10), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(accentGreen.opacity(0.45), lineWidth: 1))
    }

    private func deferredFillUpWidget(deferred: DeferredFillUp) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "clock.badge.checkmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(accentGreen)
                Text("PENDING FILL-UP TO LOG")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(accentGreen)
                Spacer()
                Text(deferred.date, format: .dateTime.day().month(.abbreviated))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(deferred.station)
                    .font(.headline)
                if let cents = deferred.suggestedCentsPerLitre {
                    Text("Approved for later · \(String(format: "%.1f", cents)) c/L")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 10) {
                Button {
                    runtime.deferredFillUpPrompt = deferred
                } label: {
                    Text("Enter Total")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(accentGreen, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    runtime.dismissDeferredFillUp(deferred.id)
                } label: {
                    Text("Dismiss")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 42)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(accentGreen.opacity(colorScheme == .dark ? 0.14 : 0.10), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(accentGreen.opacity(0.45), lineWidth: 1))
    }

    // MARK: Dynamic Widget 2 — Unassigned Drive(s)

    private func unassignedDrivesWidget(unassignedTrips: [Trip]) -> some View {
        let count = unassignedTrips.count
        let latest = unassignedTrips[0]
        return Button {
            runtime.receipt(latest.id)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .frame(width: 42, height: 42)
                    .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(count == 1 ? "Unassigned Drive" : "\(count) Unassigned Drives")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text("\(latest.start.formatted(date: .abbreviated, time: .shortened))\(latest.km.map { " · \(FuelFormat.number($0)) km" } ?? "") · Tap to assign")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 4)

                Text("Fix")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.fuelYellow, in: Capsule())
            }
            .padding(14)
            .background(Color.fuelYellow.opacity(colorScheme == .dark ? 0.12 : 0.16), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.fuelYellow.opacity(0.45), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: Dynamic Widget 3 — Biggest Fuel Price Drop Near You

    private func biggestPriceDropWidget(drop: PriceDropHighlight) -> some View {
        let tankSavingsAUD = (drop.dropCents / 100.0) * 50.0
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                Text("BIGGEST PRICE DROP NEAR YOU")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                Spacer()
                Text(drop.gradeLabel)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.08), in: Capsule())
            }

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(drop.stationName)
                        .font(.headline)
                        .lineLimit(1)
                    Text("\(drop.distanceMeters < 1_000 ? "\(Int(drop.distanceMeters.rounded())) m" : String(format: "%.1f km", drop.distanceMeters / 1_000)) away · Save ~\(FuelFormat.money(tankSavingsAUD))/tank")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(String(format: "%.1f c/L", drop.currentCents))
                        .font(.fuelReading(.title3, weight: .bold))
                        .foregroundStyle(accentGreen)
                    HStack(spacing: 4) {
                        Text(String(format: "%.1f", drop.previousCents))
                            .strikethrough()
                            .foregroundStyle(.secondary)
                        Text(String(format: "↓ %.1fc", drop.dropCents))
                            .fontWeight(.bold)
                            .foregroundStyle(accentGreen)
                    }
                    .font(.caption2.monospacedDigit())
                }
            }

            HStack(spacing: 10) {
                Button { runtime.tab = 1 } label: {
                    Text("Show on Map")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Button { showFillUp = true } label: {
                    Text("Log Fill-Up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(Color.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    // MARK: F4 Card 1 — Hero Personal Best

    private var personalBestCard: some View {
        let bestDrive: (trip: Trip, lPer100: Double)? = store.trips.compactMap { trip in
            guard let km = trip.km, km >= 5, let litres = trip.litres, litres > 0 else { return nil }
            return (trip, (litres / km) * 100.0)
        }.min { $0.lPer100 < $1.lPer100 }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "trophy.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .frame(width: 24, height: 24)
                    .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text("PERSONAL BEST")
                    .font(.caption2.weight(.bold))
                    .tracking(0.9)
                    .foregroundStyle(Color.fuelYellow)
                Spacer()
                if let bestDrive {
                    Text(bestDrive.trip.start, format: .dateTime.day().month(.abbreviated))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }

            if let bestDrive {
                let car = store.vehicle(bestDrive.trip.vehicleID)
                let carName = car?.name ?? "Drive"
                Text("Most Efficient Drive")
                    .font(.headline)
                    .foregroundStyle(.white)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(String(format: "%.1f L/100", bestDrive.lPer100))
                        .font(.fuelReading(.title, weight: .bold))
                        .foregroundStyle(Color(red: 0.24, green: 0.84, blue: 0.44))
                    Text("\(carName)\(bestDrive.trip.km.map { " · \(FuelFormat.number($0)) km" } ?? "")")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }
                if let factoryAvg = car?.average, factoryAvg > bestDrive.lPer100 + 0.1 {
                    let saved = factoryAvg - bestDrive.lPer100
                    Text(String(format: "↓ %.1f L/100 better than your vehicle average", saved))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color(red: 0.24, green: 0.84, blue: 0.44))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }
            } else {
                Text("Your First Record Awaits")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("Complete a drive of 5 km or more to unlock your efficiency personal best.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.72))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color.fuelInk, Color(red: 0.11, green: 0.14, blue: 0.125)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.fuelYellow.opacity(0.36), lineWidth: 1)
        )
    }

    // MARK: F4 Card 2 — Garage Milestone with Progress Bar

    private var garageMilestoneCard: some View {
        let totalKm = store.trips.compactMap(\.km).reduce(0, +)
        let totalTrips = store.trips.count
        let car = activeVehicle
        let milestones: [Double] = [100, 250, 500, 1_000, 2_500, 5_000, 10_000, 25_000, 50_000, 100_000]
        let nextTarget = milestones.first(where: { $0 > totalKm }) ?? (ceil(totalKm / 50_000) * 50_000 + 50_000)
        let progress = max(0.04, min(1.0, totalKm / nextTarget))
        let shareMessage = "I've tracked \(FuelFormat.number(totalKm)) km across \(totalTrips) drives in FuelTrax!"

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VehicleArtwork(vehicle: car, size: 50, style: .thumbnail)
                    .frame(width: 60, height: 42)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(FuelFormat.number(totalKm)) km Tracked")
                        .font(.subheadline.weight(.bold))
                    Text("\(car?.name ?? "Garage") · \(totalTrips) \(totalTrips == 1 ? "trip" : "trips") logged")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if totalTrips > 0 {
                    ShareLink(item: shareMessage) {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.09))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color.fuelAction, Color.fuelYellow],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(12, geo.size.width * progress))
                    }
                }
                .frame(height: 6)

                HStack {
                    Text("Next milestone: \(Int(nextTarget).formatted()) km")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                }
            }
        }
        .padding(16)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    // MARK: F4 Card 3 — Monthly Summary

    private var monthlyRecapCard: some View {
        let monthRange = ReportPeriod.month.range(anchor: .now, through: .now)
        let monthTrips = store.trips.filter { monthRange.contains($0.start) }
        let summary = TripSummary(monthTrips)
        let longestKm = monthTrips.compactMap(\.km).max()
        let avgTripKm: Double? = {
            let kms = monthTrips.compactMap(\.km)
            guard !kms.isEmpty else { return nil }
            return kms.reduce(0, +) / Double(kms.count)
        }()
        let centsPerKm: Double? = summary.costPer100

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(Date.now.formatted(.dateTime.month(.wide))) Summary")
                        .font(.subheadline.weight(.bold))
                    Text("\(monthTrips.count) \(monthTrips.count == 1 ? "drive" : "drives") this month")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let cost = summary.cost {
                    Text(FuelFormat.money(cost))
                        .font(.fuelReading(.subheadline, weight: .bold))
                        .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.07), in: Capsule())
                }
            }

            HStack(spacing: 10) {
                recapTile(icon: "road.lanes", title: "Longest", value: longestKm.map { FuelFormat.number($0) + " km" } ?? "—")
                recapTile(icon: "gauge.with.dots.needle.67percent", title: "Avg Trip", value: avgTripKm.map { FuelFormat.number($0) + " km" } ?? "—")
                recapTile(icon: "dollarsign.circle", title: "Cost / km", value: centsPerKm.map { String(format: "%.0fc", $0) } ?? "—")
            }
        }
        .padding(16)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    private func recapTile(icon: String, title: String, value: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
            Text(value)
                .font(.fuelReading(.subheadline, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(cardBorder, lineWidth: 0.6))
    }

    // MARK: F4 Card 4 — Tracking Streak + 7-Day Activity Strip

    private var trackingStreakCard: some View {
        let cal = Calendar.current
        let uniqueDays = Set(store.trips.map { cal.startOfDay(for: $0.start) })
        let sortedDays = uniqueDays.sorted(by: >)
        var streak = 0
        let today = cal.startOfDay(for: .now)
        if let mostRecent = sortedDays.first {
            let gap = cal.dateComponents([.day], from: mostRecent, to: today).day ?? 99
            if gap <= 1 {
                var expected = mostRecent
                for day in sortedDays {
                    if day == expected {
                        streak += 1
                        expected = cal.date(byAdding: .day, value: -1, to: expected) ?? expected
                    } else {
                        break
                    }
                }
            }
        }

        let lastSevenDays: [Date] = (0..<7).reversed().compactMap { offset in
            cal.date(byAdding: .day, value: -offset, to: today)
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: streak > 0 ? "flame.fill" : "calendar")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(streak > 0 ? Color.fuelYellow : Color.secondary)
                    .frame(width: 40, height: 40)
                    .background(
                        (streak > 0 ? Color.fuelYellow.opacity(0.16) : Color.primary.opacity(0.06)),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(streak > 0 ? "\(streak)-Day Tracking Streak" : "\(uniqueDays.count) Active Driving Days")
                        .font(.subheadline.weight(.bold))
                    Text(streak > 0 ? "Keep logging drives to extend your streak" : "Start a drive or connect CarPlay to begin a streak")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
            }

            HStack(spacing: 6) {
                ForEach(lastSevenDays, id: \.self) { day in
                    let active = uniqueDays.contains(day)
                    let isToday = day == today
                    VStack(spacing: 4) {
                        Circle()
                            .fill(active ? Color.fuelYellow : Color.primary.opacity(0.10))
                            .frame(width: 10, height: 10)
                            .overlay(
                                Circle()
                                    .strokeBorder(isToday ? Color.primary.opacity(0.5) : .clear, lineWidth: 1.5)
                            )
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .font(.system(size: 10, weight: isToday ? .bold : .medium))
                            .foregroundStyle(isToday ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(14)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    // MARK: Recent Activity Mini-Preview

    private func recentPreviewCard(trips: [Trip]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Latest Drives")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Button("See all") {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.30, extraBounce: 0.04)) {
                        runtime.historySection = .history
                    }
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
            }

            VStack(spacing: 0) {
                ForEach(trips) { trip in
                    NavigationLink(value: trip.id) {
                        TripRow(trip: trip, includesDate: true, showEfficiencyPill: true)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if trip.id != trips.last?.id {
                        Divider()
                    }
                }
            }
        }
        .padding(16)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    // MARK: Unsettled Splits Feed Card

    private func unsettledSplitsWidget(splits: [TripSplit]) -> some View {
        let owedToMe = social.totalOwedToMe
        let iOwe = social.totalIOwe
        let openPeopleCount = splits.reduce(0) { $0 + $1.openCount }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "person.2.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .frame(width: 24, height: 24)
                    .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text("UNSETTLED SPLITS")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
                Spacer()
                Text("\(splits.count) \(splits.count == 1 ? "drive" : "drives") · \(openPeopleCount) open")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(owedToMe > 0.01 ? "Owed to you" : "You owe")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(FuelFormat.money(owedToMe > 0.01 ? owedToMe : iOwe))
                        .font(.fuelReading(.title3, weight: .bold))
                        .foregroundStyle(owedToMe > 0.01 ? accentGreen : .orange)
                }

                Spacer(minLength: 6)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.30, extraBounce: 0.04)) {
                        runtime.historySection = .splits
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("Settle up")
                        Image(systemName: "arrow.right")
                            .font(.caption2.weight(.bold))
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.fuelInk)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color.fuelYellow, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 6) {
                ForEach(splits.prefix(2)) { split in
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.30, extraBounce: 0.04)) {
                            runtime.historySection = .splits
                        }
                    } label: {
                        HStack {
                            Text(split.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer()
                            Text("\(split.openCount) unpaid · \(FuelFormat.money(split.totalAUD))")
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.fuelYellow.opacity(0.35), lineWidth: 1))
    }

    // MARK: Quick Navigation Hub Card (Second Card in Feed)

    private var quickHubNavigationCard: some View {
        VStack(spacing: 0) {
            quickHubRow(
                icon: "person.2.fill",
                tint: Color.fuelYellow,
                iconForeground: Color.fuelInk,
                title: "Splits",
                subtitle: "Split fuel price funds."
            ) {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.30, extraBounce: 0.04)) {
                    runtime.historySection = .splits
                }
            }

            Divider().padding(.leading, 54)

            quickHubRow(
                icon: "clock.arrow.circlepath",
                tint: Color.blue,
                iconForeground: .white,
                title: "My History",
                subtitle: "History of your trips."
            ) {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.30, extraBounce: 0.04)) {
                    runtime.historySection = .history
                }
            }

            Divider().padding(.leading, 54)

            quickHubRow(
                icon: "fuelpump.fill",
                tint: accentGreen,
                iconForeground: Color.fuelInk,
                title: "Log fill up",
                subtitle: "Log a fill-up now."
            ) {
                showFillUp = true
            }
        }
        .padding(.vertical, 4)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    private func quickHubRow(
        icon: String,
        tint: Color,
        iconForeground: Color,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(iconForeground)
                    .frame(width: 34, height: 34)
                    .background(tint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 6)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Load Biggest Nearby Fuel Price Drop

    @MainActor
    private func loadBiggestPriceDrop() async {
        let center: CLLocationCoordinate2D
        if let live = tracking.latestAvailableLocation?.coordinate, !tracking.isDemo {
            center = live
        } else {
            center = Self.melbourneCenter
        }

        do {
            let stations = try await StationPumpPrices.nearbyStations(
                latitude: center.latitude,
                longitude: center.longitude,
                radiusMeters: 10_000,
                maxResults: 60
            )
            guard !Task.isCancelled else { return }

            let grade = preferredGradeID
            let label = StationPumpPrices.shortGradeLabel(for: grade)
            var best: PriceDropHighlight?

            for station in stations {
                guard let current = station.quote(for: grade) else { continue }
                let history = station.history(for: grade)
                guard history.count >= 2 else { continue }
                let recentPeak = history.map(\.cents).max() ?? current.cents
                let drop = recentPeak - current.cents
                guard drop >= 0.5 else { continue }
                if best == nil || drop > best!.dropCents {
                    best = PriceDropHighlight(
                        stationName: station.brand ?? station.name,
                        distanceMeters: station.distanceMeters,
                        previousCents: recentPeak,
                        currentCents: current.cents,
                        dropCents: drop,
                        gradeLabel: label
                    )
                }
            }

            self.biggestDrop = best
        } catch {
            // Silently omit widget when offline or outside Victoria
        }
    }
}

// MARK: - Legacy TripsView (Retained for Guided Tour & Direct Preview Compatibility)

struct TripsView: View {
    @Environment(\.tourLandmarks) private var tour
    @EnvironmentObject var runtime: FuelRuntime
    @EnvironmentObject var store: GarageStore

    var body: some View {
        if let tour {
            Receipt(trip: tour.exampleTrip, isExample: true)
        } else {
            MergedHistoryView(vehicleID: $runtime.filter)
        }
    }
}

struct MissedTripForm: View {
    @EnvironmentObject var runtime: FuelRuntime
    @EnvironmentObject var store: GarageStore
    @Environment(\.dismiss) var dismiss
    let initial: UUID?
    @State private var vehicle: UUID?
    @State private var start = Date().addingTimeInterval(-1800)
    @State private var end = Date()
    @State private var distance = ""
    @State private var fuel = ""
    @State private var price = ""
    @State private var tag = ""
    private var trip: Trip {
        var result = Trip(vehicleID: vehicle, start: start, end: end, average: store.vehicle(vehicle)?.average(at: start),
             price: numeric(price).map { $0 / 100 } ?? vehicle.flatMap { store.price(for: $0, at: start) },
             originalKM: numeric(distance), originalDistanceSource: "Manual", enteredLitres: numeric(fuel),
             tag: tag.trimmingCharacters(in: .whitespacesAndNewlines))
        result.fuelTypeAtRecording = store.vehicle(vehicle)?.fuelType
        return result
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Vehicle", selection: $vehicle) {
                        Text("Unassigned").tag(nil as UUID?)
                        ForEach(store.vehicles) { VehiclePickerOption(vehicle: $0).tag(Optional($0.id)) }
                    }
                    DatePicker("Started", selection: $start, in: ...end)
                    DatePicker("Finished", selection: $end, in: start...max(Date(), start))
                }
                Section {
                    UnitField(label: "Distance", text: $distance, unit: "km", id: "missedKM")
                    if trip.fuelTypeAtRecording != "Electric" {
                        UnitField(label: "Fuel used", text: $fuel, unit: "L", id: "missedL")
                        if vehicle.flatMap({ store.price(for: $0, at: start) }) == nil {
                            UnitField(label: "Trip price", text: $price, unit: "c/L")
                        }
                    }
                    LabeledContent("Trip tag") {
                        TextField("Optional", text: $tag)
                            .multilineTextAlignment(.trailing)
                            .accessibilityLabel("Trip tag (optional)")
                    }
                } footer: { Text(trip.fuelTypeAtRecording == "Electric" ? "Enter the distance driven." : "Enter kilometres, litres, or both. Leave litres blank to use this car’s fuel average.") }
                Section("Trip cost") {
                    Text(trip.cost.map(FuelFormat.money) ?? (trip.price == nil ? "Price needed" : "Fuel needed")).font(.title.bold()).accessibilityIdentifier("missedCost")
                }
            }
            .navigationTitle("Log a Trip").navigationBarTitleDisplayMode(.inline)
            .onAppear { vehicle = initial ?? (store.activeVehicles.count == 1 ? store.activeVehicles.first?.id : nil) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let saved = trip
                        if store.save(saved) { dismiss(); runtime.receipt(saved.id); DriveAlerts.shared.saved(saved, in: store) }
                    }.disabled((distance.isEmpty && fuel.isEmpty) || [distance, fuel, price].contains { !$0.isEmpty && numeric($0) == nil }).accessibilityIdentifier("saveMissed")
                }
            }
        }
    }
}
