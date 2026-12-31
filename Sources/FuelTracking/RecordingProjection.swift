import Foundation
import FuelCore

/// Capture the inputs once, including a deliberately unknown average or price.
/// A missing context identifies a journal written before these snapshots existed.
public struct RecordingContext: Codable, Equatable {
    public let vehicleName: String?
    public let fuelType: String?
    public let usesDongle: Bool
    public let average: Double?
    public let drivingCondition: DrivingCondition?
    public let drivingEnvironment: DrivingEnvironment?
    public let cityAverage: Double?
    public let highwayAverage: Double?
    public let towWeightKG: Double?
    public let price: Double?
    public internal(set) var isHybrid: Bool?
    var requiresRunningEngine: Bool { isHybrid == true || fuelType?.localizedCaseInsensitiveContains("hybrid") == true }

    public init(vehicleName: String? = nil, fuelType: String? = nil, usesDongle: Bool = false,
                average: Double? = nil, price: Double? = nil, isHybrid: Bool = false, drivingCondition: DrivingCondition? = nil, drivingEnvironment: DrivingEnvironment? = nil, cityAverage: Double? = nil, highwayAverage: Double? = nil, towWeightKG: Double? = nil) {
        self.vehicleName = vehicleName
        self.fuelType = fuelType
        self.usesDongle = usesDongle
        self.average = average
        self.drivingCondition = drivingCondition
        self.drivingEnvironment = drivingEnvironment
        self.cityAverage = cityAverage
        self.highwayAverage = highwayAverage
        self.towWeightKG = towWeightKG
        self.price = price
        self.isHybrid = isHybrid || fuelType?.localizedCaseInsensitiveContains("hybrid") == true
    }
}

public extension ActiveRecording {
    /// Publishing the dashboard must not retain a second copy of the growing GPS route.
    var displayReadings: Self {
        var readings = self
        readings.route = []
        return readings
    }

    func isEstimatingIdle(at date: Date) -> Bool {
        idle?.isEstimating(at: date, context: context) == true && !fuel.estimate(start: startedAt, end: date).complete
    }

    var latestMeasurementAt: Date? {
        [lastLocationAt, fuel.lastCounter?.date, fuel.lastRateDate].compactMap { $0 }.max()
    }

    func locationIsStale(at date: Date) -> Bool {
        date.timeIntervalSince(lastLocationAt ?? startedAt) > IdleTracking.locationFreshness
    }

    /// Reassess quality once when a silent sensor crosses its freshness boundary.
    func nextQualityChange(after date: Date) -> Date? {
        let fuelDates = [fuel.lastCounter?.date, fuel.lastRateDate].compactMap { $0 }
        var boundaries = fuelDates.map { $0.addingTimeInterval(FuelMeasurements.boundaryTolerance + 0.1) }
        if let rpmChange = idle?.nextEngineChange { boundaries.append(rpmChange) }
        boundaries.append((lastLocationAt ?? startedAt).addingTimeInterval(IdleTracking.locationFreshness + 0.1))
        return boundaries.filter { $0 > date }.min()
    }

    /// The live screen and final receipt use the same distance, sensor coverage and costing rules.
    func trip(at date: Date, legacyContext: RecordingContext? = nil) -> Trip {
        measurements(at: date).trip(legacyContext: legacyContext, includeRoute: false)
    }

    internal func measurements(at date: Date) -> RecordingResult {
        let end = max(startedAt, lastEvent, date)
        let estimate = fuel.estimate(start: startedAt, end: end)
        let missingDistance = distanceGap || (lastLocationAt != nil && locationIsStale(at: end))
        return RecordingResult(id: id, vehicleID: vehicleID, startedAt: startedAt, endedAt: end,
                               kilometres: measuredKM, vehicleLitres: estimate.litres,
                               idleFuel: idle?.snapshot(at: end, fuel: estimate, context: context),
                               dynamicMovingLitres: dynamicMovingLitres, dynamicCoveredKM: dynamicCoveredKM,
                               vehicleCoveredKm: min(kilometres, estimate.coveredKm), fuelComplete: estimate.complete,
                               hasGap: hasGap || missingDistance || (estimate.litres != nil && !estimate.complete),
                               route: route, fuelMethod: estimate.method, needsReview: needsReview || hasGap || missingDistance,
                               distanceGap: missingDistance, context: context)
    }
}

public extension RecordingResult {
    func trip(legacyContext: RecordingContext? = nil, includeRoute: Bool = true) -> Trip {
        let inputs = context ?? legacyContext
        let idle = context == nil && legacyContext != nil
            ? idleFuel?.withFuelType(inputs?.fuelType, isHybrid: inputs?.requiresRunningEngine == true) : idleFuel
        var trip = Trip(id: id, vehicleID: vehicleID, start: startedAt, end: endedAt,
                    average: inputs?.average, price: inputs?.price, originalKM: kilometres,
                    vehicleLitres: vehicleLitres, coveredKM: vehicleCoveredKm, fuelComplete: fuelComplete,
                    hasGap: hasGap, distanceGap: distanceGap, fuelMethod: fuelMethod, idleFuel: idle,
                    route: includeRoute ? route.map {
                        RoutePoint(latitude: $0.latitude, longitude: $0.longitude, date: $0.timestamp,
                                   beginsSegment: $0.beginsSegment)
                    } : [], needsReview: needsReview)
        trip.drivingCondition = inputs?.drivingCondition
        trip.towWeightKG = inputs?.towWeightKG
        trip.fuelTypeAtRecording = inputs?.fuelType
        trip.dynamicMovingLitres = dynamicMovingLitres
        trip.dynamicCoveredKM = dynamicCoveredKM
        return trip
    }
}

public extension Trip {
    var activeMissingCostLabel: String? {
        if cost != nil { return nil }
        if km == nil && litres == nil { return "Distance pending" }
        if litres == nil { return "Fuel needed" }
        return "Price needed"
    }
}
