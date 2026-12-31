import Foundation

/// A vehicle's visual identity. Trip measurements and calibration history are stored separately.
public struct VehicleAppearance: Codable, Hashable, Sendable {
    public var presetID: String?
    public var trimID: String?
    public var paintID: String?
    public var photoID: String?
    public var wheelStyleID: String? = nil
    public var glassTintID: String? = nil
    public var roofRack: Bool? = nil
    public var accentRGB: UInt32? = nil
    public var plateText: String? = nil
    public var bonnetStripe: Bool? = nil
    /// Legacy encoded key retained so existing Prado garages keep their selections.
    public var pradoAccessories: Set<String>? = nil
    public var towVisualStyleID: String? = nil
    public var towPaint: TowPaint?
    public var towRim: TowRim?
    public var rideHeightID: String? = nil
    public var lampStyleID: String? = nil
    public var trimFinishID: String? = nil
    public var wheelDesignID: String? = nil
    public var wheelDiameterID: String? = nil
    public var tyreStyleID: String? = nil

    public init(presetID: String? = nil, trimID: String? = nil, paintID: String? = nil, photoID: String? = nil) {
        self.presetID = presetID
        self.trimID = trimID
        self.paintID = paintID
        self.photoID = photoID
    }

    public static var prado: Self { VehiclePresetRegistry.prado250.defaultAppearance }
    public var preset: VehiclePreset? { VehiclePresetRegistry.preset(id: presetID) }
    public var paint: VehiclePaint? { preset?.paints.first { $0.id == paintID } }
    public var renderAssetName: String? {
        guard let preset else { return nil }
        return (paint ?? preset.availablePaints(for: trimID).first ?? preset.defaultPaint).renderAssetName
    }
    public var modelResourceName: String? { preset?.model3D?.name }
    public var isPrado: Bool { presetID == VehiclePresetRegistry.prado250.id }
    public var pradoPremiumWheels: Bool { isPrado && (trimID == "VX" || trimID == "Kakadu") }
    public var pradoAllTerrainTyres: Bool { isPrado && trimID == "Altitude" }
    public var supportsTowingPreview: Bool {
        preset != nil
    }
    public var sportRimAsset: String? {
        switch modelResourceName {
        case "commodore-vf-sedan", "commodore-vf-wagon": "rim-vf-split-spoke"
        case "golf-gti-75": "rim-gti-blade"
        default: nil
        }
    }
    public var accessories: Set<String> {
        get { pradoAccessories ?? [] }
        set { pradoAccessories = newValue }
    }
    public var availableAccessories: [VehicleAccessory] {
        guard let name = preset?.model3D?.name else { return [] }
        switch name {
        case "prado-250": return VehicleAccessory.pradoEquipment
        case "jimny-3d": return [.roofRack, .roofBasket, .surfboard, .spareCover]
        case "commodore-vf-sedan": return [.roofRack, .spoiler]
        case "commodore-vf-wagon": return [.roofRack, .spoiler]
        case "landcruiser-79": return [.roofRack, .canopy, .bullBar, .snorkel, .drivingLights, .towHitch]
        case "subaru-outback": return [.roofRack, .roofBox, .kayak, .towHitch]
        case "golf-gti-75": return [.roofRack, .spoiler, .mirrorCaps]
        case "ford-everest": return [.roofRack, .towingMirrors, .sideSteps, .towHitch]
        case "landcruiser-300": return [.roofRack, .roofBasket, .bullBar, .snorkel, .awning, .towHitch]
        case "model-y-juniper": return [.roofRack, .roofBox, .towHitch]
        case "isuzu-dmax": return [.roofRack, .bullBar, .sideSteps, .towHitch]
        case "mitsubishi-triton": return [.roofRack, .snorkel, .sideSteps, .towHitch]
        case "kia-carnival": return [.roofRack, .roofBox, .sideSteps, .towHitch]
        case "hyundai-i30": return [.roofRack, .spoiler, .roofBox]
        case "mini-cooper": return [.roofRack, .roofBox, .mirrorCaps]
        case "model3-highland": return [.roofRack, .roofBasket, .towHitch]
        case "toyota-hilux", "ford-ranger", "ranger-px":
            return [.bullBar, .roofRack, .snorkel, .sideSteps, .roofBasket, .lightBar, .awning, .towHitch]
        case "byd-shark", "cybertruck", "audi-q5-8r", "audi-q5", "toyota-rav4", "mazda-cx5":
            return [.roofRack, .sideSteps, .roofBasket, .lightBar, .awning, .towHitch]
        default:
            return [.roofRack, .roofBasket, .lightBar, .awning, .towHitch]
        }
    }
    public func has(_ accessory: VehicleAccessory) -> Bool {
        (accessories.contains(accessory.rawValue))
            || (accessory == .roofRack && roofRack == true)
    }
    public var towVisualStyle: TowVisualStyle {
        TowVisualStyle(rawValue: towVisualStyleID ?? "") ?? .caravan
    }
}

