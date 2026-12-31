import Foundation

/// A station lookup is warranted once per sustained stop. The caller supplies
/// accepted recorder fixes; no route coordinates are persisted by this detector.
public struct FuelStopDetector {
    public private(set) var visit: UUID?
    private var anchor: TrackPoint?
    private var latest: Date?
    private var checked = false
    private var nextRetry: Date?

    public init() {}

    /// A transient map failure may retry on a fresh fix while still at the same stop.
    public mutating func lookupFailed(for id: UUID, at date: Date) {
        guard visit == id else { return }
        checked = false
        nextRetry = date.addingTimeInterval(90)
    }

    public mutating func ingest(_ point: TrackPoint, accuracy: Double, speed: Double) -> UUID? {
        guard latest.map({ point.timestamp > $0 }) ?? true else { return nil }
        let gap = latest.map { point.timestamp.timeIntervalSince($0) } ?? 0
        latest = point.timestamp
        if !(0...25).contains(accuracy) || speed > 1 || gap > 65 ||
            anchor.map({ $0.metres(to: point) > 22 }) == true {
            anchor = nil
            visit = nil
            checked = false
            nextRetry = nil
        }
        guard (0...25).contains(accuracy), speed <= 1 else { return nil }
        guard let anchor else {
            self.anchor = point
            visit = UUID()
            return nil
        }
        guard !checked, point.timestamp >= (nextRetry ?? .distantPast), point.timestamp.timeIntervalSince(anchor.timestamp) >= 90 else { return nil }
        checked = true
        return visit
    }
}
