import SwiftUI
import MapKit
import CoreLocation
import FuelCore
import FuelTracking
import FuelIntegrations

/// The full-screen presentation and tab accessory project the same manual recording.
struct DrivingMode: View {
    @ObservedObject var runtime: FuelRuntime
    @ObservedObject var tracking: TrackingController
    let driveID: UUID
    let mapAppearance: ColorScheme
    let hidesMovingLabels: Bool
    let minimise: () -> Void
    let mapRegion: JourneyMapGestureRegion

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var costSize: CGFloat = 52
    @State private var showingFuelFinder = false

    var body: some View {
        ZStack {
            Color.fuelInstrument.ignoresSafeArea()
            if let drive = tracking.active, drive.id == driveID, let trip = runtime.activeTrip() {
                VStack(spacing: 0) {
                    header(drive)
                    GeometryReader { space in
                        if space.size.width > 650 && space.size.height < 450 && !typeSize.isAccessibilitySize {
                            HStack(alignment: .top, spacing: 18) {
                                map.frame(width: space.size.width * 0.48)
                                ScrollView { readings(trip) }
                                    .scrollBounceBehavior(.basedOnSize)
                            }
                            .padding(.horizontal, 18)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 18) {
                                    map.frame(height: min(350, max(195, space.size.height * 0.48)))
                                    readings(trip)
                                }
                                .frame(maxWidth: 660)
                                .padding(.horizontal, 18)
                                .frame(maxWidth: .infinity)
                            }
                            .scrollBounceBehavior(.basedOnSize)
                        }
                    }
                    stopButton
                }
                .foregroundStyle(.white)
            }
        }
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $showingFuelFinder) {
            DriveFuelStationFinderSheet(
                tracking: tracking,
                vehicle: tracking.active.flatMap { runtime.store.vehicle($0.vehicleID) }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    private var map: some View {
        JourneyMap(tracking: tracking, vehicle: tracking.active.flatMap { runtime.store.vehicle($0.vehicleID) }, gestureRegion: mapRegion)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(.rect(cornerRadius: 19))
            .environment(\.colorScheme, mapAppearance)
    }

    private func header(_ drive: ActiveRecording) -> some View {
        let vehicle = runtime.store.vehicle(drive.vehicleID)
        let name = vehicle?.name ?? drive.context?.vehicleName ?? "Assign after drive"
        let details = [drive.context?.fuelType ?? vehicle?.fuelType,
                       drive.context?.drivingCondition == .towing
                           ? drive.context?.towWeightKG.map { "Towing · \(Int($0)) kg" }
                           : drive.context?.drivingCondition?.title,
                       tracking.isDemo ? "Demo drive" : nil]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return HStack(spacing: 12) {
            Group {
                if drive.context?.drivingCondition == .towing && vehicle?.appearance.supportsTowingPreview == true {
                    TowingConvoyArtwork(vehicle: vehicle, height: 54)
                } else {
                    VehicleArtwork(vehicle: vehicle, size: 54, style: .thumbnail)
                }
            }
                .journeyField(.mark, expanded: true, hidden: hidesMovingLabels)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.title3.weight(.semibold))
                    .lineLimit(2)
                    .accessibilityIdentifier("driveVehicle")
                    .journeyField(.vehicle, expanded: true, hidden: hidesMovingLabels)
                if !details.isEmpty {
                    Text(details).font(.subheadline).foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 4)
            Button(action: minimise) {
                Image(systemName: "chevron.down")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.09), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Minimise trip")
            .accessibilityHint("Returns to the app and keeps recording")
            .accessibilityIdentifier("driveMinimise")
        }
        .frame(maxWidth: 660)
        .padding(.horizontal, 18)
        .padding(.top, 4)
        .padding(.bottom, 12)
        .contentShape(Rectangle())
        .accessibilityAction(.escape, minimise)
    }

    private func readings(_ trip: Trip) -> some View {
        let amount = trip.cost.map(FuelFormat.money)
        let missing = trip.activeMissingCostLabel ?? "Fuel needed"
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Trip cost")
                    .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Text(amount ?? "—")
                    .font(.system(size: min(costSize, 92), weight: .semibold, design: .rounded))
                    .monospacedDigit().foregroundStyle(Color.fuelYellow)
                    .contentTransition(reduceMotion ? .identity : .numericText())
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: amount)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityLabel(amount ?? missing)
                    .accessibilityIdentifier("drivingModeCost")
                    .journeyField(.cost, expanded: true, hidden: hidesMovingLabels)
                Text(amount == nil ? missing : sourceDescription(trip))
                    .font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityIdentifier("driveSource")
            }
            Divider()
            let columns = [GridItem](repeating: .init(.flexible(), spacing: 12, alignment: .topLeading),
                                     count: typeSize.isAccessibilitySize ? 1 : 2)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                metric("Distance") { measurement(trip.km, unit: "km", digits: 1) }
                metric("Fuel used") { measurement(trip.litres, unit: "L", digits: 2) }
                metric("Duration") { Text(trip.start, style: .timer) }
                metric("Avg. consumption") { measurement(trip.efficiency, unit: "L/100 km", digits: 1) }
            }
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showingFuelFinder = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "fuelpump.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.fuelInk)
                        .frame(width: 32, height: 32)
                        .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Find fuel station")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                        Text("Nearest stations sorted by Best Value")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("driveFindFuelStation")
            if let adapterState = tracking.dongleStatusLabel {
                Text(adapterState)
                    .font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("driveTrackingStatus")
            }
            if trip.hasGap {
                Text(trip.distanceGap == true
                     ? "Location gap · estimate may cover only part of this drive"
                     : "Measurements contain gaps")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 3)
        .padding(.bottom, 4)
    }

    private func sourceDescription(_ trip: Trip) -> String {
        switch trip.fuelSource {
        case "Vehicle": "Vehicle data · " + trip.fuelMethod
        case "Estimated": (trip.estimatedIdleLitres ?? 0) > 0 ? "Includes estimated idling" : "Estimated from fuel average"
        case "Automatic estimate", "Dynamic estimate": "Estimated from driving pattern"
        case "Towing estimate": "Estimated with trailer weight"
        case "Partly estimated": "Partly estimated"
        case "Manual": "Manual fuel entry"
        case "Incomplete": "Incomplete vehicle data"
        default: "Awaiting measurements"
        }
    }

    private func metric<Value: View>(_ label: String, @ViewBuilder value: () -> Value) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            value().font(.system(.title3, design: .rounded, weight: .semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("driveMetric." + label)
    }

    private func measurement(_ value: Double?, unit: String, digits: Int) -> Text {
        guard let value else { return Text("—") }
        return Text("\(value, format: .number.precision(.fractionLength(digits))) \(Text(unit).font(.subheadline).foregroundStyle(.secondary))")
    }

    private var stopButton: some View {
        Button { runtime.stopFromDrivingMode(driveID) } label: {
            Label("Stop Driving", systemImage: "stop.fill")
                .font(.headline).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 26)
        }
        .buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle)
        .controlSize(.large).tint(.fuelStop).foregroundStyle(.white)
        .frame(maxWidth: 660)
        .padding(.horizontal, 18).padding(.vertical, 10)
        .accessibilityIdentifier("driveStop")
    }
}