public enum VehicleAccessory: String, CaseIterable, Identifiable, Sendable {
    case bullBar, roofRack, snorkel, sideSteps, roofBasket, lightBar, awning, rearLadder, spareWheel, towHitch
    case surfboard, spareCover, spoiler, canopy, drivingLights, roofBox, kayak, mirrorCaps, towingMirrors

    public static let pradoEquipment: [Self] = [.bullBar, .roofRack, .snorkel, .sideSteps, .roofBasket, .lightBar, .awning, .rearLadder, .spareWheel, .towHitch]
    public var id: Self { self }
    public var title: String {
        switch self {
        case .surfboard: "Surfboard carrier"
        case .spareCover: "Spare wheel cover"
        case .spoiler: "Rear spoiler"
        case .canopy: "Alloy tray canopy"
        case .drivingLights: "Driving lights"
        case .roofBox: "Roof box"
        case .kayak: "Kayak carrier"
        case .mirrorCaps: "Silver mirror caps"
        case .towingMirrors: "Towing mirrors"
        case .bullBar: "Bull bar"
        case .roofRack: "Roof rack"
        case .snorkel: "Snorkel"
        case .sideSteps: "Side steps"
        case .roofBasket: "Roof basket"
        case .lightBar: "LED light bar"
        case .awning: "Side awning"
        case .rearLadder: "Rear ladder"
        case .spareWheel: "Rear spare wheel"
        case .towHitch: "Tow hitch"
        }
    }
}

@available(*, deprecated, renamed: "VehicleAccessory")
public typealias PradoAccessory = VehicleAccessory

public enum TowVisualStyle: String, CaseIterable, Identifiable, Sendable {
    case boxTrailer, cageTrailer, enclosedTrailer
    case caravan, popTop, teardrop, offRoad, family
    public var id: Self { self }
    public var isCaravan: Bool {
        switch self {
        case .boxTrailer, .cageTrailer, .enclosedTrailer: false
        default: true
        }
    }
    public var title: String {
        switch self {
        case .boxTrailer: "Box trailer"
        case .cageTrailer: "Cage trailer"
        case .enclosedTrailer: "Enclosed cargo trailer"
        case .caravan: "Touring caravan"
        case .popTop: "Pop-top caravan"
        case .teardrop: "Teardrop camper"
        case .offRoad: "Off-road caravan"
        case .family: "Family tandem caravan"
        }
    }
}

public enum TowPaint: String, Codable, CaseIterable, Sendable {
    case factory = "Factory", charcoal = "Charcoal", sand = "Sandstone", eucalyptus = "Eucalyptus", blue = "Ocean blue"
}

public enum TowRim: String, Codable, CaseIterable, Sendable {
    case factory = "Factory", alloy = "Machined five-spoke", steel = "Black steel"
}

