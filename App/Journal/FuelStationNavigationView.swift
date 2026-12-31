import SwiftUI
import MapKit
import CoreLocation
import FuelCore
import FuelIntegrations

@MainActor
private final class StationTurnByTurnEngine: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    let station: StationPumpPrices.NearbyStation
    let destination: CLLocationCoordinate2D

    @Published var route: MKRoute?
    @Published var currentLocation: CLLocation?
    @Published var currentStepIndex: Int = 0
    @Published var distanceToNextTurn: Double = 0
    @Published var remainingDistance: Double = 0
    @Published var remainingTime: TimeInterval = 0
    @Published var arrived = false
    @Published var isCalculatingRoute = true
    @Published var errorMessage: String?

    private let manager = CLLocationManager()
    private var lastRerouteDate: Date = .distantPast
    private var isFetchingDirections = false
    private var lastPublishedPrompt: StationNavigationPrompt?
    private var onPromptChange: ((StationNavigationPrompt?) -> Void)?

    init(station: StationPumpPrices.NearbyStation, initialLocation: CLLocation?) {
        self.station = station
        self.destination = CLLocationCoordinate2D(latitude: station.latitude, longitude: station.longitude)
        self.currentLocation = initialLocation
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = 5
    }

    var actionableSteps: [MKRoute.Step] {
        guard let route else { return [] }
        let nonEmpty = route.steps.filter { !$0.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return nonEmpty.isEmpty ? route.steps : nonEmpty
    }

    var currentStep: MKRoute.Step? {
        let steps = actionableSteps
        guard !steps.isEmpty else { return nil }
        return steps[min(currentStepIndex, steps.count - 1)]
    }

    var currentInstruction: String {
        if arrived { return "Arrived at \(station.name)" }
        return currentStep?.instructions ?? "Head toward \(station.name)"
    }

    var currentManeuverSymbol: String {
        if arrived { return "flag.checkered" }
        return Self.maneuverSymbol(for: currentInstruction)
    }

    func start(onPromptChange: @escaping (StationNavigationPrompt?) -> Void) {
        self.onPromptChange = onPromptChange
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        manager.startUpdatingLocation()
        if let loc = currentLocation ?? manager.location,
           (-90...90).contains(loc.coordinate.latitude),
           (-180...180).contains(loc.coordinate.longitude),
           loc.horizontalAccuracy >= 0 {
            currentLocation = loc
            Task { await calculateRoute(from: loc) }
        }
    }

    func supplyInitialLocationIfNeeded(_ location: CLLocation?) {
        guard let location, route == nil, !isFetchingDirections else { return }
        currentLocation = location
        Task { await calculateRoute(from: location) }
    }

    func stop() {
        manager.stopUpdatingLocation()
        onPromptChange?(nil)
        onPromptChange = nil
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let fix = locations.last,
              fix.horizontalAccuracy >= 0,
              fix.horizontalAccuracy <= (route == nil ? 350 : 120) else { return }
        currentLocation = fix
        if route == nil {
            if !isFetchingDirections {
                Task { await calculateRoute(from: fix) }
            }
        } else {
            updateProgress(with: fix)
        }
    }

    func calculateRoute(from origin: CLLocation, allowRetry: Bool = true) async {
        guard !isFetchingDirections else { return }
        isFetchingDirections = true
        isCalculatingRoute = true
        lastRerouteDate = Date()
        errorMessage = nil
        defer { isFetchingDirections = false }

        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin.coordinate))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination))
        request.transportType = .automobile
        do {
            let response = try await MKDirections(request: request).calculate()
            guard let found = response.routes.first else {
                errorMessage = "Couldn’t calculate a driving route to this station."
                isCalculatingRoute = false
                return
            }
            route = found
            currentStepIndex = 0
            remainingDistance = found.distance
            remainingTime = found.expectedTravelTime
            errorMessage = nil
            isCalculatingRoute = false
            updateProgress(with: origin)
        } catch {
            if allowRetry {
                try? await Task.sleep(for: .milliseconds(1_200))
                isFetchingDirections = false
                let latestOrigin = currentLocation ?? manager.location ?? origin
                await calculateRoute(from: latestOrigin, allowRetry: false)
            } else {
                errorMessage = "Couldn’t calculate route. Tap to retry."
                isCalculatingRoute = false
            }
        }
    }

    private func updateProgress(with fix: CLLocation) {
        let destLoc = CLLocation(latitude: destination.latitude, longitude: destination.longitude)
        let directToDest = fix.distance(from: destLoc)

        if directToDest <= 45 {
            arrived = true
            distanceToNextTurn = 0
            remainingDistance = 0
            remainingTime = 0
            publishPrompt()
            return
        }

        let steps = actionableSteps
        guard let route, !steps.isEmpty else {
            remainingDistance = directToDest
            distanceToNextTurn = directToDest
            remainingTime = (directToDest / 1_000) / 35 * 3_600
            publishPrompt()
            return
        }

        // Advance step index when user reaches within 35 m of the current step's end point
        var idx = min(currentStepIndex, steps.count - 1)
        while idx < steps.count - 1 {
            let stepEnd = Self.endCoordinate(of: steps[idx].polyline)
            let distToEnd = fix.distance(from: CLLocation(latitude: stepEnd.latitude, longitude: stepEnd.longitude))
            if distToEnd <= 35 {
                idx += 1
            } else {
                break
            }
        }
        currentStepIndex = idx

        let activeStep = steps[idx]
        let stepEnd = Self.endCoordinate(of: activeStep.polyline)
        let distToTurn = fix.distance(from: CLLocation(latitude: stepEnd.latitude, longitude: stepEnd.longitude))
        distanceToNextTurn = distToTurn

        let trailingStepsDistance = steps.dropFirst(idx + 1).reduce(0.0) { $0 + $1.distance }
        let totalRemaining = max(directToDest, distToTurn + trailingStepsDistance)
        remainingDistance = totalRemaining

        let speedMps = max(7.5, fix.speed > 2 ? fix.speed : (route.distance / max(30, route.expectedTravelTime)))
        remainingTime = totalRemaining / speedMps

        // Auto-reroute if user strays > 85 m from the route polyline (throttled every 12 s)
        let offRouteDist = Self.distanceFromPolyline(fix.coordinate, polyline: route.polyline)
        if offRouteDist > 85, Date().timeIntervalSince(lastRerouteDate) > 12 {
            Task { await calculateRoute(from: fix) }
        }

        publishPrompt()
    }

    private func publishPrompt() {
        let roundedTurn = max(10, (distanceToNextTurn / 10).rounded() * 10)
        let prompt = StationNavigationPrompt(
            stationName: station.name,
            instruction: currentInstruction,
            maneuverSymbol: currentManeuverSymbol,
            distanceToTurnMeters: arrived ? 0 : roundedTurn,
            remainingMeters: remainingDistance,
            etaSeconds: remainingTime
        )
        if lastPublishedPrompt?.instruction != prompt.instruction
            || abs((lastPublishedPrompt?.distanceToTurnMeters ?? -100) - prompt.distanceToTurnMeters) >= 30
            || arrived {
            lastPublishedPrompt = prompt
            onPromptChange?(prompt)
        }
    }

    private static func endCoordinate(of polyline: MKPolyline) -> CLLocationCoordinate2D {
        let count = polyline.pointCount
        guard count > 0 else { return CLLocationCoordinate2D(latitude: 0, longitude: 0) }
        return polyline.points()[count - 1].coordinate
    }

    private static func distanceFromPolyline(_ coord: CLLocationCoordinate2D, polyline: MKPolyline) -> Double {
        let count = polyline.pointCount
        guard count > 0 else { return 0 }
        let target = MKMapPoint(coord)
        let points = polyline.points()
        var best = Double.greatestFiniteMagnitude
        for i in 0..<count {
            let d = target.distance(to: points[i])
            if d < best { best = d }
        }
        return best
    }

    private static func maneuverSymbol(for instruction: String) -> String {
        let lower = instruction.lowercased()
        if lower.contains("u-turn") { return "arrow.uturn.left" }
        if lower.contains("roundabout") { return "arrow.triangle.2.circlepath" }
        if lower.contains("slight right") || lower.contains("keep right") { return "arrow.up.right" }
        if lower.contains("slight left") || lower.contains("keep left") { return "arrow.up.left" }
        if lower.contains("right") { return "arrow.turn.up.right" }
        if lower.contains("left") { return "arrow.turn.up.left" }
        if lower.contains("merge") { return "arrow.triangle.merge" }
        if lower.contains("arrive") || lower.contains("destination") { return "flag.checkered" }
        return "arrow.up"
    }
}

