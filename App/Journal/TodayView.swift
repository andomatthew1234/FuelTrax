import SwiftUI
import MapKit
import CoreLocation
import FuelCore
import FuelReports
import FuelIntegrations
import FuelTracking

private enum TodaySheet: Int, Identifiable {
    case trip, vehicle, tracking
    var id: Self { self }
}

struct TodayView: View {
    @EnvironmentObject private var store: GarageStore
    @EnvironmentObject private var runtime: FuelRuntime
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    let tracking: TrackingController
    @State private var sheet: TodaySheet?
    @State private var showFillUp = false
    @State private var quickSplitTrip: Trip?

    private var cardBackground: Color {
        colorScheme == .dark ? Color(red: 0.10, green: 0.11, blue: 0.106) : Color(.secondarySystemGroupedBackground)
    }

    private var cardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.primary.opacity(0.09)
    }

    var body: some View {
        let date = runtime.dashboardDay
        let week = ReportPeriod.week.range(anchor: date, through: date)
        let filter = runtime.todaySelectedVehicleID
        let selectedVehicle = store.vehicle(filter)
        let weekTrips = store.trips.prefix { $0.start >= week.lowerBound }.filter {
            week.contains($0.start) && (filter == nil || $0.vehicleID == filter)
        }
        let totals = TripSummary(weekTrips)
        let recent = Array(store.trips.lazy.filter { filter == nil || $0.vehicleID == filter }.prefix(4))

        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                compactTopBar(date: date, vehicle: selectedVehicle)

                TodayHeroDriveCard(
                    tracking: tracking,
                    sheet: $sheet,
                    showFillUp: $showFillUp,
                    weekTotals: totals,
                    weekTripCount: weekTrips.count
                )

                TodayFuelMapCard(
                    tracking: tracking,
                    vehicle: selectedVehicle,
                    cardBackground: cardBackground,
                    cardBorder: cardBorder
                ) {
                    runtime.tab = 1
                }

                weeklyTrendCard(weekTrips: weekTrips, week: week, filter: filter, totals: totals)

                recentTripsCard(recent: recent, filter: filter)
            }
            .frame(maxWidth: InstrumentLayout.readingWidth)
            .padding(.horizontal, InstrumentLayout.pageInset)
            .padding(.top, 6)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .keepTourTargetVisible(.start)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: filter)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sheet) { presented in
            switch presented {
            case .trip: MissedTripForm(initial: runtime.todaySelectedVehicleID)
            case .vehicle: VehicleForm()
            case .tracking:
                NavigationStack {
                    TrackingStatusView(
                        controller: tracking,
                        vehicles: Dictionary(uniqueKeysWithValues: store.activeVehicles.map { ($0.id, $0.name) })
                    )
                }
            }
        }
        .fullScreenCover(isPresented: $showFillUp) {
            FillUpForm(vehicleID: runtime.todaySelectedVehicleID)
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

    // MARK: - Compact Single-Row Top Bar (Today | Centered in Demo, Right when Normal)

    private func compactTopBar(date: Date, vehicle: Vehicle?) -> some View {
        let carDropdown = Menu {
            Picker(
                "Driving vehicle",
                selection: Binding(
                    get: { runtime.todaySelectedVehicleID },
                    set: { runtime.selectTodayVehicle($0) }
                )
            ) {
                ForEach(store.activeVehicles) { car in
                    VehiclePickerOption(vehicle: car).tag(Optional(car.id))
                }
                Text("Assign after drive").tag(nil as UUID?)
            }
        } label: {
            HStack(spacing: 6) {
                if let vehicle {
                    VehicleArtwork(vehicle: vehicle, size: 24, style: .thumbnail)
                        .frame(width: 30, height: 20)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "car.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                Text(vehicle?.name ?? "Assign")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(cardBackground, in: Capsule())
            .contentShape(Capsule())
        }
        .tint(.primary)
        .accessibilityLabel("Driving vehicle, " + (vehicle?.name ?? "Assign after drive"))
        .accessibilityIdentifier("drivingVehicle")

        return ZStack {
            HStack(alignment: .center, spacing: 8) {
                Text("Today")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 8)

                if runtime.demo {
                    Button {
                        runtime.switchGarage(demo: false)
                    } label: {
                        Text("Exit demo")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.fuelAction)
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background(cardBackground, in: Capsule())
                            .overlay(Capsule().strokeBorder(cardBorder, lineWidth: 1))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    if !Calendar.current.isDateInToday(date) {
                        Button {
                            runtime.showToday()
                        } label: {
                            Text("Back to today")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.fuelAction)
                                .padding(.horizontal, 10)
                                .frame(height: 36)
                                .background(cardBackground, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    carDropdown
                }
            }

            if runtime.demo {
                carDropdown
            }
        }
        .frame(height: 36)
    }

    // MARK: - 2-Column Equal-Height Action Row (Log Fill-Up & Last Trip)

    private func quickActionRow(lastTrip: Trip?) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))

        return layout {
            Button { showFillUp = true } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "fuelpump.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.fuelInk)
                            .frame(width: 28, height: 28)
                            .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .accessibilityHidden(true)
                        Text("Log Fill-Up")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    Text("Receipt or manual")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 82, maxHeight: .infinity, alignment: .leading)
                .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)

            if let lastTrip {
                Button { runtime.receipt(lastTrip.id) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Last Trip")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(lastTrip.cost.map(FuelFormat.money) ?? "—")
                                .font(.fuelReading(.headline, weight: .bold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            if let km = lastTrip.km {
                                Text("· \(FuelFormat.number(km)) km")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                        Text(lastTrip.tag.isEmpty ? lastTrip.start.formatted(date: .abbreviated, time: .shortened) : lastTrip.tag)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 82, maxHeight: .infinity, alignment: .leading)
                    .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                    .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                Button { sheet = .trip } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "plus.circle.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.fuelAction)
                                .frame(width: 28, height: 28)
                                .background(Color.fuelAction.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .accessibilityHidden(true)
                            Text("Add a Trip")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                        Text("Log a past drive")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 82, maxHeight: .infinity, alignment: .leading)
                    .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
                    .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Weekly Spend Bar Chart Card

    private func weeklyTrendCard(
        weekTrips: [Trip],
        week: Range<Date>,
        filter: UUID?,
        totals: TripSummary
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("This week")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Text("\(weekTrips.count) \(weekTrips.count == 1 ? "trip" : "trips")\(totals.hasIncompleteCost ? " · Known spend" : "")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    runtime.filter = filter
                    runtime.openDashboardReport(period: .week)
                } label: {
                    HStack(spacing: 4) {
                        Text("Reports")
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.fuelAction)
                }
                .accessibilityLabel("Open filtered reports")
            }

            SpendTrendChart(trips: weekTrips, range: week, period: .week, compact: true)
                .frame(height: 88)
        }
        .padding(16)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(cardBorder, lineWidth: 1))
    }

    // MARK: - Recent Trips Card

    private func recentTripsCard(recent: [Trip], filter: UUID?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Recent trips")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                HStack(spacing: 14) {
                    Button {
                        sheet = .trip
                    } label: {
                        Label("Add", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.fuelAction)
                    }
                    Button("See all") {
                        runtime.filter = filter
                        runtime.tripsFilter = filter
                        runtime.historySection = .history
                        runtime.tab = 2
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.fuelAction)
                }
            }

            if recent.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("No trips yet").font(.subheadline.weight(.semibold))
                    Text("Your completed drives will appear here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(recent) { trip in
                        Button { runtime.receipt(trip.id) } label: {
                            TripRow(trip: trip)
                                .padding(.vertical, 8)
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
                        if trip.id != recent.last?.id {
                            Divider()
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

// MARK: - Hero Driving Card (V2 Precision Instrument Style)

private struct TodayHeroDriveCard: View {
    @EnvironmentObject private var store: GarageStore
    @EnvironmentObject private var runtime: FuelRuntime
    @Environment(\.tourLandmarks) private var tour
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject var tracking: TrackingController
    @Binding var sheet: TodaySheet?
    @Binding var showFillUp: Bool
    let weekTotals: TripSummary
    let weekTripCount: Int

    @State private var towingSetup = false
    @State private var pairingVehicleID: UUID?
    @State private var isStartingDrive = false
    @State private var startPulse = false

    private var selectedVehicle: Vehicle? {
        store.vehicle(runtime.todaySelectedVehicleID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let drive = tracking.active, let trip = runtime.activeTrip() {
                activeDriveContent(drive: drive, trip: trip)
            } else {
                idleDriveContent
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.fuelInk, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1)
        )
        .animation(reduceMotion ? nil : .snappy(duration: 0.26), value: tracking.active?.id)
        .sheet(isPresented: $towingSetup) {
            if let vehicle = selectedVehicle {
                TowingSetup(vehicle: vehicle)
            }
        }
        .sheet(isPresented: Binding(get: { pairingVehicleID != nil }, set: { if !$0 { pairingVehicleID = nil } })) {
            if let id = pairingVehicleID {
                NavigationStack {
                    PairingView(controller: tracking, vehicleID: id)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { pairingVehicleID = nil }
                            }
                        }
                }
            }
        }
    }

    private func activeDriveContent(drive: ActiveRecording, trip: Trip) -> some View {
        let driveVehicle = store.vehicle(drive.vehicleID)
        return Button { runtime.openDrivingMode(drive.id) } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    if trip.drivingCondition == .towing,
                       driveVehicle?.appearance.isPrado == true {
                        TowingConvoyArtwork(vehicle: driveVehicle, height: 50)
                    } else {
                        VehicleArtwork(vehicle: driveVehicle, size: 52, style: .hero)
                            .frame(maxWidth: 108, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color.fuelYellow)
                                .frame(width: 7, height: 7)
                            Text("LIVE TRIP")
                                .font(.caption2.weight(.bold))
                                .tracking(1)
                                .foregroundStyle(Color.fuelYellow)
                        }
                        Text(driveVehicle?.name ?? drive.context?.vehicleName ?? "Unassigned vehicle")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .accessibilityIdentifier("recordingVehicle")
                    }
                    Spacer(minLength: 6)
                    Text(trip.cost.map(FuelFormat.money) ?? "—")
                        .font(.fuelReading(.title3, weight: .bold))
                        .foregroundStyle(.white)
                }

                HStack(spacing: 8) {
                    Image(systemName: "location.fill")
                        .foregroundStyle(Color.fuelYellow)
                        .accessibilityHidden(true)
                    Text(trip.km.map { FuelFormat.number($0) + " km" } ?? "Distance pending")
                    Text("·")
                    Text(drive.startedAt, style: .timer).monospacedDigit()
                    Spacer()
                    Text("Open")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.fuelYellow)
                    Image(systemName: "chevron.up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.fuelYellow)
                        .accessibilityHidden(true)
                }
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.82))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("recordControl")
        .accessibilityHint("Expands the current trip")
    }

    private var idleDriveContent: some View {
        let topLayout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))

        return VStack(alignment: .leading, spacing: 14) {
            topLayout {
                vehicleVisual
                    .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 156, minHeight: 74, maxHeight: 86, alignment: .leading)

                if !typeSize.isAccessibilitySize {
                    Spacer(minLength: 4)
                }

                VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 5) {
                    if tour == nil {
                        drivingModeMenu
                    }

                    Text(weekTotals.cost.map(FuelFormat.money) ?? "—")
                        .font(.fuelReading(.title2, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .accessibilityIdentifier("weekCost")

                    Text(weeklySubtitle)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }

            if tour == nil && (runtime.drivingCondition == .dynamic || runtime.drivingCondition == .towing) {
                drivingEnvironmentRow
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            let startLabel = HStack(spacing: 8) {
                Image(systemName: isStartingDrive ? "bolt.car.fill" : "play.fill")
                    .font(.headline.weight(.bold))
                    .symbolEffect(.bounce, value: isStartingDrive)
                Text(isStartingDrive ? "Starting Drive…" : "Start Driving")
                    .font(.headline.weight(.bold))
            }
            .frame(maxWidth: .infinity, minHeight: 52)

            if tour == nil {
                Button {
                    guard !isStartingDrive else { return }
                    UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                    if reduceMotion {
                        runtime.startFromToday()
                    } else {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.62)) {
                            isStartingDrive = true
                            startPulse = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.34) {
                            runtime.startFromToday()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                isStartingDrive = false
                                startPulse = false
                            }
                        }
                    }
                } label: {
                    ZStack {
                        if startPulse {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.fuelYellow.opacity(0.65), lineWidth: 2.5)
                                .scaleEffect(startPulse ? 1.07 : 1.0)
                                .opacity(startPulse ? 0 : 1)
                                .animation(.easeOut(duration: 0.38), value: startPulse)
                        }
                        startLabel
                            .foregroundStyle(Color.fuelInk)
                            .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .scaleEffect(isStartingDrive ? 0.96 : 1.0)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("recordControl")
            } else {
                startLabel
                    .foregroundStyle(Color.fuelInk)
                    .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .tourTarget(.start)
                    .accessibilityHidden(true)
            }

            HStack(spacing: 10) {
                Button { sheet = .tracking } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(tracking.distanceEnabled ? Color.green : Color.white.opacity(0.45))
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text(locationSummary)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.72))
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.45))
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens tracking settings")

                Spacer(minLength: 4)

                if store.activeVehicles.isEmpty {
                    Button("Add Vehicle", systemImage: "plus") { sheet = .vehicle }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.fuelYellow)
                        .accessibilityIdentifier("addVehicle")
                    if store.vehicles.isEmpty && store.trips.isEmpty && !runtime.demo {
                        Button("Try Demo") { runtime.switchGarage(demo: true) }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                            .accessibilityIdentifier("tryDemo")
                    }
                } else {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showFillUp = true
                    } label: {
                        Label("Log Fill-Up", systemImage: "fuelpump.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.11), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("todayLogFillUp")
                }
            }
        }
    }

    @ViewBuilder
    private var vehicleVisual: some View {
        if let vehicle = selectedVehicle {
            if runtime.drivingCondition == .towing, vehicle.appearance.isPrado {
                TowingConvoyArtwork(vehicle: vehicle, height: 74)
            } else {
                VehicleArtwork(vehicle: vehicle, size: 78, style: .hero)
            }
        } else {
            HStack(spacing: 10) {
                Image(systemName: "steeringwheel")
                    .font(.title2)
                    .foregroundStyle(Color.fuelYellow)
                Text("No vehicle\nselected")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .accessibilityHidden(true)
        }
    }

    private func modeMenuButton(for condition: DrivingCondition) -> some View {
        Button {
            if condition == .towing {
                towingSetup = true
            } else if condition == .pairDongle {
                runtime.drivingCondition = .pairDongle
                runtime.towWeightKG = nil
                if let id = runtime.todaySelectedVehicleID,
                   var vehicle = store.vehicle(id) {
                    if vehicle.mode != .dongle {
                        vehicle.mode = .dongle
                        store.save(vehicle)
                    }
                    tracking.adapter.activeFuelType = vehicle.fuelType
                    pairingVehicleID = id
                }
            } else {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
                    runtime.drivingCondition = condition
                    runtime.towWeightKG = nil
                }
            }
        } label: {
            if runtime.drivingCondition == condition {
                Label(condition.title, systemImage: "checkmark")
            } else {
                Text(condition.title)
            }
            Text(condition.detail)
        }
        .disabled((condition == .pairDongle || condition == .towing) && runtime.todaySelectedVehicleID == nil)
    }

    private var drivingModeMenu: some View {
        Menu {
            // Main modes
            modeMenuButton(for: .dynamic)
            modeMenuButton(for: .towing)

            // Expandable More Modes submenu
            Menu("More Modes") {
                modeMenuButton(for: .combined)
                modeMenuButton(for: .city)
                modeMenuButton(for: .highway)
                modeMenuButton(for: .manualInput)
            }

            Divider()

            modeMenuButton(for: .pairDongle)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "road.lanes")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color.fuelYellow)
                    .accessibilityHidden(true)
                Text(
                    runtime.drivingCondition.title
                    + (runtime.drivingCondition == .towing ? runtime.towWeightKG.map { " · \(Int($0)) kg" } ?? "" : "")
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.65))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.09), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        }
        .accessibilityLabel(
            "Driving mode: " + runtime.drivingCondition.title
            + (runtime.drivingCondition == .towing ? runtime.towWeightKG.map { ", \(Int($0)) kilograms" } ?? "" : "")
        )
        .accessibilityIdentifier("drivingCondition")
    }

    private var drivingEnvironmentRow: some View {
        Menu {
            ForEach(DrivingEnvironment.allCases) { env in
                Button {
                    runtime.drivingEnvironment = env
                } label: {
                    if runtime.drivingEnvironment == env {
                        Label(env.title, systemImage: "checkmark")
                    } else {
                        Text(env.title)
                    }
                    Text(env.detail)
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "map.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.fuelYellow)
                    .accessibilityHidden(true)
                Text("Where are you driving?")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.68))
                Spacer(minLength: 4)
                Text(runtime.drivingEnvironment.title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.6))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.11), lineWidth: 1)
            )
        }
        .accessibilityLabel("Where are you driving? \(runtime.drivingEnvironment.title)")
        .accessibilityIdentifier("drivingEnvironment")
    }

    private var weeklySubtitle: String {
        if let avg = selectedVehicle?.average, avg > 0 {
            return String(format: "this week · %.1f L/100", avg)
        }
        return "this week · \(weekTripCount) \(weekTripCount == 1 ? "trip" : "trips")"
    }

    private var locationSummary: String {
        if tracking.isDemo { return "Demo GPS" }
        if !tracking.distanceEnabled || tracking.locationStatus == .denied || tracking.locationStatus == .restricted {
            return "GPS off"
        }
        if tracking.locationStatus == .notDetermined {
            return "Enable GPS for distance"
        }
        return "GPS ready"
    }
}

