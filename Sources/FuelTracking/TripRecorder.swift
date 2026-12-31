import Foundation
import FuelCore

public struct TrackPoint: Codable, Equatable, Sendable {
    public let latitude: Double
    public let longitude: Double
    public let timestamp: Date
    public internal(set) var beginsSegment: Bool?

    public init(latitude: Double, longitude: Double, timestamp: Date) {
        self.latitude = latitude
        self.longitude = longitude
        self.timestamp = timestamp
    }

    func metres(to other: Self) -> Double {
        let rad = Double.pi / 180
        let a = pow(sin((other.latitude - latitude) * rad / 2), 2)
              + cos(latitude * rad) * cos(other.latitude * rad) * pow(sin((other.longitude - longitude) * rad / 2), 2)
        return 12_742_000 * asin(sqrt(min(1, max(0, a))))
    }
}

/// The actual contributions accepted by the Dynamic and Towing estimator.
/// Keeping this alongside the recording lets the live explanation survive a relaunch.
public struct DynamicEstimateBreakdown: Codable {
    public private(set) var baselineLitres = 0.0
    public private(set) var accelerationLitres = 0.0
    public private(set) var highSpeedLitres = 0.0
    public private(set) var towingLitres = 0.0
    public private(set) var latest: DynamicEstimateSample?

    mutating func append(_ sample: DynamicEstimateSample, baseline: Double,
                         acceleration: Double, highSpeed: Double, towing: Double) {
        baselineLitres += baseline
        accelerationLitres += acceleration
        highSpeedLitres += highSpeed
        towingLitres += towing
        latest = sample
    }
}

public struct DynamicEstimateSample: Codable {
    public let timestamp: Date
    public let speedMPS: Double
    public let accelerationMPS2: Double
    public let cityRate: Double
    public let highwayRate: Double
    public let highwayShare: Double
    public let blendedRate: Double
    public let accelerationFactor: Double
    public let highSpeedFactor: Double
    public let segmentKM: Double
}

public struct ActiveRecording: Codable, Identifiable {
    public let id: UUID
    public internal(set) var vehicleID: UUID?
    public let startedAt: Date
    public internal(set) var context: RecordingContext?
    public internal(set) var kilometres = 0.0
    public internal(set) var route = [TrackPoint]()
    public internal(set) var hasGap = false
    public internal(set) var needsReview = false
    public var fuelEstimate: FuelEstimate { fuel.estimate(start: startedAt, end: lastEvent) }
    public var vehicleLitres: Double? { fuelEstimate.litres }
    public var measuredKM: Double? { hasGPS ? kilometres : nil }
    public var dynamicModelledKM: Double? { dynamicCoveredKM }
    public var distanceIncomplete: Bool { distanceGap }
    public var statusLabel: String {
        if adapterDisconnected == true { return "Recording · adapter disconnected" }
        if hasGap { return "Recording with a gap" }
        return "Recording"
    }
    public internal(set) var lastEvent: Date
    var hasGPS = false
    var fuel = FuelMeasurements()
    var idle: IdleTracking?
    var adapterDisconnected: Bool?
    var distanceGap = false
    var lastLocationAt: Date?
    var dynamicMovingLitres: Double?
    var dynamicCoveredKM: Double?
    var lastDynamicSpeed: Double?
    public internal(set) var dynamicBreakdown: DynamicEstimateBreakdown?
}

public struct RecordingResult: Codable, Identifiable {
    public let id: UUID
    public let vehicleID: UUID?
    public let startedAt: Date
    public let endedAt: Date
    public let kilometres: Double?
    public let vehicleLitres: Double?
    public let idleFuel: TripIdleFuel?
    public let dynamicMovingLitres: Double?
    public let dynamicCoveredKM: Double?
    public let vehicleCoveredKm: Double
    public let fuelComplete: Bool
    public let hasGap: Bool
    public let route: [TrackPoint]
    public let fuelMethod: String
    public let needsReview: Bool
    public let distanceGap: Bool
    public let context: RecordingContext?
}