/// FuelTrax Turn-by-Turn Navigation (for fuel stations < 5 km away):
/// Top 3/4: Apple Maps–style map + turn banner. Bottom 1/4: live fuel usage instrument panel.
struct FuelStationNavigationView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: GarageStore
    @EnvironmentObject private var runtime: FuelRuntime
    @ObservedObject var tracking: TrackingController

    let station: StationPumpPrices.NearbyStation
    let vehicle: Vehicle?
    let selectedGrade: String
    let onLogFillUp: (Double?) -> Void

    @StateObject private var engine: StationTurnByTurnEngine
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var isFollowingCar = true

    init(tracking: TrackingController, station: StationPumpPrices.NearbyStation,
         vehicle: Vehicle?, selectedGrade: String, onLogFillUp: @escaping (Double?) -> Void) {
        self.tracking = tracking
        self.station = station
        self.vehicle = vehicle
        self.selectedGrade = selectedGrade
        self.onLogFillUp = onLogFillUp
        _engine = StateObject(wrappedValue: StationTurnByTurnEngine(
            station: station,
            initialLocation: tracking.latestAvailableLocation
        ))
    }

    private var activeTrip: Trip? { runtime.activeTrip() }
    private var targetQuote: StationPumpPrices.Quote? {
        station.quote(for: selectedGrade) ?? station.quotes.first
    }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                // TOP 3/4: Live Apple Maps–style map + turn banner
                ZStack(alignment: .top) {
                    Map(position: $cameraPosition) {
                        if let route = engine.route {
                            MapPolyline(route.polyline)
                                .stroke(
                                    LinearGradient(
                                        colors: [Color.fuelYellow, Color.blue],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    ),
                                    style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round)
                                )
                        }
                        if let liveLoc = engine.currentLocation ?? tracking.latestAvailableLocation {
                            Annotation("", coordinate: liveLoc.coordinate, anchor: .center) {
                                ImmersiveCarMapMarker(
                                    vehicle: vehicle,
                                    isTowing: runtime.drivingCondition == .towing
                                )
                            }
                            .annotationTitles(.hidden)
                        } else {
                            UserAnnotation()
                        }
                        Annotation(station.name, coordinate: engine.destination, anchor: .bottom) {
                            VStack(spacing: 2) {
                                Image(systemName: "fuelpump.circle.fill")
                                    .font(.title)
                                    .foregroundStyle(Color.fuelYellow, Color.fuelInk)
                                    .shadow(radius: 4)
                            }
                        }
                    }
                    .mapStyle(.standard(elevation: .realistic, emphasis: .muted))
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 12)
                            .onChanged { _ in
                                if isFollowingCar { isFollowingCar = false }
                            }
                    )

                    // Top Apple Maps–style green/charcoal turn banner
                    VStack(spacing: 8) {
                        HStack(spacing: 12) {
                            Image(systemName: engine.currentManeuverSymbol)
                                .font(.system(size: 30, weight: .bold))
                                .foregroundStyle(Color.fuelYellow)
                                .frame(width: 44, height: 44)
                                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                            VStack(alignment: .leading, spacing: 2) {
                                if engine.isCalculatingRoute && engine.route == nil {
                                    Text("Calculating route...")
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                } else {
                                    Text(engine.arrived ? "Arrived" : formatDistance(engine.distanceToNextTurn))
                                        .font(.title2.weight(.bold).monospacedDigit())
                                        .foregroundStyle(.white)
                                    Text(engine.currentInstruction)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white.opacity(0.92))
                                        .lineLimit(2)
                                }
                            }
                            Spacer(minLength: 4)
                            Button {
                                endNavigationAndTrip()
                                dismiss()
                            } label: {
                                Text("End")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(Color.red, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                        .background(Color.fuelInk.opacity(0.96), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .shadow(color: .black.opacity(0.28), radius: 10, y: 4)

                        if let err = engine.errorMessage {
                            Button {
                                if let loc = engine.currentLocation ?? tracking.latestAvailableLocation {
                                    Task { await engine.calculateRoute(from: loc, allowRetry: true) }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.clockwise")
                                    Text(err)
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.red.opacity(0.9), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 10)

                    // Recenter follow-heading button (bottom-right of map area)
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                isFollowingCar = true
                                focusDrivingCamera(animated: true)
                            } label: {
                                Image(systemName: "location.north.line.fill")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(isFollowingCar ? Color.accentColor : Color.fuelInk)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        isFollowingCar ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(Color.fuelYellow),
                                        in: Circle()
                                    )
                                    .shadow(color: .black.opacity(0.22), radius: 6, y: 2)
                            }
                            .buttonStyle(.plain)
                            .padding(.trailing, 14)
                            .padding(.bottom, 14)
                        }
                    }
                }
                .frame(height: geo.size.height * 0.75)

                // BOTTOM 1/4: Live fuel usage panel
                fuelUsageFooter
                    .frame(height: geo.size.height * 0.25)
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .onAppear {
            // Immediately start the FuelTrax trip when Turn-by-Turn starts (without covering nav with DrivingMode).
            if tracking.active == nil {
                let targetVehicleID = vehicle?.id ?? runtime.todaySelectedVehicleID
                if let targetVehicleID {
                    runtime.selectTodayVehicle(targetVehicleID)
                }
                tracking.useNext(vehicleID: targetVehicleID)
                runtime.startDriving(fromToday: true)
            }
            engine.start { prompt in
                runtime.updateStationNavigation(prompt)
            }
            focusDrivingCamera(animated: false)
            Task {
                if engine.route == nil {
                    let fix = await tracking.requestImmediateLocationIfMissing(timeout: 3.0)
                    engine.supplyInitialLocationIfNeeded(fix ?? tracking.latestAvailableLocation)
                    if isFollowingCar { focusDrivingCamera(animated: true) }
                }
            }
        }
        .onChange(of: engine.currentLocation?.timestamp) { _, _ in
            if isFollowingCar {
                focusDrivingCamera(animated: true)
            }
        }
        .onChange(of: engine.route != nil) { _, hasRoute in
            if hasRoute && isFollowingCar {
                focusDrivingCamera(animated: true)
            }
        }
        .onDisappear {
            engine.stop()
        }
    }

    private func focusDrivingCamera(animated: Bool) {
        guard let loc = engine.currentLocation ?? tracking.latestAvailableLocation else { return }
        let heading: Double = {
            if loc.course >= 0 { return loc.course }
            // Point camera along the start of the route if stationary
            if let poly = engine.route?.polyline, poly.pointCount >= 2 {
                let pts = poly.points()
                let a = pts[0].coordinate
                let b = pts[min(2, poly.pointCount - 1)].coordinate
                return Self.bearing(from: a, to: b)
            }
            return Self.bearing(from: loc.coordinate, to: engine.destination)
        }()
        let target = MapCameraPosition.camera(
            MapCamera(
                centerCoordinate: loc.coordinate,
                distance: 320,
                heading: heading,
                pitch: 58
            )
        )
        if animated {
            withAnimation(.easeInOut(duration: 0.45)) {
                cameraPosition = target
            }
        } else {
            cameraPosition = target
        }
    }

    private static func bearing(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> Double {
        let lat1 = from.latitude * .pi / 180
        let lon1 = from.longitude * .pi / 180
        let lat2 = to.latitude * .pi / 180
        let lon2 = to.longitude * .pi / 180
        let dLon = lon2 - lon1
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let deg = atan2(y, x) * 180 / .pi
        return (deg + 360).truncatingRemainder(dividingBy: 360)
    }

    private func endNavigationAndTrip() {
        engine.stop()
        if tracking.active != nil {
            tracking.end()
            Task { await runtime.publish() }
        }
    }

    private var fuelUsageFooter: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                VehicleArtwork(vehicle: vehicle, size: 34, style: .thumbnail)
                    .frame(width: 48, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(station.name)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("\(formatDistance(engine.remainingDistance)) · \(max(1, Int((engine.remainingTime / 60).rounded()))) min remaining")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                }
                Spacer()
                if let quote = targetQuote {
                    Text(String(format: "%.1f c/L", quote.cents))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color.fuelInk)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.fuelYellow, in: Capsule())
                }
            }

            Divider().overlay(.white.opacity(0.15))

            if engine.arrived {
                Button {
                    let cents = targetQuote?.cents
                    endNavigationAndTrip()
                    dismiss()
                    onLogFillUp(cents)
                } label: {
                    Label("Arrived — Log Fill-Up", systemImage: "fuelpump.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.fuelApproveGreen)
                .foregroundStyle(.white)
            } else if let trip = activeTrip {
                HStack(spacing: 16) {
                    fuelStat(label: "Trip cost", value: trip.cost.map(FuelFormat.money) ?? "—", accent: Color.fuelYellow)
                    fuelStat(label: "Fuel used", value: trip.litres.map { String(format: "%.2f L", $0) } ?? "—", accent: .white)
                    fuelStat(label: "Distance", value: trip.km.map { String(format: "%.1f km", $0) } ?? "—", accent: .white)
                    Spacer(minLength: 0)
                }
            } else {
                let estLitres = (engine.remainingDistance / 1_000) * (vehicle?.average ?? 8.5) / 100
                let estCost = targetQuote.map { estLitres * ($0.cents / 100) }
                HStack(spacing: 12) {
                    fuelStat(label: "Est. to servo", value: estCost.map(FuelFormat.money) ?? String(format: "%.2f L", estLitres), accent: Color.fuelYellow)
                    fuelStat(label: "Est. fuel", value: String(format: "%.2f L", estLitres), accent: .white)
                    Spacer()
                    Button {
                        runtime.startFromToday()
                    } label: {
                        Label("Start Trip", systemImage: "play.fill")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.fuelYellow, in: Capsule())
                            .foregroundStyle(Color.fuelInk)
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.fuelInk)
    }

    private func fuelStat(label: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.65))
            Text(value)
                .font(.headline.weight(.bold).monospacedDigit())
                .foregroundStyle(accent)
        }
    }

    private func formatDistance(_ meters: Double) -> String {
        if meters < 1_000 {
            let rounded = max(10, Int((meters / 10).rounded()) * 10)
            return "\(rounded) m"
        }
        return String(format: "%.1f km", meters / 1_000)
    }
}

