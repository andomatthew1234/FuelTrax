import Foundation

/// A session is continuous only while consecutive measurements are fresh.
struct FuelSample: Codable {
    var date: Date
    var value: Double
    var km: Double
}

public struct FuelEstimate {
    public let litres: Double?
    public let coveredKm: Double
    public let complete: Bool
    public let method: String
    var coverage = TimeCoverage()
}

struct FuelMeasurements: Codable {
    static let maximumInterval: TimeInterval = 12
    static let boundaryTolerance: TimeInterval = 5
    var firstRate: FuelSample?
    var previousRate: FuelSample?
    var lastRateDate: Date?
    var rateLitres = 0.0
    var rateKm = 0.0
    var rateIntervals = 0
    var rateBroken = false
    var rateCoverage: TimeCoverage?
    var awaitingRateAfterDisconnect: Bool?

    var initialCounter: FuelSample?
    var lastCounter: FuelSample?
    var counterBroken = false
    var counterCoverage: TimeCoverage?
    var awaitingCounterAfterDisconnect: Bool?
    var counterResolution = 0.0
    var measuredCounterDelta: Double?
    var measuredCounterKm: Double?
    var counterSegments: Int?

    mutating func disconnect() {
        // A disconnect at the final sample is a valid end boundary. Only a resumed
        // stream has an interior hole; the boundary checks handle a missing tail.
        if firstRate != nil { awaitingRateAfterDisconnect = true }
        previousRate = nil
        if initialCounter != nil { awaitingCounterAfterDisconnect = true }
    }

    mutating func rate(_ value: Double, at date: Date, km: Double) -> Bool {
        guard value.isFinite, (0...300).contains(value), lastRateDate.map({date > $0}) ?? true else { return false }
        let sample = FuelSample(date: date, value: value, km: km)
        if awaitingRateAfterDisconnect == true {
            rateBroken = true
            awaitingRateAfterDisconnect = nil
        }
        if let previousRate {
            let seconds = date.timeIntervalSince(previousRate.date)
            if seconds <= Self.maximumInterval {
                rateLitres += (value + previousRate.value) * 0.5 * seconds / 3600
                rateKm += max(0, km - previousRate.km)
                rateIntervals += 1
                if rateCoverage == nil { rateCoverage = TimeCoverage() }
                rateCoverage?.append(from: previousRate.date, to: date)
            } else { rateBroken = true }
        }
        if firstRate == nil { firstRate = sample }
        previousRate = sample
        lastRateDate = date
        return true
    }

    mutating func counter(_ value: Double, resolution: Double, at date: Date, km: Double) -> Bool {
        guard value.isFinite, value >= 0, resolution.isFinite, resolution > 0 else { return false }
        let sample = FuelSample(date: date, value: value, km: km)
        if let previous = lastCounter {
            let seconds = date.timeIntervalSince(previous.date)
            guard seconds > 0 else { return false }
            let change = value - previous.value
            let previousDelta = measuredCounterDelta ?? (counterBroken ? 0 : previous.value - (initialCounter?.value ?? previous.value))
            let previousKm = measuredCounterKm ?? (counterBroken ? 0 : previous.km - (initialCounter?.km ?? previous.km))
            let breakInStream = awaitingCounterAfterDisconnect == true || change < 0 || seconds > Self.maximumInterval
                || change > (300 * seconds / 3600 + resolution)
            if breakInStream {
                counterBroken = true
                counterSegments = (counterSegments ?? 1) + 1
                measuredCounterDelta = previousDelta
                measuredCounterKm = previousKm
            } else {
                if counterCoverage == nil { counterCoverage = TimeCoverage() }
                counterCoverage?.append(from: previous.date, to: date)
                measuredCounterDelta = previousDelta + change
                measuredCounterKm = previousKm + max(0, km - previous.km)
            }
            awaitingCounterAfterDisconnect = nil
        } else { initialCounter = sample }
        counterResolution = max(counterResolution, resolution)
        lastCounter = sample
        return true
    }

    func estimate(start: Date, end: Date) -> FuelEstimate {
        // Sensor requests run serially: allow a single poll cycle at either boundary.
        let boundary = Self.boundaryTolerance
        var counter: FuelEstimate?
        if let first = initialCounter, let last = lastCounter {
            let delta = measuredCounterDelta ?? (counterBroken ? 0 : last.value - first.value)
            if delta >= counterResolution * 10 * Double(counterSegments ?? 1) {
                let complete = !counterBroken && first.date.timeIntervalSince(start) <= boundary && end.timeIntervalSince(last.date) <= boundary
                let sample = FuelEstimate(litres: delta, coveredKm: measuredCounterKm ?? (last.km - first.km),
                                          complete: complete, method: "Vehicle fuel counter", coverage: counterCoverage ?? TimeCoverage())
                if complete { return sample }
                counter = sample
            }
        }
        guard rateIntervals > 0, let first = firstRate, let last = lastRateDate else {
            return counter ?? FuelEstimate(litres: nil, coveredKm: 0, complete: false, method: "Saved fuel average")
        }
        let complete = !rateBroken && first.date.timeIntervalSince(start) <= boundary && end.timeIntervalSince(last) <= boundary
        if !complete, let counter {
            let moreCoverage = counter.coveredKm > rateKm || (counter.coveredKm == rateKm
                && counter.coverage.seconds > (rateCoverage?.seconds ?? 0))
            if moreCoverage { return counter }
        }
        return FuelEstimate(litres: rateLitres, coveredKm: rateKm, complete: complete, method: "Engine fuel rate", coverage: rateCoverage ?? TimeCoverage())
    }
}