/// A read-only view of the values used by the active recording. It updates with
/// GPS fixes and also refreshes the idle estimate while the vehicle is stopped.
private struct DynamicEstimateSheet: View {
    @ObservedObject var tracking: TrackingController
    let driveID: UUID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 2)) { timeline in
                if let drive = tracking.active, drive.id == driveID {
                    let trip = drive.trip(at: timeline.date)
                    let breakdown = drive.dynamicBreakdown
                    Form {
                        Section {
                            LabeledContent("Fuel used", value: litres(trip.litres))
                            LabeledContent("Estimate", value: trip.fuelSource)
                            if let covered = drive.dynamicModelledKM, let distance = trip.km, distance > 0 {
                                LabeledContent("Modelled distance", value: "\(number(covered, 2)) of \(number(distance, 2)) km")
                            }
                        } header: {
                            Text("This drive")
                        } footer: {
                            Text(trip.effectiveVehicleLitres != nil
                                 ? "Vehicle fuel readings take priority over the driving model where available."
                                 : "An estimate from your car's fuel averages and the GPS movement recorded so far.")
                        }

                        if let sample = breakdown?.latest {
                            Section {
                                if drive.isEstimatingIdle(at: timeline.date) {
                                    Label("Stopped · idle fuel is updating", systemImage: "pause.circle")
                                        .foregroundStyle(.secondary)
                                }
                                if timeline.date.timeIntervalSince(sample.timestamp) > 75 {
                                    Label("Waiting for a fresh GPS segment", systemImage: "location.slash")
                                        .foregroundStyle(.secondary)
                                }
                                LabeledContent("Speed", value: "\(number(sample.speedMPS * 3.6, 0)) km/h")
                                LabeledContent("Acceleration", value: "\(number(sample.accelerationMPS2, 2)) m/s²")
                                VStack(alignment: .leading, spacing: 7) {
                                    HStack {
                                        Text("Road blend")
                                        Spacer()
                                        Text("\(Int((sample.highwayShare * 100).rounded()))% freeway")
                                            .foregroundStyle(.secondary)
                                    }
                                    ProgressView(value: sample.highwayShare)
                                        .tint(.fuelYellow)
                                }
                                LabeledContent("Fuel average", value: "\(number(sample.blendedRate, 1)) L/100 km")
                                LabeledContent("City average", value: "\(number(sample.cityRate, 1)) L/100 km")
                                LabeledContent("Freeway average", value: "\(number(sample.highwayRate, 1)) L/100 km")
                                LabeledContent("Acceleration added", value: "+\(number((sample.accelerationFactor - 1) * 100, 0))%")
                                LabeledContent("High-speed load", value: "+\(number((sample.highSpeedFactor - 1) * 100, 0))%")
                                if drive.context?.drivingCondition == .towing {
                                    LabeledContent("Trailer weight", value: "\(number(drive.context?.towWeightKG ?? 0, 0)) kg")
                                }
                            } header: {
                                Text("Latest moving segment")
                            } footer: {
                                if sample.cityRate == sample.highwayRate {
                                    Text("This car has one saved fuel average, so the road blend currently uses the same rate for both road types.")
                                }
                            }
                        } else {
                            Section("Live inputs") {
                                ContentUnavailableView("Waiting for movement", systemImage: "location",
                                                       description: Text("The calculation starts with the first valid moving GPS segment."))
                            }
                        }

                        if let breakdown {
                            Section {
                                LabeledContent("Vehicle baseline", value: litres(breakdown.baselineLitres))
                                LabeledContent("Acceleration", value: "+" + litres(breakdown.accelerationLitres))
                                LabeledContent("High speed", value: "+" + litres(breakdown.highSpeedLitres))
                                if drive.context?.drivingCondition == .towing {
                                    LabeledContent("Trailer load", value: "+" + litres(breakdown.towingLitres))
                                }
                                if let idle = trip.estimatedIdleLitres, idle > 0 {
                                    LabeledContent("Idling", value: "+" + litres(idle))
                                }
                                if let distance = trip.km, let covered = drive.dynamicModelledKM,
                                   distance - covered > 0.001 {
                                    LabeledContent("Average-rate fallback", value: "\(number(distance - covered, 2)) km")
                                }
                            } header: {
                                Text(trip.effectiveVehicleLitres == nil ? "Fuel calculation so far" : "Driving model for reference")
                            } footer: {
                                if trip.effectiveVehicleLitres != nil {
                                    Text("The values above are modelled fuel. Vehicle readings take priority in the displayed total.")
                                }
                            }
                        }
                        if trip.hasGap {
                            Section {
                                Label("GPS or sensor coverage has a gap. The estimate may be less precise.",
                                      systemImage: "exclamationmark.triangle")
                            }
                        }
                    }
                } else {
                    ContentUnavailableView("Drive ended", systemImage: "checkmark.circle")
                }
            }
            .navigationTitle("Live fuel estimate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(.fuelYellow)
        .environment(\.colorScheme, .dark)
    }

    private func number(_ value: Double, _ decimals: Int) -> String {
        value.formatted(.number.precision(.fractionLength(decimals)))
    }

    private func litres(_ value: Double?) -> String {
        value.map { number($0, 3) + " L" } ?? "—"
    }
}