public struct VehiclePaint: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let swatchRGB: UInt32
    public let renderAssetName: String
    public let trims: Set<String>
}

public struct VehicleModelResource: Hashable, Sendable {
    public let name: String
    public let paintMaterialNames: Set<String>
}

public struct VehicleVariant: Hashable, Sendable {
    public let name: String
    public let fuelType: String
    public let average: Double?
    public let cityAverage: Double?
    public let highwayAverage: Double?
    public let towCapacityKG: Double?
    public let isHybrid: Bool

    init(_ name: String, _ fuelType: String, _ average: Double? = nil,
         city: Double? = nil, highway: Double? = nil, towKG: Double? = nil, isHybrid: Bool = false) {
        self.name = name
        self.fuelType = fuelType
        self.average = average
        self.cityAverage = city
        self.highwayAverage = highway
        self.towCapacityKG = towKG
        self.isHybrid = isHybrid
    }
}

public struct VehiclePreset: Identifiable, Hashable, Sendable {
    public let id: String
    public let manufacturer: String
    public let model: String
    public let generation: String
    public let modelYear: Int
    public let variants: [VehicleVariant]
    public let paints: [VehiclePaint]
    public let defaultPaint: VehiclePaint
    public let defaultTrim: String
    public let model3D: VehicleModelResource?
    public let artworkKey: String?

    public var trims: [String] { variants.map(\.name) }
    public var displayModel: String { generation.isEmpty ? model : "\(model) \(generation)" }
    public var defaultAppearance: VehicleAppearance {
        VehicleAppearance(presetID: id, trimID: defaultTrim, paintID: defaultPaint.id)
    }

    public func availablePaints(for trim: String?) -> [VehiclePaint] {
        guard let trim, trims.contains(trim) else { return paints }
        return paints.filter { $0.trims.contains(trim) }
    }

    static func catalogue(id: String, manufacturer: String, model: String, generation: String = "",
                          year: Int, artwork: String, variants: [VehicleVariant], paints: [(String, UInt32)],
                          paintTrims: [String: Set<String>] = [:]) -> Self {
        precondition(!variants.isEmpty && !paints.isEmpty)
        let trims = Set(variants.map(\.name))
        let finishes = paints.map { name, rgb in
            let slug = name.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: "-")
            return VehiclePaint(id: slug, name: name, swatchRGB: rgb, renderAssetName: artwork + "-" + slug,
                                trims: paintTrims[name] ?? trims)
        }
        let defaultTrim = variants[0].name
        guard let defaultPaint = finishes.first(where: { $0.trims.contains(defaultTrim) }) else {
            preconditionFailure("The default vehicle grade needs an available paint")
        }
        return Self(id: id, manufacturer: manufacturer, model: model, generation: generation, modelYear: year,
                    variants: variants, paints: finishes, defaultPaint: defaultPaint, defaultTrim: defaultTrim,
                    model3D: VehicleModelResource(name: artwork, paintMaterialNames: ["Body"]), artworkKey: artwork)
    }
}

public enum VehiclePresetRegistry {
    public static let prado250: VehiclePreset = {
        let all: Set<String> = ["GX", "GXL", "VX", "Altitude", "Kakadu"]
        let utility: Set<String> = ["GX", "GXL", "Altitude"]
        func finish(_ id: String, _ name: String, _ colour: UInt32, _ trims: Set<String>) -> VehiclePaint {
            VehiclePaint(id: id, name: name, swatchRGB: colour, renderAssetName: "prado-250-" + id, trims: trims)
        }
        let white = finish("glacier-white", "Glacier White", 0xE9E9E5, utility)
        return VehiclePreset(
            id: "au.toyota.landcruiser-prado.250.2025", manufacturer: "Toyota", model: "LandCruiser Prado",
            generation: "250", modelYear: 2025,
            variants: ["GX", "GXL", "VX", "Altitude", "Kakadu"].map {
                VehicleVariant($0, "Diesel", 7.6, city: 8.8, highway: 6.9, towKG: 3_500)
            },
            paints: [white, finish("frosted-white", "Frosted White", 0xE3E1D9, all),
                     finish("midnight-alloy", "Midnight Alloy", 0x575C60, utility),
                     finish("ebony", "Ebony", 0x242526, utility),
                     finish("eclipse-black", "Eclipse Black", 0x34353A, all),
                     finish("dusty-bronze", "Dusty Bronze", 0x797166, all),
                     finish("tanami-taupe", "Tanami Taupe", 0xB49E7A, ["Altitude"]),
                     finish("ningaloo-blue", "Ningaloo Blue", 0x709CA8, ["Altitude"])],
            defaultPaint: white, defaultTrim: "GX",
            model3D: VehicleModelResource(name: "prado-250", paintMaterialNames: ["Body"]), artworkKey: nil
        )
    }()