/// Immersive 3D car marker rendered on the live Turn-by-Turn map in place of the default blue dot.
private struct ImmersiveCarMapMarker: View {
    let vehicle: Vehicle?
    let isTowing: Bool
    @State private var pulse = false

    var body: some View {
        ZStack {
            // Forward-pointing navigation headlight cone
            NavigationBeamCone()
                .fill(
                    LinearGradient(
                        colors: [Color.fuelYellow.opacity(0.42), Color.fuelYellow.opacity(0.0)],
                        startPoint: .bottom,
                        endPoint: .top
                    )
                )
                .frame(width: 58, height: 48)
                .offset(y: -30)

            // Pulsing live GPS halo
            Circle()
                .fill(Color.fuelYellow.opacity(pulse ? 0.05 : 0.24))
                .frame(width: pulse ? 76 : 52, height: pulse ? 76 : 52)
                .animation(.easeOut(duration: 1.6).repeatForever(autoreverses: false), value: pulse)

            // Grounded cockpit puck
            Circle()
                .fill(Color.fuelInk.opacity(0.92))
                .frame(width: 54, height: 54)
                .overlay(
                    Circle()
                        .strokeBorder(Color.fuelYellow, lineWidth: 2.5)
                )
                .shadow(color: .black.opacity(0.42), radius: 8, y: 4)

            // Real vehicle studio artwork
            Group {
                if isTowing, vehicle?.appearance.isPrado == true {
                    TowingConvoyArtwork(vehicle: vehicle, height: 34)
                } else {
                    VehicleArtwork(vehicle: vehicle, size: 40, style: .hero)
                        .frame(width: 46, height: 32)
                }
            }
            .shadow(color: .black.opacity(0.55), radius: 3, y: 2)
        }
        .onAppear { pulse = true }
        .accessibilityLabel("Your vehicle")
    }
}

private struct NavigationBeamCone: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
