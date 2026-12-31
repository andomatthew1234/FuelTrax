import Foundation
import XCTest
@testable import FuelCore

final class VehicleAppearanceTests: XCTestCase {
    func testPradoAccessoriesAndTowingLookPersistIndependently() throws {
        XCTAssertEqual(VehicleAppearance.prado.availableAccessories.count, 10)
        var first = Vehicle(name: "Touring Prado", appearance: VehiclePresetRegistry.prado250.defaultAppearance)
        var second = Vehicle(name: "Town Prado", appearance: VehiclePresetRegistry.prado250.defaultAppearance)
        first.appearance.pradoAccessories = Set(VehicleAppearance.prado.availableAccessories.map(\.rawValue))
        first.appearance.towVisualStyleID = TowVisualStyle.boxTrailer.rawValue
        first.appearance.towPaint = .sand
        first.appearance.towRim = .steel
        first.appearance.rideHeightID = "lifted"
        first.appearance.lampStyleID = "smoked"
        first.appearance.trimFinishID = "black"
        first.appearance.wheelDesignID = "beadlock"
        first.appearance.wheelDiameterID = "20"
        first.appearance.tyreStyleID = "all-terrain"
        second.appearance.pradoAccessories = [VehicleAccessory.bullBar.rawValue]
        let restored = try JSONDecoder().decode([Vehicle].self, from: JSONEncoder().encode([first, second]))
        XCTAssertEqual(restored, [first, second])
        XCTAssertTrue(restored[0].appearance.has(.roofRack))
        XCTAssertEqual(restored[0].appearance.towVisualStyle, .boxTrailer)
        XCTAssertEqual(restored[0].appearance.wheelDesignID, "beadlock")
        XCTAssertEqual(restored[0].appearance.wheelDiameterID, "20")
        XCTAssertEqual(restored[0].appearance.tyreStyleID, "all-terrain")
        XCTAssertFalse(restored[1].appearance.has(.roofRack))
        XCTAssertEqual(restored[1].appearance.towVisualStyle, .caravan)
        var legacy = VehiclePresetRegistry.prado250.defaultAppearance
        legacy.roofRack = true
        XCTAssertTrue(legacy.has(.roofRack))
    }

    func testEveryCatalogueCarOffersAccessoriesAndKeepsLegacySelections() throws {
        for preset in VehiclePresetRegistry.all {
            var appearance = preset.defaultAppearance
            XCTAssertFalse(appearance.availableAccessories.isEmpty, preset.id)
            XCTAssertTrue(appearance.availableAccessories.contains(.roofRack), preset.id)
            for accessory in appearance.availableAccessories {
                appearance.accessories.insert(accessory.rawValue)
                XCTAssertTrue(appearance.has(accessory), preset.id)
            }
            let restored = try JSONDecoder().decode(VehicleAppearance.self, from: JSONEncoder().encode(appearance))
            XCTAssertEqual(restored, appearance, preset.id)
            XCTAssertEqual(restored.accessories, appearance.accessories, preset.id)
        }
        let corolla = try XCTUnwrap(VehiclePresetRegistry.all.first { $0.model == "Corolla" })
        XCTAssertFalse(corolla.defaultAppearance.availableAccessories.contains(.bullBar))
        let hilux = try XCTUnwrap(VehiclePresetRegistry.all.first { $0.model == "HiLux" })
        XCTAssertTrue(hilux.defaultAppearance.availableAccessories.contains(.snorkel))
    }

