import Foundation
import FuelCore

/// Runs of time in timestamp order. A continuous hour of samples occupies one interval.
struct TimeCoverage: Codable {
    private(set) var intervals: [DateInterval] = []

    var seconds: TimeInterval { intervals.reduce(0) { $0 + $1.duration } }

    mutating func append(from start: Date, to end: Date) {
        guard start < end else { return }
        if let last = intervals.last, start <= last.end {
            intervals[intervals.count - 1].end = max(last.end, end)
        } else {
            intervals.append(DateInterval(start: start, end: end))
        }
    }

    /// Linear in the number of stops and sensor reconnections, independent of polling frequency.
    func subtracting(_ other: Self) -> Self {
        var remaining = Self()
        var i = 0
        for interval in intervals {
            var cursor = interval.start
            while i < other.intervals.count {
                let covered = other.intervals[i]
                if covered.start >= interval.end { break }
                if covered.end > cursor {
                    remaining.append(from: cursor, to: covered.start)
                    cursor = max(cursor, covered.end)
                }
                if covered.end >= interval.end { break }
                i += 1
            }
            remaining.append(from: cursor, to: interval.end)
        }
        return remaining
    }
}

struct IdleTracking: Codable {
    // Keep the last observed state until the next fix or GPS freshness boundary.
    static let locationFreshness: TimeInterval = 75
    private var stops = TimeCoverage()
    var lastStoppedFix: Date?
    private var lastRPMDate: Date?
    private var lastEngineRunning: Bool?
    private var running = TimeCoverage()
    private var stoppedEngine = TimeCoverage()

    mutating func observeFix(at date: Date, stopped: Bool, stationarySince previous: Date?) {
        if let previous, lastStoppedFix == nil { stops.append(from: previous, to: date) }
        closeStop(at: date)
        lastStoppedFix = stopped ? date : nil
    }

    mutating func closeStop(at date: Date?) {
        if let date, let lastStoppedFix {
            stops.append(from: lastStoppedFix, to: min(date, lastStoppedFix.addingTimeInterval(Self.locationFreshness)))
        }
        lastStoppedFix = nil
    }

    mutating func observeRPM(_ rpm: Double, at date: Date) -> Bool {
        guard rpm.isFinite, (0...16383.75).contains(rpm), lastRPMDate.map({ date > $0 }) ?? true else { return false }
        settleEngine(through: date)
        lastRPMDate = date
        lastEngineRunning = rpm > 0
        return true
    }

    mutating func disconnect(at date: Date) {
        guard let lastRPMDate, date >= lastRPMDate else { return }
        settleEngine(through: date)
        self.lastRPMDate = date
        lastEngineRunning = nil
    }

    private mutating func settleEngine(through date: Date) {
        guard let lastRPMDate, let lastEngineRunning else { return }
        let end = min(date, lastRPMDate.addingTimeInterval(FuelMeasurements.maximumInterval))
        if lastEngineRunning { running.append(from: lastRPMDate, to: end) }
        else { stoppedEngine.append(from: lastRPMDate, to: end) }
    }

    var nextEngineChange: Date? {
        guard lastEngineRunning != nil else { return nil }
        return lastRPMDate?.addingTimeInterval(FuelMeasurements.maximumInterval + 0.1)
    }

    func isEstimating(at date: Date, context: RecordingContext?) -> Bool {
        guard let lastStoppedFix, (0..<Self.locationFreshness).contains(date.timeIntervalSince(lastStoppedFix)),
              TripIdleFuel.rate(for: context?.fuelType) != nil else { return false }
        if let lastRPMDate, let lastEngineRunning,
           (0..<FuelMeasurements.maximumInterval).contains(date.timeIntervalSince(lastRPMDate)) { return lastEngineRunning }
        return context?.requiresRunningEngine != true
    }

    func snapshot(at date: Date, fuel: FuelEstimate, context: RecordingContext?) -> TripIdleFuel? {
        var stationary = stops
        if let lastStoppedFix {
            let end = min(date, lastStoppedFix.addingTimeInterval(Self.locationFreshness))
            stationary.append(from: lastStoppedFix, to: end)
        }
        guard !stationary.intervals.isEmpty else { return nil }
        var engine = self
        engine.settleEngine(through: date)
        let uncovered = fuel.complete ? TimeCoverage() : stationary.subtracting(fuel.coverage)
        let possible = uncovered.subtracting(engine.stoppedEngine)
        let possibleSeconds = possible.seconds
        let runningSeconds = engine.running.intervals.isEmpty ? 0 : max(0, possibleSeconds - possible.subtracting(engine.running).seconds)
        return TripIdleFuel(stationarySeconds: stationary.seconds, possibleEngineSeconds: possibleSeconds,
                            confirmedEngineSeconds: runningSeconds, fuelType: context?.fuelType, isHybrid: context?.requiresRunningEngine == true)
    }
}