struct MiniJourneyLabel: View {
    let trip: Trip
    let vehicleName: String
    let vehicle: Vehicle?
    let inline: Bool
    var hidesMovingLabels = false

    var body: some View {
        HStack(spacing: 9) {
            Group {
                if trip.drivingCondition == .towing && vehicle?.appearance.supportsTowingPreview == true {
                    TowingConvoyArtwork(vehicle: vehicle, height: inline ? 30 : 40)
                } else {
                    VehicleArtwork(vehicle: vehicle, size: inline ? 30 : 40, style: .thumbnail)
                }
            }
                .journeyField(.mark, expanded: false, hidden: hidesMovingLabels)
            VStack(alignment: .leading, spacing: 1) {
                Text(vehicleName)
                    .font(.subheadline.weight(.semibold)).lineLimit(1)
                    .journeyField(.vehicle, expanded: false, hidden: hidesMovingLabels)
                HStack(spacing: 3) {
                    if let distance = trip.km {
                        Text("\(distance, format: .number.precision(.fractionLength(1))) km")
                    } else {
                        Text("— km")
                    }
                    Text("·")
                    Text(trip.start, style: .timer).fixedSize()
                }
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 2)
            Text(trip.cost.map(FuelFormat.money) ?? "—")
                .font(.system(.headline, design: .rounded, weight: .semibold))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                .journeyField(.cost, expanded: false, hidden: hidesMovingLabels)
            Image(systemName: "chevron.up")
                .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, inline ? 7 : 12)
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }
}