    func testCatalogueCoversRequestedYearsBodiesAndVariantDefaults() throws {
        let models = VehiclePresetRegistry.models
        XCTAssertEqual(Set(models.map(\.model)), ["Q5", "Impreza", "HiLux", "Ranger", "RAV4", "CX-5", "Corolla", "Shark 6", "LandCruiser Prado", "D-MAX", "Triton", "Carnival", "i30", "Cooper S", "Jimny", "Commodore", "LandCruiser 79", "Outback", "Golf GTI", "Everest", "LandCruiser 300"])
        let q5 = try XCTUnwrap(models.first { $0.model == "Q5" })
        let years = VehiclePresetRegistry.configurations(for: q5)
        XCTAssertEqual(Set(years.map(\.modelYear)), [2017, 2018, 2019, 2020])
        let generations = years.filter { $0.modelYear == 2017 }
        XCTAssertEqual(Set(generations.map(\.generation)), ["8R", "FY"])
        let first = try XCTUnwrap(generations.first { $0.generation == "FY" })
        let petrol = VehiclePresetDefaults.forPreset(first, trim: "2.0 TFSI quattro sport")
        XCTAssertEqual(petrol.fuelType, "Petrol")
        XCTAssertEqual(petrol.average, 7.3)
        XCTAssertEqual(petrol.makeVehicle(for: first).appearance.trimID, "2.0 TFSI quattro sport")
        let audi2019 = try XCTUnwrap(years.first { $0.modelYear == 2019 })
        let blackEdition = "45 TFSI quattro Black Edition"
        XCTAssertEqual(VehiclePresetDefaults.forPreset(audi2019, trim: blackEdition).average, 7.4)
        XCTAssertEqual(Set(audi2019.availablePaints(for: blackEdition).map(\.name)),
                       ["Glacier White Metallic", "Mythos Black Metallic"])
        let audi2020 = try XCTUnwrap(years.first { $0.modelYear == 2020 })
        XCTAssertTrue(audi2020.availablePaints(for: "50 TDI quattro sport").contains { $0.name == "Turbo Blue" })
        XCTAssertFalse(audi2020.availablePaints(for: "45 TFSI quattro sport").contains { $0.name == "Turbo Blue" })

        let impreza = try XCTUnwrap(models.first { $0.model == "Impreza" })
        XCTAssertEqual(Set(VehiclePresetRegistry.configurations(for: impreza).map(\.generation)), ["Hatch", "Sedan"])
        let all = VehiclePresetRegistry.all
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        for preset in all {
            XCTAssertNotNil(preset.model3D, "Missing 3D studio model for \(preset.id)")
            XCTAssertEqual(Set(preset.trims).count, preset.variants.count)
            XCTAssertEqual(Set(preset.paints.map(\.id)).count, preset.paints.count)
            XCTAssertTrue(preset.trims.contains(preset.defaultTrim))
            for variant in preset.variants {
                XCTAssertFalse(preset.availablePaints(for: variant.name).isEmpty)
            }
            let car = VehiclePresetDefaults.forPreset(preset).makeVehicle(for: preset)
            XCTAssertEqual(try JSONDecoder().decode(Vehicle.self, from: JSONEncoder().encode(car)), car)
            XCTAssertEqual(car.appearance.preset?.id, preset.id)
        }
    }

    func testLegacyRenamedPradoMigratesWithoutInventingPaintOrChangingHistory() throws {
        var original = Vehicle(name: "Family car", make: "Toyota", model: "LandCruiser Prado 250", year: "2025",
                               average: 8.75, mode: .dongle, archived: true)
        original.averages = [AverageEntry(date: .distantPast, value: 7.6), AverageEntry(date: .now, value: 8.75)]
        var payload = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        payload.removeValue(forKey: "appearance")
        let decoded = try JSONDecoder().decode(Vehicle.self, from: JSONSerialization.data(withJSONObject: payload))
        XCTAssertEqual(decoded.appearance.presetID, VehiclePresetRegistry.prado250.id)
        XCTAssertNil(decoded.appearance.paintID)
        XCTAssertNil(decoded.appearance.trimID)
        XCTAssertEqual(decoded.appearance.renderAssetName, "prado-250-glacier-white")
        var expected = original
        expected.appearance = decoded.appearance
        XCTAssertEqual(decoded, expected)
        XCTAssertEqual(try JSONDecoder().decode(Vehicle.self, from: JSONEncoder().encode(decoded)), decoded)
        payload["model"] = "Other"
        payload["name"] = "Prado"
        let custom = try JSONDecoder().decode(Vehicle.self, from: JSONSerialization.data(withJSONObject: payload))
        XCTAssertNil(custom.appearance.presetID)
    }

