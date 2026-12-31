import Foundation

public extension Vehicle {
    var usesHybridPowertrain: Bool {
        fuelType.localizedCaseInsensitiveContains("hybrid")
            || appearance.preset?.variants.first(where: { $0.name == appearance.trimID })?.isHybrid == true
    }
}

/// Time observed during a recording, including only the portions outside the selected
/// fuel sensor's coverage. Stored with the receipt so future defaults cannot alter it.
public struct TripIdleFuel: Codable, Equatable {
    public let stationarySeconds: TimeInterval
    private let possibleEngineSeconds: TimeInterval
    private let confirmedEngineSeconds: TimeInterval
    public private(set) var litresPerHour: Double?
    private var requiresRunningEngine: Bool
    private var useRecordedSensors: Bool

    public init(stationarySeconds: TimeInterval, possibleEngineSeconds: TimeInterval, confirmedEngineSeconds: TimeInterval,
                fuelType: String?, isHybrid: Bool) {
        self.stationarySeconds = stationarySeconds
        self.possibleEngineSeconds = possibleEngineSeconds
        self.confirmedEngineSeconds = confirmedEngineSeconds
        self.litresPerHour = Self.rate(for: fuelType)
        self.requiresRunningEngine = isHybrid
        self.useRecordedSensors = true
    }

    public var estimatedSeconds: TimeInterval {
        if !useRecordedSensors { return requiresRunningEngine ? 0 : stationarySeconds }
        return requiresRunningEngine ? confirmedEngineSeconds : possibleEngineSeconds
    }

    /// Light-duty idle consumption, converted from US gallons/hour and rounded to
    /// litres/hour. AFDC Petroleum Reduction Planning Tool methodology, table 5.
    public static func rate(for fuelType: String?) -> Double? {
        guard let fuelType else { return nil }
        switch fuelType.lowercased() {
        case "diesel", "diesel hybrid": return 0.64
        case "petrol", "petrol hybrid", "gasoline", "hybrid": return 0.87
        default: return nil
        }
    }

    /// Apply inputs recovered from a legacy recording that had no vehicle context.
    public func withFuelType(_ fuelType: String?, isHybrid: Bool) -> Self {
        var updated = self
        updated.litresPerHour = Self.rate(for: fuelType)
        updated.requiresRunningEngine = isHybrid
        return updated
    }

    mutating func reassign(to vehicle: Vehicle, compatible: Bool) {
        litresPerHour = Self.rate(for: vehicle.fuelType)
        requiresRunningEngine = vehicle.usesHybridPowertrain
        useRecordedSensors = compatible
    }
}
