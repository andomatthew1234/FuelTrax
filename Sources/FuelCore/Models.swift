import Foundation

public enum DrivingCondition: String, CaseIterable, Codable, Sendable {
    case combined = "Combined"
    case highway = "Highway/Freeway"
    case city = "City"
    case dynamic = "Dynamic"
    case towing = "Towing"
    case manualInput = "Manual input"
    case pairDongle = "Pair a dongle"

    public var title: String {
        switch self {
        case .combined: "Flat rate"
        case .highway: "Flat rate: Freeway"
        case .city: "Flat rate: City"
        case .dynamic: "Dynamic"
        case .towing: "Towing"
        case .manualInput: "Enter L used after drive"
        case .pairDongle: "Pair dongle"
        }
    }
    public var detail: String {
        switch self {
        case .combined: "Calculates L used purely by distance."
        case .highway: "Calculates L used purely by distance, adjusted for driving on the freeway."
        case .city: "Calculates L used purely by distance, adjusted for city driving."
        case .dynamic: "Uses an algorithm with incline, distance, acceleration and road blend to determine how many L of fuel used."
        case .towing: "Adjusted from algorithm for your specific trailer weight."
        case .manualInput: "Requires manual input of litres used after each drive."
        case .pairDongle: "Measure live fuel use with a Bluetooth OBD-II adapter."
        }
    }
}

public enum DrivingEnvironment: String, CaseIterable, Codable, Sendable, Identifiable {
    case automatic = "Automatic"
    case city = "City driving"
    case freeway = "Freeway driving"

    public var id: Self { self }

    public var title: String { rawValue }

    public var detail: String {
        switch self {
        case .automatic:
            "Uses standard algorithm with road blend to determine acceleration and fuel economy."
        case .city:
            "Algorithm is adjusted for fuel economy in the city."
        case .freeway:
            "Algorithm is adjusted for fuel economy on a freeway."
        }
    }
}

public enum TowWeightPreset: Int, CaseIterable, Identifiable, Sendable {
    case light, medium, heavy
    public var id: Self { self }
    public var title: String {
        switch self {
        case .light: "Light"
        case .medium: "Medium"
        case .heavy: "Heavy"
        }
    }
    public func kilograms(for ratedCapacity: Double) -> Double {
        let fraction: Double = switch self {
        case .light: 0.2
        case .medium: 0.45
        case .heavy: 0.85
        }
        return min(ratedCapacity, max(25, (ratedCapacity * fraction / 25).rounded() * 25))
    }
}

public enum TrackingMode: String, CaseIterable, Codable {
    case average = "Fuel Average"
    case dongle = "Pair Dongle"
}

public struct AverageEntry: Codable, Equatable {
    public var date: Date
    public var value: Double?
    public init(date: Date, value: Double?) { self.date = date; self.value = value }
}

public struct Vehicle: Identifiable, Codable, Equatable {
    public var id = UUID()
    public var name: String
    public var fuelType: String
    public var make: String
    public var model: String
    public var year: String
    public var average: Double?
    public var cityAverage: Double?
    public var highwayAverage: Double?
    public var towCapacityKG: Double?
    public var averages: [AverageEntry] = []
    public var mode: TrackingMode
    public var archived = false
    public var appearance: VehicleAppearance

    public init(id: UUID = UUID(), name: String, fuelType: String = "Diesel", make: String = "", model: String = "", year: String = "", average: Double? = nil, cityAverage: Double? = nil, highwayAverage: Double? = nil, towCapacityKG: Double? = nil, mode: TrackingMode = .average, archived: Bool = false, appearance: VehicleAppearance = VehicleAppearance()) {
        self.id = id; self.name = name; self.fuelType = fuelType
        self.make = make; self.model = model; self.year = year
        self.average = average; self.cityAverage = cityAverage; self.highwayAverage = highwayAverage
        self.towCapacityKG = towCapacityKG; self.mode = mode; self.archived = archived
        self.appearance = appearance
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        fuelType = try values.decode(String.self, forKey: .fuelType)
        make = try values.decode(String.self, forKey: .make)
        model = try values.decode(String.self, forKey: .model)
        year = try values.decode(String.self, forKey: .year)
        average = try values.decodeIfPresent(Double.self, forKey: .average)
        cityAverage = try values.decodeIfPresent(Double.self, forKey: .cityAverage)
        highwayAverage = try values.decodeIfPresent(Double.self, forKey: .highwayAverage)
        towCapacityKG = try values.decodeIfPresent(Double.self, forKey: .towCapacityKG)
        averages = try values.decodeIfPresent([AverageEntry].self, forKey: .averages) ?? []
        mode = try values.decode(TrackingMode.self, forKey: .mode)
        archived = try values.decodeIfPresent(Bool.self, forKey: .archived) ?? false
        appearance = try values.decodeIfPresent(VehicleAppearance.self, forKey: .appearance)
            ?? VehiclePresetRegistry.legacyAppearance(make: make, model: model, year: year)
    }

