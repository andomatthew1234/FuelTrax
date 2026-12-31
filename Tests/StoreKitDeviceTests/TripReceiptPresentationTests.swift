import XCTest
import UniformTypeIdentifiers
import CoreTransferable
import UIKit
import CryptoKit
import FuelCore
import FuelTracking
@testable import FuelTrax

@MainActor
final class TripReceiptPresentationTests: XCTestCase {
    private var trip: Trip {
        let start = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 8, minute: 15))!
        return Trip(vehicleID: UUID(), start: start, end: start.addingTimeInterval(28 * 60),
                    average: 9, price: 1.95, originalKM: 24)
    }

    func testActualShareImageContainsOnlyReceiptFields() async throws {
        var original = trip
        let summary = ReceiptSummary(trip: original, vehicle: "Prado", isDemo: true, appearance: .prado)
        XCTAssertEqual(summary.reference, String(original.id.uuidString.prefix(8)))
        XCTAssertEqual(summary.cost, "A$4.21")
        XCTAssertEqual(summary.distance, "24.0 km")
        XCTAssertEqual(summary.fuel, "2.16 L")
        XCTAssertTrue(summary.duration.contains("28"))
        XCTAssertEqual(summary.source, "Estimated")
        XCTAssertEqual(summary.costPerKM, "A$0.18")
        XCTAssertEqual(summary.costPer100KM, "A$17.55")
        let png = try await SharedReceiptImage(receipt: summary).exported(as: .png)
        let image = try XCTUnwrap(UIImage(data: png))
        XCTAssertGreaterThan(try XCTUnwrap(image.cgImage).width, 1000)
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: UTType.png.identifier)
        attachment.name = "FuelTrax signature receipt"
        attachment.lifetime = .keepAlways
        add(attachment)

        original.tag = "Private destination"
        original.route = [RoutePoint(latitude: -37.8, longitude: 144.9, date: original.start)]
        let privateDrive = ReceiptSummary(trip: original, vehicle: "Prado", isDemo: true, appearance: .prado)
        let privatePNG = try await SharedReceiptImage(receipt: privateDrive).exported(as: .png)
        XCTAssertEqual(SHA256.hash(data: png), SHA256.hash(data: privatePNG))

        original.manualLitres = 2.4
        let corrected = ReceiptSummary(trip: original, vehicle: "Prado", isDemo: true)
        XCTAssertEqual(corrected.reference, summary.reference)
        XCTAssertEqual(corrected.cost, "A$4.68")
    }

    func testSharedReceiptChangesVehicleArtworkWithoutChangingMeasurements() async throws {
        let drive = trip
        let white = VehicleAppearance.prado
        var black = white
        black.paintID = "eclipse-black"
        let first = ReceiptSummary(trip: drive, vehicle: "My Prado", appearance: white)
        let second = ReceiptSummary(trip: drive, vehicle: "My Prado", appearance: black)
        XCTAssertEqual(first.cost, second.cost)
        XCTAssertEqual(first.distance, second.distance)
        XCTAssertEqual(first.fuel, second.fuel)
        let firstImage = try await SharedReceiptImage(receipt: first).exported(as: .png)
        let secondImage = try await SharedReceiptImage(receipt: second).exported(as: .png)
        XCTAssertNotEqual(SHA256.hash(data: firstImage), SHA256.hash(data: secondImage))
    }

    func testStationaryAverageDriveKeepsIdleFuelAndCostAfterGarageRelaunch() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let end = start.addingTimeInterval(900)
        let vehicle = Vehicle(name: "Prado", fuelType: "Diesel", average: 7.6, mode: .average)
        let tripID: UUID

        do {
            let store = GarageStore(demo: false, directory: directory)
            let fill = FillUp(vehicleID: vehicle.id, date: start, centsPerLitre: 200)
            XCTAssertTrue(store.save(vehicle, priceEntry: fill))
            let context = RecordingContext(vehicleName: vehicle.name, fuelType: vehicle.fuelType,
                                           average: vehicle.average(at: start), price: store.price(for: vehicle.id, at: start))
            var recorder = TripRecorder()
            tripID = recorder.start(at: start, chosen: vehicle.id, context: context)
            for seconds in stride(from: 0, through: 900, by: 15) {
                let timestamp = start.addingTimeInterval(Double(seconds))
                let point = TrackPoint(latitude: -37.8, longitude: 144.9, timestamp: timestamp)
                XCTAssertTrue(recorder.ingest(point, accuracy: 3, speed: 0, received: timestamp))
            }
            recorder.finish(at: end)
            let restored = try JSONDecoder().decode(TripRecorder.self, from: JSONEncoder().encode(recorder))
            let result = try XCTUnwrap(restored.completed.first)
            XCTAssertEqual(result.id, tripID)
            XCTAssertTrue(store.save(result.trip()))
        }

        let reopened = GarageStore(demo: false, directory: directory)
        XCTAssertNil(reopened.error)
        XCTAssertEqual(reopened.trips.count, 1)
        let saved = try XCTUnwrap(reopened.trips.first)
        XCTAssertEqual(saved.id, tripID)
        XCTAssertEqual(saved.vehicleID, vehicle.id)
        XCTAssertEqual(saved.originalKM, 0)
        XCTAssertNil(saved.vehicleLitres)
        XCTAssertEqual(try XCTUnwrap(saved.idleFuel?.estimatedSeconds), 900, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(saved.litres), 0.16, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(saved.cost), 0.32, accuracy: 0.0001)

        let receipt = ReceiptSummary(trip: saved, vehicle: reopened.vehicle(saved.vehicleID)?.name)
        XCTAssertEqual(receipt.distance, "0.0 km")
        XCTAssertEqual(receipt.fuel, "0.16 L")
        XCTAssertEqual(receipt.cost, "A$0.32")
        XCTAssertEqual(receipt.source, "Estimated")
        XCTAssertEqual(receipt.efficiency, "Unknown")
        XCTAssertEqual(receipt.costPerKM, "Unavailable")
        XCTAssertEqual(receipt.costPer100KM, "Unavailable")
    }

    func testUnknownZeroAndIncompleteReadingsRemainDistinct() {
        var draft = trip
        draft.price = nil
        XCTAssertEqual(ReceiptSummary(trip: draft, vehicle: nil).cost, "Price needed")
        draft.price = 1.95
        draft.originalKM = nil
        var summary = ReceiptSummary(trip: draft, vehicle: nil)
        XCTAssertEqual(summary.cost, "Distance needed")
        XCTAssertEqual(summary.source, "Fuel source unknown")
        XCTAssertEqual(summary.costPerKM, "Unavailable")

        draft.originalKM = 0
        summary = ReceiptSummary(trip: draft, vehicle: "Prado")
        XCTAssertEqual(summary.cost, "A$0.00")
        XCTAssertEqual(summary.costPer100KM, "Unavailable")
        XCTAssertEqual(summary.efficiency, "Unknown")

        draft.originalKM = 24
        draft.vehicleLitres = 0.9
        draft.coveredKM = 8
        draft.distanceGap = true
        draft.hasGap = true
        summary = ReceiptSummary(trip: draft, vehicle: "Prado")
        XCTAssertEqual(summary.cost, "Fuel needed")
        XCTAssertEqual(summary.source, "Incomplete vehicle data")
        XCTAssertTrue(summary.hasGap)
        draft.manualKM = 24
        XCTAssertEqual(ReceiptSummary(trip: draft, vehicle: "Prado").source, "Partly estimated")
        draft.fuelComplete = true
        XCTAssertEqual(ReceiptSummary(trip: draft, vehicle: "Prado").source, "Vehicle data")
        draft.manualLitres = 2.4
        draft.manualKM = 24.1
        summary = ReceiptSummary(trip: draft, vehicle: "Prado")
        XCTAssertEqual(summary.source, "Manual")
        XCTAssertEqual(summary.cost, "A$4.68")
    }

    func testMapBreaksAcrossInvalidPointsAndCaptureGaps() {
        let start = trip.start
        func point(_ seconds: Int, latitude: Double = -37.8, split: Bool = false) -> RoutePoint {
            RoutePoint(latitude: latitude, longitude: 144.9, date: start.addingTimeInterval(Double(seconds)), beginsSegment: split)
        }
        let route = ReceiptRoute([point(0), point(5), point(10, latitude: 181), point(15), point(100), point(108, split: true)])
        XCTAssertEqual(route.segments.map(\.count), [2, 1, 1, 1])
        XCTAssertEqual(route.count, 5)
        XCTAssertTrue(ReceiptRoute([]).segments.isEmpty)
        XCTAssertTrue(ReceiptRoute([point(0, latitude: 181)]).segments.isEmpty)
    }
}
