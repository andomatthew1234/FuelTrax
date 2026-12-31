import Foundation
import FuelCore
import FuelTracking
import XCTest

final class RecordingProjectionTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private func at(_ second: Double) -> Date { start.addingTimeInterval(second) }

    func testLiveAndSavedReceiptKeepTheOriginalPriceAndAverage() throws {
        var recorder = TripRecorder()
        let inputs = RecordingContext(vehicleName: "Sedan", fuelType: "Petrol", average: 9, price: 1.95)
        let id = recorder.start(at: start, chosen: UUID(), context: inputs)
        for i in 0...24 {
            let date = at(Double(i) * 40)
            let longitude = Double(i) * 1_000 / 6_371_000 * 180 / .pi
            recorder.ingest(TrackPoint(latitude: 0, longitude: longitude, timestamp: date),
                            accuracy: 2, speed: 25, received: date)
        }
        let newInputs = RecordingContext(vehicleName: "Renamed", average: 14, price: 3)
        recorder.restoreContextIfMissing(newInputs)
        let active = try XCTUnwrap(recorder.active)
        let live = active.trip(at: at(960), legacyContext: newInputs)
        XCTAssertEqual(live.id, id)
        XCTAssertEqual(live.average, 9)
        XCTAssertEqual(live.price, 1.95)
        XCTAssertEqual(try XCTUnwrap(live.km), 24, accuracy: 1e-8)
        XCTAssertEqual(try XCTUnwrap(live.litres), 2.16, accuracy: 1e-8)
        XCTAssertEqual(FuelFormat.money(try XCTUnwrap(live.cost)), "A$4.21")
        XCTAssertNil(live.activeMissingCostLabel)

        var decoded = try JSONDecoder().decode(TripRecorder.self, from: JSONEncoder().encode(recorder))
        XCTAssertEqual(decoded.active?.context, inputs)
        decoded.finish(at: at(960))
        let queued = try JSONDecoder().decode(TripRecorder.self, from: JSONEncoder().encode(decoded))
        XCTAssertEqual(try XCTUnwrap(queued.completed.first).trip(legacyContext: newInputs), live)
    }

    func testUnpricedTripDoesNotAcquireAReportedPriceAfterStarting() throws {
        var recorder = TripRecorder()
        let inputs = RecordingContext(vehicleName: "Prado", average: 9)
        recorder.start(at: start, chosen: UUID(), context: inputs)
        let pending = try XCTUnwrap(recorder.active).trip(at: start)
        XCTAssertNil(pending.cost)
        XCTAssertEqual(pending.activeMissingCostLabel, "Distance pending")
        DemoDrive.sample(into: &recorder, at: start)
        DemoDrive.sample(into: &recorder, at: at(4))
        recorder.finish(at: at(4))
        let saved = try XCTUnwrap(recorder.completed.first).trip(legacyContext: .init(average: 6, price: 2))
        XCTAssertGreaterThan(try XCTUnwrap(saved.litres), 0)
        XCTAssertNil(saved.price)
        XCTAssertEqual(saved.activeMissingCostLabel, "Price needed")
    }

    func testConnectedAndUnassignedDemoProgressOnlyOnSamplesAndStopOnce() throws {
        for car in [UUID(), nil] {
            var recorder = TripRecorder()
            let inputs = RecordingContext(usesDongle: car != nil, price: car == nil ? nil : 1.95)
            let id = recorder.start(at: start, chosen: car, context: inputs)
            DemoDrive.sample(into: &recorder, at: start)
            let pending = try XCTUnwrap(recorder.active).trip(at: start)
            XCTAssertNil(pending.km)
            var lastDistance = 0.0, lastFuel = 0.0
            for i in stride(from: 2, through: 20, by: 2) {
                let date = at(Double(i))
                DemoDrive.sample(into: &recorder, at: date)
                let live = try XCTUnwrap(recorder.active).trip(at: date)
                XCTAssertEqual(live.id, id)
                XCTAssertGreaterThan(try XCTUnwrap(live.km), lastDistance)
                XCTAssertGreaterThan(try XCTUnwrap(live.litres), lastFuel)
                XCTAssertEqual(live.end.timeIntervalSince(live.start), Double(i))
                XCTAssertEqual(live.fuelSource, "Vehicle")
                if car != nil { XCTAssertGreaterThan(try XCTUnwrap(live.cost), 0) }
                else { XCTAssertNil(live.cost) }
                lastDistance = try XCTUnwrap(live.km)
                lastFuel = try XCTUnwrap(live.litres)
            }
            recorder.finish(at: at(20))
            recorder.finish(at: at(21))
            DemoDrive.sample(into: &recorder, at: at(22))
            XCTAssertNil(recorder.active)
            XCTAssertEqual(recorder.completed.count, 1)
            XCTAssertTrue(try XCTUnwrap(recorder.completed.first).route.isEmpty)
        }
    }

    func testSilentCounterPreservesMeasuredSegmentsAndRevealsPartialCoverage() throws {
        var recorder = TripRecorder()
        recorder.start(at: start, chosen: UUID(), context: .init(usesDongle: true, average: 9, price: 2))
        func sample(_ second: Int, counter: Double?) {
            let date = at(Double(second))
            let point = TrackPoint(latitude: 0, longitude: Double(second) * 0.0001, timestamp: date)
            recorder.ingest(point, accuracy: 2, speed: 11, received: date)
            if let counter { recorder.fuelCounter(counter, resolution: 0.0001, at: date) }
        }
        sample(0, counter: 100)
        sample(5, counter: 100.01)
        let current = try XCTUnwrap(recorder.active)
        XCTAssertEqual(current.trip(at: at(5)).fuelSource, "Vehicle")
        XCTAssertEqual(current.trip(at: at(11)).fuelSource, "Partly estimated")
        recorder.disconnected(at: at(12))
        sample(15, counter: nil)
        sample(20, counter: 101)
        sample(25, counter: 101.02)
        let live = try XCTUnwrap(recorder.active).trip(at: at(25))
        XCTAssertEqual(live.fuelSource, "Partly estimated")
        XCTAssertEqual(try XCTUnwrap(live.vehicleLitres), 0.03, accuracy: 1e-8)
        XCTAssertGreaterThan(try XCTUnwrap(live.litres), 0.03)
        XCTAssertEqual(live.fuelMethod, "Vehicle fuel counter")
        recorder.finish(at: at(25))
        XCTAssertEqual(try XCTUnwrap(recorder.completed.first).trip(), live)
    }

    func testDemoRelaunchReconstructsBriefInterruptionAndNeverOpensOrFinishesADrive() throws {
        var continuous = TripRecorder()
        let id = continuous.start(at: start, context: .init())
        DemoDrive.sample(into: &continuous, at: start)
        DemoDrive.advance(into: &continuous, through: at(10))
        let journal = try JSONEncoder().encode(continuous)
        var recovered = try JSONDecoder().decode(TripRecorder.self, from: journal)
        DemoDrive.advance(into: &continuous, through: at(70))
        DemoDrive.recover(&recovered, at: at(70), locationEnabled: true)
        XCTAssertEqual(recovered.active?.id, id)
        let live = try XCTUnwrap(recovered.active).trip(at: at(70))
        XCTAssertEqual(live, try XCTUnwrap(continuous.active).trip(at: at(70)))
        XCTAssertFalse(live.hasGap)
        XCTAssertGreaterThan(try XCTUnwrap(live.litres), 0)
        XCTAssertTrue(recovered.completed.isEmpty)
        XCTAssertFalse(String(decoding: journal, as: UTF8.self).contains("longitude"))

        var old = try JSONDecoder().decode(TripRecorder.self, from: journal)
        DemoDrive.recover(&old, at: at(3600), locationEnabled: true)
        let stale = try XCTUnwrap(old.active).trip(at: at(3600))
        XCTAssertEqual(stale.id, id)
        XCTAssertTrue(stale.hasGap)
        XCTAssertEqual(stale.distanceGap, true)
        XCTAssertLessThan(try XCTUnwrap(stale.km), 1)
    }

    func testOlderJournalBackfillsOnceAndRetainsPreviouslyUnknownInputs() throws {
        var recorder = TripRecorder()
        recorder.start(at: start, chosen: UUID())
        let oldData = try JSONEncoder().encode(recorder)
        XCTAssertFalse(String(decoding: oldData, as: UTF8.self).contains("context"))
        var restored = try JSONDecoder().decode(TripRecorder.self, from: oldData)
        restored.recover()
        let missing = RecordingContext(vehicleName: "Older car", average: nil, price: nil)
        restored.restoreContextIfMissing(missing)
        restored.restoreContextIfMissing(.init(average: 10, price: 2))
        restored.finish(at: at(60))
        let saved = try XCTUnwrap(restored.completed.first)
        XCTAssertEqual(saved.context, missing)
        XCTAssertNil(saved.trip(legacyContext: .init(price: 2)).price)

        recorder.finish(at: at(60))
        let pending = try JSONDecoder().decode(TripRecorder.self, from: JSONEncoder().encode(recorder))
        XCTAssertEqual(try XCTUnwrap(pending.completed.first).trip(legacyContext: .init(average: 8, price: 1.9)).price, 1.9)
    }
}