    public func average(for condition: DrivingCondition, at date: Date) -> Double? {
        switch condition {
        case .combined, .dynamic, .towing, .manualInput, .pairDongle: return average(at: date)
        case .city: return cityAverage ?? average(at: date)
        case .highway: return highwayAverage ?? average(at: date)
        }
    }

    public func average(at date: Date) -> Double? {
        guard !averages.isEmpty else { return average }
        return averages.filter { $0.date <= date }.max { $0.date < $1.date }?.value
    }

    public var ratedTowCapacityKG: Double? {
        if let towCapacityKG, towCapacityKG.isFinite, towCapacityKG > 0 { return towCapacityKG }
        if let preset = appearance.preset {
            let trim = appearance.trimID ?? preset.defaultTrim
            if let variantTow = preset.variants.first(where: { $0.name == trim })?.towCapacityKG {
                return variantTow
            }
        }
        return appearance.presetID == VehiclePresetRegistry.prado250.id ? 3_500 : nil
    }

    /// A full-tank result changes the overall baseline. Keep any separately
    /// entered city and freeway rates in the same proportion for future drives.
    public mutating func useMeasuredAverage(_ measured: Double) {
        guard measured.isFinite, measured > 0 else { return }
        if let previous = average, previous.isFinite, previous > 0 {
            let ratio = measured / previous
            if let cityAverage { self.cityAverage = cityAverage * ratio }
            if let highwayAverage { self.highwayAverage = highwayAverage * ratio }
        }
        average = measured
    }
}

public struct FillUp: Identifiable, Codable, Equatable {
    public var id: UUID
    public var vehicleID: UUID
    public var date: Date
    public var litres: Double?
    public var centsPerLitre: Double?
    public var odometer: Double?
    public var full: Bool
    public var receiptTotal: Double?
    public var total: Double? {
        if let receiptTotal { return receiptTotal }
        guard let litres, let centsPerLitre else { return nil }
        return litres * centsPerLitre / 100
    }
    public init(id: UUID = UUID(), vehicleID: UUID, date: Date, litres: Double? = nil, centsPerLitre: Double? = nil, odometer: Double? = nil, full: Bool = false, receiptTotal: Double? = nil) {
        self.id = id; self.vehicleID = vehicleID; self.date = date; self.litres = litres
        self.centsPerLitre = centsPerLitre; self.odometer = odometer; self.full = full; self.receiptTotal = receiptTotal
    }
}

public struct RoutePoint: Codable, Equatable {
    public var latitude: Double
    public var longitude: Double
    public var date: Date
    public var beginsSegment: Bool?
    public init(latitude: Double, longitude: Double, date: Date, beginsSegment: Bool? = nil) {
        self.latitude = latitude; self.longitude = longitude; self.date = date
        self.beginsSegment = beginsSegment
    }
}

public struct Trip: Identifiable, Codable, Equatable {
    public var id: UUID
    public var vehicleID: UUID?
    public var readingVehicleID: UUID?
    public var start: Date
    public var end: Date
    public var average: Double?
    public var drivingCondition: DrivingCondition?
    public var towWeightKG: Double?
    public var fuelTypeAtRecording: String?
    public var dynamicMovingLitres: Double?
    public var dynamicCoveredKM: Double?
    public var price: Double?
    public var originalKM: Double?
    public var originalDistanceSource: String
    public var vehicleLitres: Double?
    public var idleFuel: TripIdleFuel?
    public var coveredKM: Double?
    public var fuelComplete: Bool
    public var hasGap: Bool
    public var distanceGap: Bool?
    public var fuelMethod: String
    public var manualKM: Double?
    public var manualLitres: Double?
    public var enteredLitres: Double?
    public var tag: String
    public var route: [RoutePoint]
    public var needsReview: Bool

    public init(id: UUID = UUID(), vehicleID: UUID?, start: Date, end: Date, average: Double? = nil, price: Double? = nil, originalKM: Double? = nil, originalDistanceSource: String = "GPS", vehicleLitres: Double? = nil, coveredKM: Double? = nil, fuelComplete: Bool = false, hasGap: Bool = false, distanceGap: Bool = false, fuelMethod: String = "", idleFuel: TripIdleFuel? = nil, enteredLitres: Double? = nil, tag: String = "", route: [RoutePoint] = [], needsReview: Bool = false) {
        self.id = id; self.vehicleID = vehicleID; self.readingVehicleID = vehicleID
        self.start = start; self.end = end; self.average = average; self.price = price
        self.originalKM = originalKM; self.originalDistanceSource = originalDistanceSource
        self.idleFuel = idleFuel
        self.vehicleLitres = vehicleLitres; self.coveredKM = coveredKM; self.fuelComplete = fuelComplete
        self.hasGap = hasGap; self.distanceGap = distanceGap; self.fuelMethod = fuelMethod; self.enteredLitres = enteredLitres
        self.tag = tag; self.route = route; self.needsReview = needsReview
    }