@available(iOS 26.0, *)
private struct ActiveDrivePlacementReader<Content: View>: View {
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    let content: (Bool) -> Content

    var body: some View {
        content(placement == .inline)
    }
}

struct ActiveDriveBanner: View {
    let trip: Trip
    let vehicleName: String
    let vehicle: Vehicle?
    let isLifting: Bool
    let open: () -> Void
    let drag: (CGFloat) -> Void
    let finishDrag: (DragGesture.Value) -> Void
    let measure: (JourneyAnchor) -> Void

    var body: some View {
        if #available(iOS 26.0, *) {
            ActiveDrivePlacementReader { inline in
                bannerBody(inline: inline)
            }
        } else {
            bannerBody(inline: false)
        }
    }

    private func bannerBody(inline: Bool) -> some View {
        let distance = trip.km.map { FuelFormat.number($0, digits: 1) + " km" } ?? "Distance pending"
        let cost = trip.cost.map(FuelFormat.money) ?? "Cost pending"
        return Button(action: open) {
            MiniJourneyLabel(trip: trip, vehicleName: vehicleName, vehicle: vehicle, inline: inline)
                .opacity(isLifting ? 0 : 1)
                .background { JourneyWindowProbe(inline: inline, report: measure) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(vehicleName), active trip")
        .accessibilityValue(Text("\(distance), \(cost), \(trip.start, style: .timer)"))
        .accessibilityHint("Expands the active trip")
        .accessibilityIdentifier("activeDriveBanner")
        .simultaneousGesture(DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { value in
                guard abs(value.translation.height) > abs(value.translation.width) else { return }
                drag(value.translation.height)
            }
            .onEnded(finishDrag))
    }
}

struct DriveAccessory<Banner: View>: ViewModifier {
    let active: Bool
    @ViewBuilder let banner: () -> Banner

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: active, content: banner)
        } else if #available(iOS 26.0, *) {
            if active {
                content.tabViewBottomAccessory(content: banner)
            } else {
                content
            }
        } else {
            content.overlay(alignment: .bottom) {
                if active {
                    banner()
                        .background(.regularMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.14), radius: 10, y: 3)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 58)
                }
            }
        }
    }
}