    func testDifferentPradosAndPhotoOverridesSurviveRoundTripWithoutChangingCosts() throws {
        let preset = VehiclePresetRegistry.prado250
        var first = Vehicle(name: "Family", average: 7.6, appearance: preset.defaultAppearance)
        var second = Vehicle(name: "Work", average: 9.7, appearance: preset.defaultAppearance)
        let trip = Trip(vehicleID: first.id, start: .distantPast, end: .now, average: first.average, price: 1.95, originalKM: 24)
        let savedTrip = try JSONEncoder().encode(trip)
        first.appearance.trimID = "Altitude"
        first.appearance.paintID = "ningaloo-blue"
        second.appearance.paintID = "ebony"
        let photo = UUID().uuidString
        first.appearance.photoID = photo
        first.appearance.wheelStyleID = "bronze"
        first.appearance.glassTintID = "dark"
        first.appearance.roofRack = true
        first.appearance.accentRGB = 0xA77836
        first.appearance.plateText = "MAT-250"
        first.appearance.bonnetStripe = true
        let decoded = try JSONDecoder().decode([Vehicle].self, from: JSONEncoder().encode([first, second]))
        XCTAssertEqual(decoded, [first, second])
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(first.appearance.renderAssetName, "prado-250-ningaloo-blue")
        XCTAssertEqual(second.appearance.renderAssetName, "prado-250-ebony")
        first.appearance.photoID = nil
        XCTAssertEqual(first.appearance.renderAssetName, "prado-250-ningaloo-blue")
        let reopened = try JSONDecoder().decode(Trip.self, from: savedTrip)
        XCTAssertEqual(reopened, trip)
        XCTAssertEqual(reopened.cost ?? 0, 3.5568, accuracy: 0.0001)
    }

    func testArchivedElectricPresetsStillResolveForHistoricalTrips() throws {
        for id in ["au.tesla.model-3.highland.2026", "au.model-y-juniper.2026", "us.tesla.cybertruck.2025"] {
            let preset = try XCTUnwrap(VehiclePresetRegistry.preset(id: id))
            XCTAssertTrue(VehiclePresetRegistry.isArchived(id: id))
            XCTAssertTrue(VehiclePresetRegistry.configurations(for: preset).isEmpty)
            let car = VehiclePresetDefaults.forPreset(preset).makeVehicle(for: preset)
            var trip = Trip(vehicleID: nil, start: .distantPast, end: .now, originalKM: 35)
            trip.reassign(to: car, price: nil)
            trip.drivingCondition = .towing
            trip.towWeightKG = 1500
            XCTAssertEqual(trip.litres, 0)
            XCTAssertEqual(trip.cost, 0)
            XCTAssertEqual(trip.fuelSource, "Electric")
        }
    }

    func testGradeSpecificPaintsAndUnknownPresetFallback() {
        let preset = VehiclePresetRegistry.prado250
        XCTAssertEqual(preset.trims, ["GX", "GXL", "VX", "Altitude", "Kakadu"])
        XCTAssertEqual(preset.availablePaints(for: nil), preset.paints)
        XCTAssertEqual(preset.availablePaints(for: "Altitude").count, 8)
        XCTAssertEqual(Set(preset.availablePaints(for: "VX").map(\.id)), ["eclipse-black", "dusty-bronze", "frosted-white"])
        XCTAssertFalse(preset.availablePaints(for: "GX").contains { $0.id == "ningaloo-blue" })
        let future = VehicleAppearance(presetID: "unknown", paintID: "other", photoID: "local")
        XCTAssertNil(future.preset)
        XCTAssertNil(future.renderAssetName)
        XCTAssertEqual(future.photoID, "local")
    }
}