public struct TripRecorder: Codable {
    public private(set) var active: ActiveRecording?
    public private(set) var completed = [RecordingResult]()
    public private(set) var nextVehicleID: UUID?
    public private(set) var liveJourney = LiveJourney()
    public var storeRoute = false {
        didSet { if !storeRoute { active?.route.removeAll() } }
    }
    // An ephemeral anchor lets totals-only tracking measure a path without writing coordinates to disk.
    private var anchor: TrackPoint?
    private var lastFixAt: Date?
    private var lastSpeedUnavailable = false
    private var anchorAccuracy: Double?
    private enum CodingKeys: CodingKey { case active, completed, nextVehicleID, storeRoute }
    public init() {}

    public mutating func useNext(_ id: UUID?) { nextVehicleID = id }

    /// Only an explicit driver action opens a recording. Repeated starts preserve its identity.
    @discardableResult public mutating func start(at date: Date, chosen: UUID? = nil, context: RecordingContext? = nil) -> UUID {
        if let active { return active.id }
        let identity = chosen ?? nextVehicleID
        let record = ActiveRecording(id: UUID(), vehicleID: identity, startedAt: date, context: context,
                                     needsReview: identity == nil, lastEvent: date)
        active = record
        liveJourney = LiveJourney()
        anchor = nil
        lastFixAt = nil
        lastSpeedUnavailable = false
        anchorAccuracy = nil
        return record.id
    }

    /// Reopen the same recording after relaunch. The driver decides when to finish it.
    public mutating func recover() {
        guard active != nil else { return }
        restoreJourneyIfNeeded()
        lostLocation(at: active?.lastEvent)
        active?.fuel.disconnect()
        if let last = active?.lastEvent { active?.idle?.disconnect(at: last) }
    }

    mutating func restoreDemoAnchor(_ point: TrackPoint) {
        anchor = point
        lastFixAt = point.timestamp
        anchorAccuracy = 2
    }

    /// Only coordinates the driver previously chose to save can survive relaunch.
    mutating func restoreJourneyIfNeeded() {
        guard liveJourney.latestFix == nil, storeRoute, let route = active?.route else { return }
        for point in route {
            guard (-90...90).contains(point.latitude), (-180...180).contains(point.longitude) else {
                liveJourney.breakLine()
                continue
            }
            if let previous = liveJourney.latestFix,
               !(0...75).contains(point.timestamp.timeIntervalSince(previous.timestamp)) {
                liveJourney.breakLine()
            }
            liveJourney.observe(point, extendsPath: true)
        }
    }

    public mutating func restoreContextIfMissing(_ context: RecordingContext) {
        if active?.context == nil {
            active?.context = context
        } else if active?.context?.isHybrid == nil {
            let hybrid = active?.context?.requiresRunningEngine == true || context.requiresRunningEngine
            active?.context?.isHybrid = hybrid
        }
    }

