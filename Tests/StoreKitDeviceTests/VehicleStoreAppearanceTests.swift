import ImageIO
import FuelCore
import FuelIntegrations
import SwiftData
import SwiftUI
import XCTest
@testable import FuelTrax

@MainActor
final class VehicleStoreAppearanceTests: XCTestCase {
    func testTowingStudioKeepsEquippedIllustrationForEitherTrailer() throws {
        for preset in [VehiclePresetRegistry.prado250, try XCTUnwrap(VehiclePresetRegistry.models.first { $0.model == "Everest" })] {
            var vehicle = VehiclePresetDefaults.forPreset(preset).makeVehicle(for: preset)
            vehicle.appearance.accessories = ["roofRack", "towHitch"]
            vehicle.appearance.paintID = preset.paints.last?.id
            var previews = Set<Data>()
            for trailer in TowVisualStyle.allCases {
                let size = CGSize(width: 440, height: 185)
                let studio = VehicleStudioPreview(vehicle: vehicle, preferModel: true, trailer: trailer)
                    .frame(width: size.width, height: size.height)
                let convoy = TowingConvoyArtwork(vehicle: vehicle, height: size.height, width: size.width, trailer: trailer)
                let image = try XCTUnwrap(ImageRenderer(content: studio).uiImage)
                let data = try XCTUnwrap(image.pngData())
                XCTAssertEqual(data, ImageRenderer(content: convoy).uiImage?.pngData())
                XCTAssertTrue(previews.insert(data).inserted, trailer.title)
                var stock = vehicle
                stock.appearance.accessories = []
                let stockStudio = VehicleStudioPreview(vehicle: stock, preferModel: true, trailer: trailer)
                    .frame(width: size.width, height: size.height)
                XCTAssertNotEqual(data, ImageRenderer(content: stockStudio).uiImage?.pngData())
                var customised = vehicle
                customised.appearance.towPaint = .blue
                let painted = TowingConvoyArtwork(vehicle: customised, height: size.height, width: size.width, trailer: trailer)
                let paintedData = try XCTUnwrap(ImageRenderer(content: painted).uiImage?.pngData())
                XCTAssertNotEqual(data, paintedData, trailer.title)
                customised.appearance.towRim = .alloy
                let fitted = TowingConvoyArtwork(vehicle: customised, height: size.height, width: size.width, trailer: trailer)
                XCTAssertNotEqual(paintedData, ImageRenderer(content: fitted).uiImage?.pngData(), trailer.title)
                let attachment = XCTAttachment(image: image)
                attachment.name = preset.model + " towing " + trailer.rawValue
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
    }

    func testArchivedPresetIsHiddenButStoredCarAndTripSurviveReopening() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = GarageStore(demo: false, directory: directory)
        let preset = try XCTUnwrap(VehiclePresetRegistry.preset(id: "au.model-y-juniper.2026"))
        let car = VehiclePresetDefaults.forPreset(preset).makeVehicle(for: preset)
        let trip = Trip(vehicleID: car.id, start: .distantPast, end: .now, originalKM: 24)
        XCTAssertTrue(store.save(car))
        XCTAssertTrue(store.save(trip))
        let reopened = GarageStore(demo: false, directory: directory)
        XCTAssertTrue(reopened.vehicles.isEmpty)
        XCTAssertEqual(reopened.vehicle(car.id)?.appearance, car.appearance)
        XCTAssertEqual(reopened.trips, [trip])
    }

    func testSavedAccessoriesReplaceCachedVehicleArtOutsideTheEditor() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = GarageStore(demo: false, directory: directory)
        for preset in VehiclePresetRegistry.all {
            var car = VehiclePresetDefaults.forPreset(preset).makeVehicle(for: preset)
            let before = try XCTUnwrap(SavedVehicleArtwork.thumbnail(for: car.appearance)?.pngData())
            car.appearance.accessories = [try XCTUnwrap(car.appearance.availableAccessories.first).rawValue]
            XCTAssertTrue(store.save(car))
            let reopened = GarageStore(demo: false, directory: directory)
            let saved = try XCTUnwrap(reopened.vehicle(car.id)?.appearance)
            let after = try XCTUnwrap(SavedVehicleArtwork.thumbnail(for: saved)?.pngData())
            XCTAssertNotEqual(before, after, preset.id)
            XCTAssertEqual(after, SavedVehicleArtwork.thumbnail(for: saved)?.pngData())
        }
    }