    public var km: Double? { manualKM ?? originalKM }
    public var compatibleReading: Bool { readingVehicleID == vehicleID }
    public var effectiveVehicleLitres: Double? { compatibleReading ? vehicleLitres : nil }
    public var distanceSource: String { km == nil ? "Unknown" : (manualKM == nil ? originalDistanceSource : "Manual") }
    public var estimatedKM: Double? {
        guard let km else { return nil }
        guard effectiveVehicleLitres != nil else { return km }
        if fuelComplete { return 0 }
        guard distanceGap != true || manualKM != nil, let coveredKM, km >= coveredKM else { return nil }
        return km - coveredKM
    }
    public var estimatedIdleLitres: Double? {
        guard drivingCondition != .manualInput, manualLitres == nil, enteredLitres == nil, !(fuelComplete && effectiveVehicleLitres != nil),
              let idleFuel, idleFuel.estimatedSeconds > 0, let rate = idleFuel.litresPerHour else { return nil }
        return idleFuel.estimatedSeconds * rate / 3600
    }
    public var litres: Double? {
        if fuelTypeAtRecording == "Electric" { return 0 }
        if let manual = manualLitres ?? enteredLitres { return manual }
        if drivingCondition == .manualInput { return nil }
        if fuelComplete, let measured = effectiveVehicleLitres { return measured }
        guard let estimatedKM else { return nil }
        let idle = estimatedIdleLitres
        let towingWeight = drivingCondition == .towing ? towWeightKG : nil
        func towingFallback(_ distance: Double) -> Double {
            guard let towingWeight, towingWeight > 0 else { return 0 }
            return TowingFuelModel.extraLitres(weightKG: towingWeight, segmentKM: distance,
                                               speedMPS: 16, accelerationMPS2: 0,
                                               fuelType: fuelTypeAtRecording)
        }
        if drivingCondition == .dynamic || drivingCondition == .towing, let dynamicMovingLitres, let dynamicCoveredKM, dynamicCoveredKM > 0,
           let km, km > 0, effectiveVehicleLitres == nil {
            let known = min(km, dynamicCoveredKM)
            return dynamicMovingLitres * known / dynamicCoveredKM
                + max(0, km - known) * (average ?? 0) / 100
                + towingFallback(max(0, km - known)) + (idle ?? 0)
        }
        if estimatedKM == 0, let idle { return (effectiveVehicleLitres ?? 0) + idle }
        guard let average else { return nil }
        return (effectiveVehicleLitres ?? 0) + estimatedKM * average / 100
            + towingFallback(estimatedKM) + (idle ?? 0)
    }
    public var partial: Bool {
        drivingCondition != .manualInput && manualLitres == nil && enteredLitres == nil
            && effectiveVehicleLitres != nil && !fuelComplete
    }
    public var fuelSource: String {
        if fuelTypeAtRecording == "Electric" { return "Electric" }
        if manualLitres != nil || enteredLitres != nil { return "Manual" }
        if drivingCondition == .manualInput { return "Unknown" }
        if effectiveVehicleLitres != nil { return fuelComplete ? "Vehicle" : (litres == nil ? "Incomplete" : "Partly estimated") }
        guard litres != nil else { return "Unknown" }
        if (dynamicCoveredKM ?? 0) > 0 {
            if drivingCondition == .towing { return "Towing estimate" }
            if drivingCondition == .dynamic { return "Automatic estimate" }
        }
        if drivingCondition == .towing, (towWeightKG ?? 0) > 0 { return "Towing estimate" }
        return "Estimated"
    }
    public var cost: Double? {
        if fuelTypeAtRecording == "Electric" { return 0 }
        guard let litres, let price else { return nil }
        return litres * price
    }
    public var efficiency: Double? {
        guard let km, km > 0, let litres else { return nil }
        return litres * 100 / km
    }
    public mutating func reassign(to vehicle: Vehicle, price newPrice: Double?) {
        // The first explicit identification binds unassigned sensor data to its vehicle.
        if readingVehicleID == nil, vehicleLitres != nil || idleFuel != nil { readingVehicleID = vehicle.id }
        if vehicleID != vehicle.id {
            fuelTypeAtRecording = vehicle.fuelType
            dynamicMovingLitres = nil
            dynamicCoveredKM = nil
        }
        vehicleID = vehicle.id; average = vehicle.average(for: drivingCondition ?? .combined, at: start); price = newPrice
        let compatible = compatibleReading
        idleFuel?.reassign(to: vehicle, compatible: compatible)
        needsReview = false
    }
}

public enum FuelFormat {
    public static func money(_ value: Double) -> String {
        "A$" + value.formatted(.number.locale(Locale(identifier: "en_AU")).precision(.fractionLength(2)))
    }
    public static func number(_ value: Double, digits: Int = 1) -> String {
        value.formatted(.number.locale(Locale(identifier: "en_AU")).precision(.fractionLength(0...digits)))
    }
}