    public static let all = [prado250] + q5AndImpreza + popularCars
    private static let archivedByID = Dictionary(uniqueKeysWithValues: archivedPresets.map { ($0.id, $0) })

    public static func isArchived(id: String?) -> Bool {
        id.flatMap { archivedByID[$0] } != nil
    }

    public static func preset(id: String?) -> VehiclePreset? {
        guard let id else { return nil }
        return archivedByID[id] ?? all.first { $0.id == id }
    }

    public static func configurations(for preset: VehiclePreset) -> [VehiclePreset] {
        all.filter { $0.manufacturer == preset.manufacturer && $0.model == preset.model }
            .sorted { $0.modelYear != $1.modelYear ? $0.modelYear > $1.modelYear : $0.generation < $1.generation }
    }

    public static let models: [VehiclePreset] = {
        var seen = Set<String>()
        return all.compactMap { preset in
            guard seen.insert(preset.manufacturer + "/" + preset.model).inserted else { return nil }
            return configurations(for: preset).first
        }
    }()

    /// Older journals stored the preset's make, model and year, but no paint or grade.
    static func legacyAppearance(make: String, model: String, year: String) -> VehicleAppearance {
        // The Prado was the only preset available before appearances were stored.
        let matches = prado250.manufacturer.caseInsensitiveCompare(make.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
            && prado250.displayModel.caseInsensitiveCompare(model.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
            && String(prado250.modelYear) == year.trimmingCharacters(in: .whitespacesAndNewlines)
        return VehicleAppearance(presetID: matches ? prado250.id : nil)
    }
}

/// Initial inputs for a newly added preset. Looking up artwork or editing a saved
/// vehicle's appearance never reapplies these values.
public struct VehiclePresetDefaults: Sendable {
    public let nickname: String
    public let fuelType: String
    public let average: Double?
    public let cityAverage: Double?
    public let highwayAverage: Double?
    public let towCapacityKG: Double?
    private let trim: String

    public static func forPreset(_ preset: VehiclePreset, trim: String? = nil) -> Self {
        let selected = trim ?? preset.defaultTrim
        let variant = preset.variants.first { $0.name == selected }
        return Self(nickname: preset.id == VehiclePresetRegistry.prado250.id ? "Prado" : preset.model,
                    fuelType: variant?.fuelType ?? "Other",
                    average: variant?.average,
                    cityAverage: variant?.cityAverage,
                    highwayAverage: variant?.highwayAverage,
                    towCapacityKG: variant?.towCapacityKG,
                    trim: selected)
    }

    public func makeVehicle(for preset: VehiclePreset) -> Vehicle {
        let appearance = VehicleAppearance(presetID: preset.id, trimID: trim,
                                           paintID: preset.availablePaints(for: trim).first?.id)
        return Vehicle(name: nickname, fuelType: fuelType, make: preset.manufacturer, model: preset.displayModel,
                       year: String(preset.modelYear), average: average,
                       cityAverage: cityAverage, highwayAverage: highwayAverage,
                       towCapacityKG: towCapacityKG, appearance: appearance)
    }
}