    @discardableResult
    public mutating func ingest(_ point: TrackPoint, accuracy: Double, speed: Double, received: Date) -> Bool {
        guard let startedAt = active?.startedAt, let lastEvent = active?.lastEvent, point.timestamp >= startedAt,
              (-90...90).contains(point.latitude), (-180...180).contains(point.longitude),
              (0...50).contains(accuracy), (0...30).contains(received.timeIntervalSince(point.timestamp)),
              lastFixAt.map({ point.timestamp > $0 }) ?? true else { return false }
        let elapsed = anchor.map { point.timestamp.timeIntervalSince($0.timestamp) }
        let metres = anchor.map { $0.metres(to: point) } ?? 0
        if let elapsed, elapsed <= IdleTracking.locationFreshness, metres / elapsed > 75 { return false }

        let previousFixAt = lastFixAt
        let speedUnavailable = speed < 0 || !speed.isFinite
        let reportedStopped = !speedUnavailable && speed <= 0.25
        if lastFixAt == nil, active?.distanceGap == false, reportedStopped,
           point.timestamp.timeIntervalSince(startedAt) <= FuelMeasurements.boundaryTolerance {
            active?.hasGPS = true
        }
        let previousAccuracy = anchorAccuracy ?? accuracy
        let noiseFloor = max(3, min(accuracy, previousAccuracy) * 0.75)
        let stationaryNoise = (reportedStopped && metres <= max(noiseFloor, accuracy + previousAccuracy))
            || (speedUnavailable && metres <= min(5, noiseFloor))
        let continuous = elapsed.map { $0 <= IdleTracking.locationFreshness } ?? false
        let stopped = reportedStopped || (speedUnavailable && continuous && stationaryNoise)
        // With unknown speed, two colocated fixes can retrospectively establish a stop.
        let heldStill = continuous && stationaryNoise && speedUnavailable && lastSpeedUnavailable
        if active?.idle == nil { active?.idle = IdleTracking() }
        if reportedStopped, continuous, !stationaryNoise {
            // Two zero-speed endpoints can be separated by real travel. The new
            // position supersedes the provisional stop between those endpoints.
            active?.idle?.closeStop(at: nil)
        }
        active?.idle?.observeFix(at: point.timestamp, stopped: stopped, stationarySince: heldStill ? previousFixAt : nil)
        lastSpeedUnavailable = speedUnavailable
        active?.lastEvent = max(point.timestamp, lastEvent)
        active?.lastLocationAt = point.timestamp
        lastFixAt = point.timestamp
        let newSegment = elapsed.map { $0 > IdleTracking.locationFreshness } ?? true
        if let elapsed, elapsed <= IdleTracking.locationFreshness {
            active?.hasGPS = true
            if metres < noiseFloor || stationaryNoise {
                // Moving fixes accumulate against the last accepted anchor. Stationary
                // jitter refreshes the anchor without adding distance.
                if stationaryNoise { anchor = point; anchorAccuracy = accuracy }
                liveJourney.observe(point, extendsPath: false)
                return true
            }
            let segmentKM = metres / 1_000
            if active?.context?.drivingCondition == .dynamic || active?.context?.drivingCondition == .towing {
                let observedSpeed = speed.isFinite && speed > 0.25 ? speed : metres / elapsed
                let effectiveSpeed = max(0, min(42, observedSpeed))
                let previousSpeed = active?.lastDynamicSpeed ?? effectiveSpeed
                let acceleration = max(0, min(2.5, (effectiveSpeed - previousSpeed) / elapsed))
                let cityRate = active?.context?.cityAverage ?? active?.context?.average
                let highwayRate = active?.context?.highwayAverage ?? active?.context?.average
                if let cityRate, let highwayRate {
                    // Blend the car's calibrated rates by speed, then account for
                    // extra demand during acceleration and high-speed cruising.
                    let rawHighwayShare = max(0, min(1, (effectiveSpeed - 9) / 14))
                    let env = active?.context?.drivingEnvironment ?? .automatic
                    let highwayShare: Double
                    let accelWeight: Double
                    let environmentMultiplier: Double
                    switch env {
                    case .automatic:
                        highwayShare = rawHighwayShare
                        accelWeight = 0.28
                        environmentMultiplier = 1.0
                    case .city:
                        highwayShare = rawHighwayShare * 0.55
                        accelWeight = 0.34
                        environmentMultiplier = 1.04
                    case .freeway:
                        highwayShare = min(1, max(rawHighwayShare, 0.72))
                        accelWeight = 0.22
                        environmentMultiplier = 0.97
                    }
                    let baseline = (cityRate * (1 - highwayShare) + highwayRate * highwayShare) * environmentMultiplier
                    let accelerationFactor = 1 + accelWeight * acceleration
                    let dragFactor = 1 + max(0, effectiveSpeed - 28) * 0.012
                    let priorLitres = active?.dynamicMovingLitres ?? 0
                    let priorKM = active?.dynamicCoveredKM ?? 0
                    let towing = active?.context?.drivingCondition == .towing
                        ? TowingFuelModel.extraLitres(weightKG: active?.context?.towWeightKG ?? 0,
                                                      segmentKM: segmentKM, speedMPS: effectiveSpeed,
                                                      accelerationMPS2: acceleration,
                                                      fuelType: active?.context?.fuelType) : 0
                    let baseLitres = segmentKM * baseline / 100
                    let accelerationLitres = baseLitres * (accelerationFactor - 1)
                    let highSpeedLitres = (baseLitres + accelerationLitres) * (dragFactor - 1)
                    let sample = DynamicEstimateSample(timestamp: point.timestamp, speedMPS: effectiveSpeed,
                                                       accelerationMPS2: acceleration, cityRate: cityRate,
                                                       highwayRate: highwayRate, highwayShare: highwayShare,
                                                       blendedRate: baseline, accelerationFactor: accelerationFactor,
                                                       highSpeedFactor: dragFactor, segmentKM: segmentKM)
                    if active?.dynamicBreakdown == nil { active?.dynamicBreakdown = DynamicEstimateBreakdown() }
                    active?.dynamicBreakdown?.append(sample, baseline: baseLitres,
                                                      acceleration: accelerationLitres,
                                                      highSpeed: highSpeedLitres, towing: towing)
                    active?.dynamicMovingLitres = priorLitres
                        + segmentKM * baseline * accelerationFactor * dragFactor / 100 + towing
                    active?.dynamicCoveredKM = priorKM + segmentKM
                }
                active?.lastDynamicSpeed = effectiveSpeed
            }
            active?.kilometres += segmentKM
        } else if elapsed != nil || (active?.hasGPS == false && point.timestamp.timeIntervalSince(startedAt) > IdleTracking.locationFreshness) {
            active?.hasGap = true
            active?.distanceGap = true
        }

        var routePoint = point
        if newSegment { routePoint.beginsSegment = true }
        liveJourney.observe(routePoint, extendsPath: true)
        if storeRoute { active?.route.append(routePoint) }
        anchor = point
        anchorAccuracy = accuracy
        return true
    }

