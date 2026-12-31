import Foundation
import FuelCore

public struct FuelDisplayTotals: Codable, Hashable, Sendable {
    public var cost: Double
    public var km: Double
    public var tripCount: Int
    public var missingCost: Int
    public var missingPrice: Int?
    public var missingDistance: Int
    public var partialTrips: Int?
    public init(cost: Double = 0, km: Double = 0, tripCount: Int = 0, missingCost: Int = 0, missingDistance: Int = 0, missingPrice: Int? = nil, partialTrips: Int? = nil) {
        self.cost = cost
        self.km = km
        self.tripCount = tripCount
        self.partialTrips = partialTrips
        self.missingPrice = missingPrice
        self.missingDistance = missingDistance
        self.missingCost = missingCost
    }

    public var costLabel: String {
        guard tripCount > 0, missingCost >= tripCount else { return Self.money(cost) }
        return missingPrice == tripCount ? "Price needed" : "Cost unavailable"
    }
    public var qualifier: String? {
        let knownSpend = missingCost > 0 && missingCost < tripCount
        if (partialTrips ?? 0) > 0 { return knownSpend ? "Known spend · partial data" : "Partial data" }
        return knownSpend ? "Known spend" : nil
    }
    public var distanceLabel: String {
        if tripCount > 0 && missingDistance == tripCount { return "Distance needed" }
        let formatted = km.formatted(.number.precision(.fractionLength(0...1))) + " km"
        return missingDistance > 0 ? formatted + " known" : formatted
    }
    public static func money(_ amount: Double) -> String {
        amount.formatted(.currency(code: "AUD").locale(Locale(identifier: "en_AU")))
    }
}

public struct FuelDisplayVehicle: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var totals: FuelDisplayTotals
    public var appearance: VehicleAppearance?
    public init(id: UUID, name: String, totals: FuelDisplayTotals, appearance: VehicleAppearance? = nil) {
        self.appearance = appearance
        self.id = id
        self.name = name
        self.totals = totals
    }
}

public enum FuelStopPhase: String, Codable, Hashable, Sendable {
    case suggested
    case enteringOnPhone
    case approved
}

public struct FuelStopPrompt: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var phase: FuelStopPhase
    public var station: String
    public var suggestedCentsPerLitre: Double?
    public var fuelType: String

    public init(id: UUID, phase: FuelStopPhase = .suggested, station: String,
                suggestedCentsPerLitre: Double? = nil, fuelType: String = "Fuel") {
        self.id = id
        self.phase = phase
        self.station = station
        self.suggestedCentsPerLitre = suggestedCentsPerLitre
        self.fuelType = fuelType
    }

    public var pricePerLitreLabel: String? {
        guard let cents = suggestedCentsPerLitre, cents.isFinite, cents > 0 else { return nil }
        return Self.formatCentsPerLitre(cents)
    }

    public static func formatCentsPerLitre(_ cents: Double) -> String {
        cents.formatted(.number.locale(Locale(identifier: "en_AU")).precision(.fractionLength(0...1))) + " c/L"
    }

    public var openURL: URL {
        URL(string: "fueltrax://fill-stop/" + id.uuidString)!
    }

    public var enterURL: URL {
        URL(string: "fueltrax://fill-stop/" + id.uuidString + "?mode=enter")!
    }
}

public struct StationNavigationPrompt: Codable, Hashable, Sendable {
    public var stationName: String
    public var instruction: String
    public var maneuverSymbol: String
    public var distanceToTurnMeters: Double
    public var remainingMeters: Double
    public var etaSeconds: Double

    public init(stationName: String, instruction: String, maneuverSymbol: String,
                distanceToTurnMeters: Double, remainingMeters: Double, etaSeconds: Double) {
        self.stationName = stationName
        self.instruction = instruction
        self.maneuverSymbol = maneuverSymbol
        self.distanceToTurnMeters = distanceToTurnMeters
        self.remainingMeters = remainingMeters
        self.etaSeconds = etaSeconds
    }

    public var turnDistanceLabel: String {
        if distanceToTurnMeters < 1_000 {
            let rounded = max(10, Int((distanceToTurnMeters / 10).rounded()) * 10)
            return "\(rounded) m"
        }
        return String(format: "%.1f km", distanceToTurnMeters / 1_000)
    }

    public var etaLabel: String {
        let mins = max(1, Int((etaSeconds / 60).rounded()))
        return "\(mins) min"
    }
}

