import FuelCore
import FuelIntegrations
import FuelTracking
import MapKit
import SwiftUI

/// Uses the recorder's accepted fixes, including simulated fixes in the demo garage.
struct JourneyMap: View {
    @ObservedObject var tracking: TrackingController
    let vehicle: Vehicle?
    let gestureRegion: JourneyMapGestureRegion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let trace = tracking.liveJourney
        let isCurrent = tracking.distanceEnabled
            && (tracking.isDemo || (tracking.locationMessage == nil &&
                (tracking.locationStatus == .authorizedWhenInUse || tracking.locationStatus == .authorizedAlways)))
            && tracking.active?.locationIsStale(at: .now) == false
        VStack(alignment: .leading, spacing: 0) {
            if let fix = trace.latestFix {
                JourneyMapCanvas(trace: trace, fix: fix, isCurrent: isCurrent, vehicle: vehicle)
                    .id(tracking.active?.id)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { gestureRegion.frame = $0 }
                    .onDisappear { gestureRegion.frame = .null }
                if !isCurrent {
                    Text(tracking.gpsStatusLabel)
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 12).padding(.top, 5)
                }
            } else {
                VStack(spacing: 6) {
                    if !typeSize.isAccessibilitySize {
                        Image(systemName: "location.slash")
                            .font(.title2).foregroundStyle(Color(uiColor: .secondaryLabel))
                            .accessibilityHidden(true)
                    }
                    Text(tracking.gpsStatusLabel)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                }
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Text(tracking.saveRoute ? "Saving route with this trip" : "Live route clears when you stop")
                .font(.caption)
                .foregroundStyle(Color(uiColor: .label))
                .padding(.horizontal, 12).padding(.vertical, 5)
                .accessibilityIdentifier("journeyRoutePrivacy")
        }
        .foregroundStyle(Color(uiColor: .label))
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("journeyMap")
    }
}

private extension TrackPoint {
    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
}

private struct JourneyMapCanvas: View {
    let trace: LiveJourney
    let fix: TrackPoint
    let vehicle: Vehicle?
    let isCurrent: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var camera: MapCameraPosition
    @State private var overlays: [JourneyOverlay] = []
    @State private var lastCentered: TrackPoint

    init(trace: LiveJourney, fix: TrackPoint, isCurrent: Bool, vehicle: Vehicle?) {
        self.vehicle = vehicle
        self.trace = trace
        self.fix = fix
        self.isCurrent = isCurrent
        _camera = State(initialValue: Self.followPosition(fix, start: trace.firstFix))
        _lastCentered = State(initialValue: fix)
    }

    private static func followPosition(_ fix: TrackPoint, start: TrackPoint?) -> MapCameraPosition {
        let vehicle = MKMapPoint(fix.coordinate)
        var center = vehicle
        if let start {
            let origin = MKMapPoint(start.coordinate)
            let distance = origin.distance(to: vehicle)
            // Frame the start and car together early on. The camera gradually
            // settles over the car as it leaves the initial neighbourhood.
            let weight = 0.4 * min(1, max(0, (700 - distance) / 300))
            if abs(origin.x - vehicle.x) < MKMapSize.world.width / 2 {
                center = MKMapPoint(x: vehicle.x + (origin.x - vehicle.x) * weight,
                                    y: vehicle.y + (origin.y - vehicle.y) * weight)
            }
        }
        return .region(MKCoordinateRegion(center: center.coordinate, latitudinalMeters: 490, longitudinalMeters: 580))
    }

    var body: some View {
        Map(position: $camera, interactionModes: [.pan, .zoom]) {
            ForEach(overlays) { overlay in
                if let polyline = overlay.polyline {
                    MapPolyline(polyline)
                        .stroke(scheme == .dark ? Color.fuelYellow : Color.fuelAction,
                                style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                }
            }
            if let first = trace.firstFix, first.timestamp != fix.timestamp {
                Annotation("First GPS fix", coordinate: first.coordinate) {
                    Image(systemName: "flag.fill")
                        .font(.caption2.bold()).padding(5)
                        .foregroundStyle(Color.fuelInk)
                        .background(.white, in: Circle())
                        .overlay { Circle().strokeBorder(Color.fuelInk, lineWidth: 1.5) }
                }
                .annotationTitles(.hidden)
            }
            Annotation(isCurrent ? "Current vehicle position" : "Last GPS fix", coordinate: fix.coordinate, anchor: .bottom) {
                VStack(spacing: 0) {
                    Group {
                        if let vehicle, let image = SavedVehicleArtwork.thumbnail(for: vehicle.appearance) {
                            Image(uiImage: image).resizable().scaledToFit()
                                .frame(width: 56, height: 29)
                        } else {
                            Image(systemName: "car.fill").font(.headline)
                        }
                    }
                    .padding(.horizontal, 4).padding(.vertical, 3)
                    .foregroundStyle(Color.fuelInk)
                    .background(.regularMaterial, in: Capsule())
                    Circle().fill(isCurrent ? Color.fuelYellow : Color(.lightGray))
                        .frame(width: 9, height: 9)
                        .overlay { Circle().stroke(Color.fuelInk, lineWidth: 1.5) }
                }
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .accessibilityLabel((vehicle?.name ?? "Vehicle") + (isCurrent ? ", current position" : ", last GPS fix"))
                .accessibilityIdentifier("journeyVehicleMarker")
            }
            .annotationTitles(.hidden)
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .overlay(alignment: .topTrailing) {
            if camera.positionedByUser {
                Button {
                    lastCentered = fix
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
                        camera = Self.followPosition(fix, start: trace.firstFix)
                    }
                } label: {
                    Image(systemName: "location.fill").frame(width: 44, height: 44)
                }
                .modifier(MapGlassCircleButtonModifier())
                .accessibilityLabel("Recenter on vehicle")
                .accessibilityIdentifier("journeyRecenter")
                .padding(8)
            }
        }
        .accessibilityLabel("Journey map")
        .onChange(of: fix.timestamp, initial: true) {
            // Only new or growing chunks need a new native polyline. Fuel-only
            // updates, timers and map panning reuse the existing geometry.
            for line in trace.lines.dropFirst(max(0, overlays.count - 1)) {
                if overlays.indices.contains(line.id) {
                    if overlays[line.id].count != line.points.count {
                        overlays[line.id] = JourneyOverlay(line)
                    }
                } else {
                    overlays.append(JourneyOverlay(line))
                }
            }
            if !camera.positionedByUser {
                let offset = MKMapPoint(fix.coordinate).distance(to: MKMapPoint(lastCentered.coordinate))
                if offset >= 12 {
                    lastCentered = fix
                    withAnimation(reduceMotion || offset > 440 ? nil : .easeOut(duration: 0.25)) {
                        camera = Self.followPosition(fix, start: trace.firstFix)
                    }
                }
            }
        }
    }
}

private struct JourneyOverlay: Identifiable {
    let id: Int
    let count: Int
    let polyline: MKPolyline?

    init(_ line: LiveJourney.Line) {
        id = line.id
        count = line.points.count
        let coordinates = line.points.map(\.coordinate)
        polyline = count > 1 ? MKPolyline(coordinates: coordinates, count: count) : nil
    }
}

private struct MapGlassCircleButtonModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glass).buttonBorderShape(.circle)
        } else {
            content
                .buttonStyle(.plain)
                .foregroundStyle(.primary)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.primary.opacity(0.12), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.14), radius: 6, y: 2)
        }
    }
}