    @discardableResult
    public mutating func fuelRate(_ litresPerHour: Double, at date: Date) -> Bool {
        guard let startedAt = active?.startedAt, let km = active?.kilometres, let lastEvent = active?.lastEvent,
              date >= startedAt, active?.fuel.rate(litresPerHour, at: date, km: km) == true else { return false }
        active?.adapterDisconnected = nil
        active?.lastEvent = max(date, lastEvent)
        return true
    }

    @discardableResult
    public mutating func fuelCounter(_ litres: Double, resolution: Double, at date: Date) -> Bool {
        guard let startedAt = active?.startedAt, let km = active?.kilometres, let lastEvent = active?.lastEvent,
              date >= startedAt, active?.fuel.counter(litres, resolution: resolution, at: date, km: km) == true else { return false }
        active?.adapterDisconnected = nil
        active?.lastEvent = max(date, lastEvent)
        return true
    }

    @discardableResult
    public mutating func engineRPM(_ rpm: Double, at date: Date) -> Bool {
        guard let startedAt = active?.startedAt, let lastEvent = active?.lastEvent, date >= startedAt else { return false }
        if active?.idle == nil { active?.idle = IdleTracking() }
        guard active?.idle?.observeRPM(rpm, at: date) == true else { return false }
        active?.lastEvent = max(lastEvent, date)
        return true
    }

    public mutating func lostLocation(at date: Date? = nil) {
        active?.lastDynamicSpeed = nil
        if let date, active != nil {
            // Discard queued GPS fixes generated before permission or signal was lost.
            lastFixAt = max(lastFixAt ?? date, date)
        }
        active?.idle?.closeStop(at: date)
        lastSpeedUnavailable = false
        active?.hasGap = true
        active?.distanceGap = true
        anchor = nil
        liveJourney.breakLine()
    }

    public mutating func disconnected(at date: Date) {
        guard let last = active?.lastEvent else { return }
        active?.lastEvent = max(date, last)
        active?.adapterDisconnected = true
        active?.idle?.disconnect(at: date)
        active?.fuel.disconnect()
    }

    @discardableResult public mutating func reconnected() -> Bool {
        guard active?.adapterDisconnected == true else { return false }
        active?.adapterDisconnected = nil
        return true
    }

    public mutating func finish(at date: Date) {
        guard let record = active else { return }
        completed.append(record.measurements(at: date))
        active = nil
        liveJourney = LiveJourney()
        anchor = nil
        lastFixAt = nil
    }

    public mutating func acknowledge(_ id: UUID) { completed.removeAll { $0.id == id } }
}