// MARK: - In-Drive Fuel Station Finder (List sorted by Best Value + Map Toggle)

private struct DriveFuelStationFinderSheet: View {
    @ObservedObject var tracking: TrackingController
    let vehicle: Vehicle?
    @Environment(\.dismiss) private var dismiss

    @State private var stations: [StationPumpPrices.NearbyStation] = []
    @State private var isLoading = true
    @State private var showMap = false
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var directionsStation: StationPumpPrices.NearbyStation?

    private static let melbourneCenter = CLLocationCoordinate2D(latitude: -37.8136, longitude: 144.9631)

    private var preferredGradeID: String {
        guard let fuel = vehicle?.fuelType.lowercased() else { return "U91" }
        if fuel == "diesel" { return StationPumpPrices.allDieselGradeID }
        return StationPumpPrices.preferredGradeID(for: fuel)
    }

    private func driveCostAUD(for station: StationPumpPrices.NearbyStation) -> Double? {
        guard let quote = station.quote(for: preferredGradeID) else { return nil }
        let lPer100 = vehicle?.average ?? 8.5
        let roadKm = (station.distanceMeters / 1_000.0) * 1.25
        return (roadKm / 100.0) * lPer100 * (quote.cents / 100.0)
    }

    private func totalValueScore(for station: StationPumpPrices.NearbyStation) -> Double {
        guard let quote = station.quote(for: preferredGradeID) else { return .greatestFiniteMagnitude }
        let driveCost = driveCostAUD(for: station) ?? 0
        return (50.0 * (quote.cents / 100.0)) + driveCost
    }