    func testEveryAccessoryRemainsVisibleInTheEquippedBuild() throws {
        for preset in VehiclePresetRegistry.all {
            var car = preset.defaultAppearance
            car.accessories = Set(car.availableAccessories.map(\.rawValue))
            let base = try XCTUnwrap(VehicleArtworkImages.image(for: car, thumbnail: false))
            let fitted = SavedVehicleArtwork.image(base: base, appearance: car, thumbnail: false)
            let complete = try XCTUnwrap(fitted.pngData())
            for accessory in car.availableAccessories {
                var partial = car
                partial.accessories.remove(accessory.rawValue)
                let changed = SavedVehicleArtwork.image(base: base, appearance: partial, thumbnail: false)
                XCTAssertNotEqual(complete, changed.pngData(), "\(preset.id) / \(accessory.title)")
            }
            if car.isPrado || ["Jimny", "Commodore", "LandCruiser 79", "Outback", "Golf GTI", "Everest", "LandCruiser 300", "Model Y", "D-MAX", "Triton", "Carnival", "i30", "Cooper S"].contains(preset.model) {
                let attachment = XCTAttachment(image: fitted)
                attachment.name = (preset.artworkKey ?? "Prado") + " combined accessory fit"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
    }

    func testFivePradoGradesDifferInTheSamePaintAtBothSizes() throws {
        let preset = VehiclePresetRegistry.prado250
        for thumbnail in [true, false] {
            var rendered = Set<Data>()
            for trim in preset.trims {
                let appearance = VehicleAppearance(presetID: preset.id, trimID: trim, paintID: "frosted-white")
                let image = try XCTUnwrap(VehicleArtworkImages.image(for: appearance, thumbnail: thumbnail))
                XCTAssertTrue(rendered.insert(try XCTUnwrap(image.pngData())).inserted, trim)
                if !thumbnail {
                    let attachment = XCTAttachment(image: image)
                    attachment.name = "Prado 250 " + trim
                    attachment.lifetime = .keepAlways
                    add(attachment)
                }
            }
        }
    }

    func testStudioPaintsCoverEveryCatalogueFinish() throws {
        for preset in VehiclePresetRegistry.all.filter({ $0.artworkKey != nil }) {
            let key = try XCTUnwrap(preset.artworkKey)
            for paint in preset.paints {
                let name = key + "-" + String(format: "%06X", paint.swatchRGB)
                let url = try XCTUnwrap(VehicleArtworkImages.resource(name, extension: "webp"))
                let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
                XCTAssertNotNil(VehicleArtworkImages.sampled(source, limit: 192))
            }
        }
    }

    func testLegacyGarageMigrationAndAppearanceEditPreserveTheLedger() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let when = Date(timeIntervalSince1970: 1_750_000_000)
        var original = Vehicle(name: "Weekend", make: "Toyota", model: "LandCruiser Prado 250",
                               year: "2025", average: 8.125, mode: .dongle)
        original.averages = [AverageEntry(date: .distantPast, value: 7.6), AverageEntry(date: when, value: 8.125)]
        let fill = FillUp(vehicleID: original.id, date: when, litres: 42, centsPerLitre: 195, odometer: 20000)
        let trip = Trip(vehicleID: original.id, start: when, end: when.addingTimeInterval(600), average: 7.6,
                        price: 1.95, originalKM: 24, tag: "Commute")
        let encoder = JSONEncoder()
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: encoder.encode(original)) as? [String: Any])
        legacy.removeValue(forKey: "appearance")
        do {
            let config = ModelConfiguration(url: directory.appending(path: "Garage.store"), cloudKitDatabase: .none)
            let container = try ModelContainer(for: GarageRecord.self, configurations: config)
            let context = ModelContext(container)
            for (id, kind, payload) in [(original.id, "vehicle", try JSONSerialization.data(withJSONObject: legacy)),
                                        (trip.id, "trip", try encoder.encode(trip)),
                                        (fill.id, "fill", try encoder.encode(fill))] {
                context.insert(GarageRecord(key: kind + "/" + id.uuidString, kind: kind, payload: payload))
            }
            try context.save()
        }

        let store = GarageStore(demo: false, directory: directory)
        var migrated = try XCTUnwrap(store.vehicle(original.id))
        XCTAssertEqual(migrated.appearance.presetID, VehiclePresetRegistry.prado250.id)
        XCTAssertNil(migrated.appearance.trimID)
        XCTAssertNil(migrated.appearance.paintID)
        migrated.appearance.trimID = "Kakadu"
        migrated.appearance.paintID = "frosted-white"
        XCTAssertTrue(store.save(migrated))
        let reopened = GarageStore(demo: false, directory: directory)
        XCTAssertEqual(reopened.vehicles, [migrated])
        XCTAssertEqual(migrated.averages, original.averages)
        XCTAssertEqual(reopened.fills, [fill])
        XCTAssertEqual(reopened.trips, [trip])
        XCTAssertEqual(reopened.price(for: original.id, at: when), 1.95)
        XCTAssertEqual(try XCTUnwrap(reopened.trips.first?.cost), 3.5568, accuracy: 0.0001)
    }
}