// MARK: - V2 Signature Horizontal Map Rectangle Card (55% Map / 45% Readout)

private struct TodayFuelMapCard: View {
    @ObservedObject var tracking: TrackingController
    let vehicle: Vehicle?
    let cardBackground: Color
    let cardBorder: Color
    let onTap: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme

    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: -37.8136, longitude: 144.9631),
            latitudinalMeters: 5_500,
            longitudinalMeters: 5_500
        )
    )
    @State private var bestStation: StationPumpPrices.NearbyStation?
    @State private var cheapestStation: StationPumpPrices.NearbyStation?
    @State private var isLoading = true

    private static let melbourneCenter = CLLocationCoordinate2D(latitude: -37.8136, longitude: 144.9631)

    private var preferredGradeID: String {
        guard let fuel = vehicle?.fuelType.lowercased() else { return "U91" }
        if fuel == "diesel" { return StationPumpPrices.allDieselGradeID }
        return StationPumpPrices.preferredGradeID(for: fuel)
    }

    private var taskKey: String {
        let loc = tracking.latestAvailableLocation?.coordinate
        let latBucket = loc.map { Int(($0.latitude * 200).rounded()) } ?? 0
        let lngBucket = loc.map { Int(($0.longitude * 200).rounded()) } ?? 0
        return "\(preferredGradeID)-\(latBucket)-\(lngBucket)-\(tracking.isDemo)"
    }

    private var mapPins: [StationPumpPrices.NearbyStation] {
        var result: [StationPumpPrices.NearbyStation] = []
        if let cheapest = cheapestStation {
            result.append(cheapest)
        }
        if let best = bestStation, best.id != cheapestStation?.id {
            result.append(best)
        }
        return result
    }

    var body: some View {
        Button(action: onTap) {
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(spacing: 0) {
                        miniMapView
                            .frame(height: 136)
                        Divider()
                        readoutPanel
                    }
                } else {
                    GeometryReader { geo in
                        let mapWidth = max(140, geo.size.width * 0.54)
                        HStack(spacing: 0) {
                            miniMapView
                                .frame(width: mapWidth, height: geo.size.height)
                            Rectangle()
                                .fill(cardBorder)
                                .frame(width: 1)
                            readoutPanel
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        }
                    }
                    .frame(height: 150)
                }
            }
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(cardBorder, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("nearbyFuelStationsButton")
        .accessibilityLabel(accessibilitySummary)
        .task(id: taskKey) {
            await loadPreview()
        }
    }

    private var miniMapView: some View {
        Map(position: $cameraPosition, interactionModes: []) {
            UserAnnotation()
            ForEach(mapPins) { station in
                let isBest = station.id == bestStation?.id
                let priceText = station.quote(for: preferredGradeID).map { String(format: "%.1f", $0.cents) } ?? "—"
                Annotation(
                    station.brand ?? station.name,
                    coordinate: CLLocationCoordinate2D(latitude: station.latitude, longitude: station.longitude)
                ) {
                    Text(priceText)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isBest ? Color.white : Color.fuelInk)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(isBest ? Color.green : Color.fuelYellow)
                        )
                        .overlay(
                            Capsule().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5)
                        )
                        .shadow(color: .black.opacity(0.28), radius: 3, y: 1)
                }
            }
        }
        .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
        .allowsHitTesting(false)
        .clipped()
    }

    private var readoutPanel: some View {
        let bestQuote = bestStation?.quote(for: preferredGradeID)
        let greenColor: Color = colorScheme == .dark
            ? Color(red: 0.24, green: 0.84, blue: 0.44)
            : Color(red: 0.08, green: 0.56, blue: 0.25)

        return VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 3) {
                Text("BEST VALUE")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(StationPumpPrices.shortGradeLabel(for: preferredGradeID))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.08), in: Capsule())
                    .lineLimit(1)
            }

            Spacer(minLength: 2)

            if let bestStation, let bestQuote {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(String(format: "%.1f", bestQuote.cents))
                            .font(.fuelReading(.title3, weight: .bold))
                            .foregroundStyle(greenColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text("c/L")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(greenColor.opacity(0.85))
                    }

                    Text(bestStation.brand ?? bestStation.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(formatDistance(bestStation.distanceMeters))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else if isLoading {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Finding nearby prices…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Nearby Fuel")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("View live pump prices")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 2)

            HStack(spacing: 4) {
                Text("Open Map")
                Image(systemName: "arrow.right")
                    .font(.caption2.weight(.bold))
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(colorScheme == .dark ? Color.fuelYellow : Color.fuelAction)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accessibilitySummary: String {
        if let bestStation, let quote = bestStation.quote(for: preferredGradeID) {
            let name = bestStation.brand ?? bestStation.name
            return "Nearby fuel stations. Best value \(String(format: "%.1f", quote.cents)) cents per litre at \(name), \(formatDistance(bestStation.distanceMeters)). Open fuel map."
        }
        return "Nearby fuel stations. Open fuel map."
    }

    private func formatDistance(_ meters: Double) -> String {
        if meters < 1_000 {
            return "\(Int(meters.rounded())) m away"
        }
        return String(format: "%.1f km away", meters / 1_000)
    }

    @MainActor
    private func loadPreview() async {
        isLoading = true
        let center: CLLocationCoordinate2D
        if let live = tracking.latestAvailableLocation?.coordinate, !tracking.isDemo {
            center = live
        } else {
            center = Self.melbourneCenter
        }

        let defaultRegion = MKCoordinateRegion(
            center: center,
            latitudinalMeters: 5_500,
            longitudinalMeters: 5_500
        )
        cameraPosition = .region(defaultRegion)

        do {
            let fetched = try await StationPumpPrices.nearbyStations(
                latitude: center.latitude,
                longitude: center.longitude,
                radiusMeters: 8_500,
                maxResults: 60
            )
            guard !Task.isCancelled else { return }

            let grade = preferredGradeID
            let priced = fetched.filter { $0.quote(for: grade) != nil }

            let cheapest = priced.min { lhs, rhs in
                let l = lhs.quote(for: grade)?.cents ?? .greatestFiniteMagnitude
                let r = rhs.quote(for: grade)?.cents ?? .greatestFiniteMagnitude
                if l != r { return l < r }
                return lhs.distanceMeters < rhs.distanceMeters
            }

            let lPer100 = vehicle?.average ?? 8.5
            let assumedFill = 50.0
            let best = priced.min { lhs, rhs in
                let lCost = estimatedTotalAUD(station: lhs, grade: grade, lPer100: lPer100, fillLitres: assumedFill)
                let rCost = estimatedTotalAUD(station: rhs, grade: grade, lPer100: lPer100, fillLitres: assumedFill)
                return lCost < rCost
            }

            self.cheapestStation = cheapest
            self.bestStation = best ?? cheapest
            self.isLoading = false

            if let focus = self.bestStation {
                let midLat = (center.latitude + focus.latitude) / 2.0
                let midLng = (center.longitude + focus.longitude) / 2.0
                let spanMeters = max(3_200, focus.distanceMeters * 2.4)
                cameraPosition = .region(
                    MKCoordinateRegion(
                        center: CLLocationCoordinate2D(latitude: midLat, longitude: midLng),
                        latitudinalMeters: spanMeters,
                        longitudinalMeters: spanMeters
                    )
                )
            }
        } catch {
            if !Task.isCancelled {
                isLoading = false
            }
        }
    }

    private func estimatedTotalAUD(
        station: StationPumpPrices.NearbyStation,
        grade: String,
        lPer100: Double,
        fillLitres: Double
    ) -> Double {
        guard let cents = station.quote(for: grade)?.cents else { return .greatestFiniteMagnitude }
        let pricePerLitre = cents / 100.0
        let roadKm = (station.distanceMeters / 1_000.0) * 1.25
        let driveLitres = (roadKm / 100.0) * lPer100 * 1.12
        return (fillLitres + driveLitres) * pricePerLitre
    }
}

// MARK: - Towing Setup Sheet

private struct TowingSetup: View {
    let vehicle: Vehicle
    @EnvironmentObject private var store: GarageStore
    @EnvironmentObject private var runtime: FuelRuntime
    @Environment(\.dismiss) private var dismiss
    @State private var capacityText: String

    init(vehicle: Vehicle) {
        self.vehicle = vehicle
        _capacityText = State(initialValue: vehicle.ratedTowCapacityKG.map { String(Int($0)) } ?? "")
    }

    private var capacity: Double? {
        guard let value = ReportFormat.parse(capacityText), value >= 100, value <= 3_500 else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(vehicle.name).font(.headline)
                    LabeledContent("Rated braked tow limit") {
                        TextField("Required", text: $capacityText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("towCapacity")
                        Text("kg")
                    }
                } footer: {
                    Text("Use the limit for your exact vehicle, towbar and trailer setup. FuelTrax does not check legal towing limits.")
                }
                if let capacity {
                    Section {
                        ForEach(TowWeightPreset.allCases) { preset in
                            let weight = preset.kilograms(for: capacity)
                            Button {
                                var updated = vehicle
                                updated.towCapacityKG = capacity
                                guard store.save(updated) else { return }
                                runtime.towWeightKG = weight
                                runtime.drivingCondition = .towing
                                dismiss()
                            } label: {
                                LabeledContent(preset.title, value: "\(Int(weight)) kg")
                            }
                            .accessibilityIdentifier("towPreset.\(preset.title)")
                        }
                    } header: {
                        Text("Trailer weight")
                    } footer: {
                        Text("Choose the loaded trailer weight, including its contents. Towing adjusts the Automatic estimate for added load and an assumed trailer profile.")
                    }
                }
            }
            .navigationTitle("Towing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