public struct FuelDisplayDrive: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var vehicle: String
    public var status: String
    public var km: Double
    public var litres: Double?
    public var cost: Double?
    public var distanceKnown: Bool
    public var startedAt: Date?
    public var fuelSource: String?
    public var missingCostLabel: String?
    public var measuredAt: Date?
    public var fuelStopID: UUID?
    public var lastPumpPrice: Double?
    public var fuelStop: FuelStopPrompt?
    public var navigation: StationNavigationPrompt?
    public var fuelStopURL: URL? {
        fuelStop?.openURL ?? fuelStopID.flatMap { URL(string: "fueltrax://fill-stop/" + $0.uuidString) }
    }
    public var appearance: VehicleAppearance?
    public init(id: UUID, vehicle: String, status: String, km: Double, litres: Double?, cost: Double?, distanceKnown: Bool = true,
                startedAt: Date? = nil, fuelSource: String? = nil, missingCostLabel: String? = nil, measuredAt: Date? = nil,
                appearance: VehicleAppearance? = nil, fuelStop: FuelStopPrompt? = nil, navigation: StationNavigationPrompt? = nil) {
        self.appearance = appearance
        self.id = id
        self.distanceKnown = distanceKnown
        self.vehicle = vehicle
        self.status = status
        self.km = km
        self.litres = litres
        self.cost = cost
        self.startedAt = startedAt
        self.fuelSource = fuelSource
        self.missingCostLabel = missingCostLabel
        self.measuredAt = measuredAt
        self.fuelStop = fuelStop
        self.fuelStopID = fuelStop?.id
        self.navigation = navigation
    }
}

public extension FuelDisplayDrive {
    var distanceLabel: String {
        distanceKnown ? km.formatted(.number.precision(.fractionLength(1))) + " km" : "Distance pending"
    }
    var costLabel: String {
        cost.map(FuelDisplayTotals.money) ?? missingCostLabel ?? "Cost unavailable"
    }
    var fuelLabel: String {
        litres.map { $0.formatted(.number.precision(.fractionLength(2))) + " L" } ?? "Fuel pending"
    }
    func drivingURL(isDemo: Bool) -> URL {
        URL(string: "fueltrax://drive/\(id.uuidString)?demo=\(isDemo ? 1 : 0)")!
    }
}

/// Called for recording changes, never for elapsed seconds. Identity and quality changes
/// take effect immediately. Continuous readings share one update per interval.
public enum DriveActivityUpdates {
    public static let minimumInterval: TimeInterval = 15
    public static let freshnessInterval: TimeInterval = 180

    public static func nextUpdate(from old: FuelDisplayDrive, to new: FuelDisplayDrive,
                                  lastSent: Date, now: Date) -> Date? {
        if old.fuelStop != new.fuelStop || old.fuelStopID != new.fuelStopID || old.navigation != new.navigation || old.lastPumpPrice != new.lastPumpPrice || old.id != new.id || old.vehicle != new.vehicle || old.appearance != new.appearance || old.status != new.status
            || old.startedAt != new.startedAt || old.fuelSource != new.fuelSource
            || old.missingCostLabel != new.missingCostLabel || old.distanceKnown != new.distanceKnown
            || (old.cost == nil) != (new.cost == nil) || (old.litres == nil) != (new.litres == nil) {
            return now
        }
        if old.costLabel != new.costLabel || old.distanceLabel != new.distanceLabel || old.fuelLabel != new.fuelLabel {
            return max(now, lastSent.addingTimeInterval(minimumInterval))
        }
        if let oldDate = old.measuredAt, let newDate = new.measuredAt,
           newDate.timeIntervalSince(oldDate) >= freshnessInterval / 2 {
            return max(now, lastSent.addingTimeInterval(minimumInterval))
        }
        return nil
    }
}

/// Small and coordinate-free. The extension consumes ready-to-display totals from the app.
public struct FuelDisplaySnapshot: Codable, Hashable, Sendable {
    public var day: Date
    public var updated: Date
    public var vehicles: [FuelDisplayVehicle]
    public var household: FuelDisplayTotals
    public var active: FuelDisplayDrive?
    public var lastTrip: String?
    public var drivingVehicleID: UUID?
    public var isDemo: Bool
    public init(day: Date, updated: Date, vehicles: [FuelDisplayVehicle], household: FuelDisplayTotals,
                active: FuelDisplayDrive?, lastTrip: String?, isDemo: Bool, drivingVehicleID: UUID? = nil) {
        self.day = day
        self.updated = updated
        self.vehicles = vehicles
        self.household = household
        self.active = active
        self.lastTrip = lastTrip
        self.drivingVehicleID = drivingVehicleID
        self.isDemo = isDemo
    }
    public static var empty: Self {
        Self(day: .now, updated: .distantPast, vehicles: [], household: .init(), active: nil, lastTrip: nil, isDemo: false)
    }
    public func today(vehicleID: UUID?, at date: Date, calendar: Calendar = .autoupdatingCurrent) -> FuelDisplayTotals? {
        if let vehicleID, !vehicles.contains(where: { $0.id == vehicleID }) { return nil }
        guard calendar.isDate(day, inSameDayAs: date) else { return .init() }
        if let vehicleID { return vehicles.first { $0.id == vehicleID }?.totals }
        return household
    }
}

#if os(iOS)
public enum DisplaySnapshotFile {
    public static var url: URL? {
        let group = Bundle.main.object(forInfoDictionaryKey: "FuelTraxAppGroup") as? String ?? "group.dev.fueltrax.shared"
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("fuel-today.json")
    }
    public static func read() -> FuelDisplaySnapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(FuelDisplaySnapshot.self, from: data)
    }
    public static func write(_ snapshot: FuelDisplaySnapshot) throws {
        guard let url else { throw CocoaError(.fileWriteNoPermission) }
        try JSONEncoder().encode(snapshot).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
#endif
