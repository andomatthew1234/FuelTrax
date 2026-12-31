import Foundation

/// Virtual GPS and OBD samples for an explicitly started demo drive. Every sample
/// passes through the same filters and integrator as a physical sensor reading.
public enum DemoDrive {
    /// Brief app suspensions have an exactly reproducible input trace. Larger gaps
    /// follow the normal recorder rules without replaying hours of points at launch.
    public static func advance(into recorder: inout TripRecorder, through date: Date, locationEnabled: Bool = true) {
        guard let previous = recorder.active?.lastEvent, date > previous else { return }
        let elapsed = date.timeIntervalSince(previous)
        if elapsed <= 300, locationEnabled || recorder.active?.context?.usesDongle == true || recorder.active?.vehicleID == nil {
            var next = previous.addingTimeInterval(2)
            while next < date {
                sample(into: &recorder, at: next, locationEnabled: locationEnabled)
                next = next.addingTimeInterval(2)
            }
        }
        sample(into: &recorder, at: date, locationEnabled: locationEnabled)
    }

    public static func recover(_ recorder: inout TripRecorder, at date: Date, locationEnabled: Bool) {
        guard let active = recorder.active else { return }
        recorder.restoreJourneyIfNeeded()
        if active.context != nil {
            if locationEnabled, let lastFix = active.lastLocationAt, lastFix == active.lastEvent {
                recorder.restoreDemoAnchor(point(start: active.startedAt, at: lastFix))
            }
            advance(into: &recorder, through: date, locationEnabled: locationEnabled)
        } else {
            // The older demo recorder didn't generate a continuous virtual drive.
            recorder.recover()
        }
    }

    public static func sample(into recorder: inout TripRecorder, at date: Date, locationEnabled: Bool = true) {
        guard let start = recorder.active?.startedAt, date >= start else { return }
        if locationEnabled {
            recorder.ingest(point(start: start, at: date), accuracy: 2, speed: speed, received: date)
        }
        // Unassigned demos can demonstrate measured fuel without inventing a price or car average.
        if recorder.active?.context?.usesDongle == true || recorder.active?.vehicleID == nil {
            let angle = date.timeIntervalSince(start) * speed / radius
            recorder.fuelRate(6.48 + 0.8 * sin(angle), at: date)
        }
    }

    private static let radius = 1_500.0
    private static let speed = 20.0
    private static func point(start: Date, at date: Date) -> TrackPoint {
        let angle = date.timeIntervalSince(start) * speed / radius
        let latitude = -37.82
        let metresPerDegree = 6_371_000.0 * Double.pi / 180
        return TrackPoint(latitude: latitude + radius * sin(angle) / metresPerDegree,
                          longitude: 144.96 + radius * (1 - cos(angle)) / (metresPerDegree * cos(latitude * .pi / 180)),
                          timestamp: date)
    }
}