    private var sortedByBestValue: [StationPumpPrices.NearbyStation] {
        stations.sorted { lhs, rhs in
            let l = totalValueScore(for: lhs)
            let r = totalValueScore(for: rhs)
            if l != r { return l < r }
            return lhs.distanceMeters < rhs.distanceMeters
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading && stations.isEmpty {
                    VStack(spacing: 12) {
                        ProgressView()
                            .tint(Color.fuelYellow)
                        Text("Finding best value stations nearby…")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if showMap {
                    mapView
                } else {
                    listView
                }
            }
            .navigationTitle("Find Fuel Station")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.snappy(duration: 0.25)) {
                            showMap.toggle()
                        }
                    } label: {
                        Image(systemName: showMap ? "list.bullet" : "map.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.fuelYellow)
                    }
                    .accessibilityLabel(showMap ? "Show station list" : "Show stations on map")
                }
            }
            .task { await loadStations() }
            .confirmationDialog(
                directionsStation.map { "Directions to \($0.name)" } ?? "Directions",
                isPresented: Binding(get: { directionsStation != nil }, set: { if !$0 { directionsStation = nil } }),
                titleVisibility: .visible
            ) {
                if let station = directionsStation {
                    Button("Apple Maps") {
                        directionsStation = nil
                        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: station.latitude, longitude: station.longitude)))
                        item.name = station.name
                        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
                    }
                    Button("Google Maps") {
                        directionsStation = nil
                        if let url = URL(string: "comgooglemaps://?daddr=\(station.latitude),\(station.longitude)&directionsmode=driving"),
                           UIApplication.shared.canOpenURL(url) {
                            UIApplication.shared.open(url)
                        } else if let web = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(station.latitude),\(station.longitude)") {
                            UIApplication.shared.open(web)
                        }
                    }
                    Button("Waze") {
                        directionsStation = nil
                        if let url = URL(string: "waze://?ll=\(station.latitude),\(station.longitude)&navigate=yes"),
                           UIApplication.shared.canOpenURL(url) {
                            UIApplication.shared.open(url)
                        } else if let web = URL(string: "https://waze.com/ul?ll=\(station.latitude),\(station.longitude)&navigate=yes") {
                            UIApplication.shared.open(web)
                        }
                    }
                    Button("Cancel", role: .cancel) { directionsStation = nil }
                }
            }
        }
    }

    private var listView: some View {
        let ranked = sortedByBestValue
        let bestID = ranked.first?.id
        return List {
            Section {
                ForEach(ranked) { station in
                    let isBest = station.id == bestID
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(station.name)
                                    .font(.headline)
                                    .lineLimit(1)
                                if isBest {
                                    Text("Best Value")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.green, in: Capsule())
                                        .foregroundStyle(.white)
                                }
                            }
                            HStack(spacing: 5) {
                                if let brand = station.brand, !brand.isEmpty {
                                    Text(brand)
                                    Text("·")
                                }
                                Text(formatDistance(station.distanceMeters))
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)

                            if let cost = driveCostAUD(for: station) {
                                Text("~\(FuelFormat.money(cost)) to drive there")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundStyle(Color.green)
                            }
                        }
                        Spacer(minLength: 6)
                        if let quote = station.quote(for: preferredGradeID) {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(String(format: "%.1f", quote.cents))
                                    .font(.title3.weight(.bold).monospacedDigit())
                                    .foregroundStyle(isBest ? Color.green : .primary)
                                Text("c/L")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            directionsStation = station
                        } label: {
                            Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.fuelInk)
                                .frame(width: 36, height: 36)
                                .background(Color.fuelYellow, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Sorted by Best Value · \(StationPumpPrices.shortGradeLabel(for: preferredGradeID))")
            }
        }
        .listStyle(.insetGrouped)
    }

    private var mapView: some View {
        let ranked = sortedByBestValue
        let bestID = ranked.first?.id
        return Map(position: $cameraPosition) {
            UserAnnotation()
            ForEach(ranked.prefix(30)) { station in
                let isBest = station.id == bestID
                let priceText = station.quote(for: preferredGradeID).map { String(format: "%.1f", $0.cents) } ?? "—"
                Annotation(
                    station.brand ?? station.name,
                    coordinate: CLLocationCoordinate2D(latitude: station.latitude, longitude: station.longitude)
                ) {
                    Button {
                        directionsStation = station
                    } label: {
                        Text(priceText)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(isBest ? .white : Color.fuelInk)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(isBest ? Color.green : Color.fuelYellow))
                            .overlay(Capsule().strokeBorder(.white, lineWidth: 1.5))
                            .shadow(color: .black.opacity(0.28), radius: 4, y: 1)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private func formatDistance(_ meters: Double) -> String {
        if meters < 1_000 { return "\(Int(meters.rounded())) m" }
        return String(format: "%.1f km", meters / 1_000)
    }

    @MainActor
    private func loadStations() async {
        isLoading = true
        let center = (!tracking.isDemo ? tracking.latestAvailableLocation?.coordinate : nil) ?? Self.melbourneCenter
        cameraPosition = .region(MKCoordinateRegion(center: center, latitudinalMeters: 8_000, longitudinalMeters: 8_000))
        do {
            stations = try await StationPumpPrices.nearbyStations(
                latitude: center.latitude,
                longitude: center.longitude,
                radiusMeters: 10_000,
                maxResults: 50
            )
        } catch {
            stations = []
        }
        isLoading = false
    }
}
