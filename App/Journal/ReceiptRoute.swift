import SwiftUI
import MapKit
import FuelCore

struct ReceiptRoute {
    let segments: [[CLLocationCoordinate2D]]
    var count: Int { segments.reduce(0) { $0 + $1.count } }

    init(_ points: [RoutePoint]) {
        var result: [[CLLocationCoordinate2D]] = []
        var previous: Date?
        for point in points {
            let location = CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
            guard CLLocationCoordinate2DIsValid(location) else {
                previous = nil
                continue
            }
            let continuous = previous.map { (0...75).contains(point.date.timeIntervalSince($0)) } ?? false
            if !continuous || point.beginsSegment == true {
                result.append([])
            }
            result[result.count - 1].append(location)
            previous = point.date
        }
        segments = result
    }
}

struct ReceiptRouteMap: View {
    let route: ReceiptRoute
    let expanded: Bool

    var body: some View {
        Map(interactionModes: expanded ? .all : []) {
            ForEach(Array(route.segments.enumerated()), id: \.offset) { _, points in
                if points.count > 1 { MapPolyline(coordinates: points).stroke(.orange, lineWidth: 4) }
                else if let point = points.first { Marker("GPS fix", coordinate: point).tint(.orange) }
            }
        }
        .mapStyle(.standard(elevation: .flat))
        .accessibilityLabel("Saved route with \(route.count) location fixes")
    }
}
