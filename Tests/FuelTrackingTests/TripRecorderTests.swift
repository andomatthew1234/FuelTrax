import Foundation
import XCTest
import FuelCore
@testable import FuelTracking

final class TripRecorderTests: XCTestCase {
    func testTowingUsesMoreFuelThanDynamicAndPreservesWeight() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func record(_ condition: DrivingCondition, weight: Double?) throws -> Trip {
            var recorder = TripRecorder()
            let context = RecordingContext(fuelType: "Diesel", average: 8, price: 2,
                                           drivingCondition: condition, cityAverage: 10,
                                           highwayAverage: 6, towWeightKG: weight)
            recorder.start(at: start, chosen: UUID(), context: context)
            for (seconds, longitude, speed) in [(0.0, 0.0, 0.0), (10.0, 0.001, 11.1),
                                                 (20.0, 0.003, 22.2), (30.0, 0.006, 33.3)] {
                let date = start.addingTimeInterval(seconds)
                XCTAssertTrue(recorder.ingest(TrackPoint(latitude: 0, longitude: longitude, timestamp: date),
                                              accuracy: 3, speed: speed, received: date))
            }
            if condition == .towing {
                XCTAssertGreaterThan(try XCTUnwrap(recorder.active?.dynamicBreakdown?.towingLitres), 0)
            }
            recorder.finish(at: start.addingTimeInterval(30))
            return try XCTUnwrap(recorder.completed.first).trip()
        }
        let dynamic = try record(.dynamic, weight: nil)
        let light = try record(.towing, weight: 700)
        let heavy = try record(.towing, weight: 3_000)
        XCTAssertGreaterThan(try XCTUnwrap(light.litres), try XCTUnwrap(dynamic.litres))
        XCTAssertGreaterThan(try XCTUnwrap(heavy.litres), try XCTUnwrap(light.litres))
        XCTAssertEqual(heavy.towWeightKG, 3_000)
        XCTAssertEqual(heavy.fuelSource, "Towing estimate")
        XCTAssertEqual(try JSONDecoder().decode(Trip.self, from: JSONEncoder().encode(heavy)), heavy)
    }
    func testDynamicUsesDrivingPatternAndManualRequiresLitres() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let car = UUID()
        let context = RecordingContext(fuelType: "Petrol", average: 8, price: 2,
                                       drivingCondition: .dynamic, cityAverage: 10, highwayAverage: 6)
        var recorder = TripRecorder()
        recorder.start(at: start, chosen: car, context: context)
        for (seconds, longitude, speed) in [(0.0, 0.0, 0.0), (10.0, 0.001, 11.1),
                                             (20.0, 0.003, 22.2), (30.0, 0.006, 33.3)] {
            let date = start.addingTimeInterval(seconds)
            XCTAssertTrue(recorder.ingest(TrackPoint(latitude: 0, longitude: longitude, timestamp: date),
                                          accuracy: 3, speed: speed, received: date))
        }
        let live = try XCTUnwrap(recorder.active)
        let breakdown = try XCTUnwrap(live.dynamicBreakdown)
        XCTAssertEqual(breakdown.baselineLitres + breakdown.accelerationLitres
                       + breakdown.highSpeedLitres + breakdown.towingLitres,
                       try XCTUnwrap(live.dynamicMovingLitres), accuracy: 1e-10)
        XCTAssertEqual(breakdown.towingLitres, 0)
        XCTAssertGreaterThan(breakdown.accelerationLitres, 0)
        XCTAssertEqual(try XCTUnwrap(JSONDecoder().decode(TripRecorder.self,
                       from: JSONEncoder().encode(recorder)).active?.dynamicBreakdown?.latest?.speedMPS),
                       try XCTUnwrap(breakdown.latest?.speedMPS))
        recorder.finish(at: start.addingTimeInterval(30))
        let trip = try XCTUnwrap(recorder.completed.first).trip()
        XCTAssertEqual(trip.fuelSource, "Automatic estimate")
        XCTAssertGreaterThan(try XCTUnwrap(trip.litres), 0)
        XCTAssertNotEqual(try XCTUnwrap(trip.litres), try XCTUnwrap(trip.km) * 8 / 100)
        XCTAssertEqual(try JSONDecoder().decode(Trip.self, from: JSONEncoder().encode(trip)), trip)

        var manual = Trip(vehicleID: car, start: start, end: start.addingTimeInterval(30),
                          average: 8, price: 2, originalKM: 5)
        manual.drivingCondition = .manualInput
        XCTAssertNil(manual.litres)
        XCTAssertNil(manual.cost)
        manual.enteredLitres = 0.6
        XCTAssertEqual(manual.cost, 1.2)
    }
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    private func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

    func testOnlyExplicitStartAndStopChangeTheRecording() throws {
        let car = UUID()
        var engine = TripRecorder()
        let point = TrackPoint(latitude: -37, longitude: 144, timestamp: start)
        engine.ingest(point, accuracy: 3, speed: 20, received: start)
        engine.reconnected()
        engine.fuelRate(6, at: start)
        engine.disconnected(at: at(10))
        XCTAssertNil(engine.active)
        XCTAssertTrue(engine.completed.isEmpty)

        engine.useNext(car)
        let id = engine.start(at: at(20))
        XCTAssertEqual(engine.start(at: at(25), chosen: UUID()), id)
        engine.disconnected(at: at(40))
        engine.reconnected()
        var restored = try JSONDecoder().decode(TripRecorder.self, from: JSONEncoder().encode(engine))
        restored.recover()
        XCTAssertEqual(restored.active?.id, id)
        XCTAssertTrue(restored.completed.isEmpty)
        restored.finish(at: at(7200))
        restored.finish(at: at(7210))
        restored.fuelRate(10, at: at(7220))
        XCTAssertNil(restored.active)
        XCTAssertEqual(restored.completed.count, 1)
        XCTAssertEqual(restored.completed.first?.endedAt, at(7200))
        XCTAssertNotEqual(restored.start(at: at(7300)), id)
        XCTAssertEqual(restored.active?.vehicleID, car)
    }

    func testPersistedDrivingVehicleAndUnassignedManualStart() throws {
        let first = UUID(), second = UUID()
        var engine = TripRecorder()
        engine.start(at: start)
        XCTAssertNil(engine.active?.vehicleID)
        engine.useNext(first)
        XCTAssertNil(engine.active?.vehicleID)
        engine.finish(at: at(20))
        XCTAssertTrue(try XCTUnwrap(engine.completed.first).needsReview)

        engine.start(at: at(30))
        XCTAssertEqual(engine.active?.vehicleID, first)
        engine.useNext(second)
        XCTAssertEqual(engine.active?.vehicleID, first)
        engine.finish(at: at(40))
        engine.start(at: at(50))
        XCTAssertEqual(engine.active?.vehicleID, second)
        XCTAssertEqual(engine.nextVehicleID, second)
    }

    func testRealIdlingFuelAndZeroDistance() throws {
        var engine = TripRecorder()
        engine.start(at: start)
        for i in 0...6 {
            let date = at(Double(i) * 10)
            engine.ingest(TrackPoint(latitude: -37, longitude: 144, timestamp: date), accuracy: 3, speed: 0, received: date)
            engine.fuelRate(3.6, at: date)
        }
        engine.finish(at: at(60))
        let result = try XCTUnwrap(engine.completed.first)
        XCTAssertEqual(result.kilometres, 0)
        XCTAssertEqual(try XCTUnwrap(result.vehicleLitres), 0.06, accuracy: 1e-10)
        XCTAssertTrue(result.fuelComplete)
    }

    func testRevokedLocationExcludesTheMissingSegmentAndKeepsVehicleFuel() throws {
        var engine = TripRecorder()
        engine.storeRoute = true
        let car = UUID()
        let id = engine.start(at: start, chosen: car)
        func fix(_ seconds: Double, _ longitude: Double) {
            engine.ingest(TrackPoint(latitude: 0, longitude: longitude, timestamp: at(seconds)),
                          accuracy: 3, speed: 11, received: at(seconds))
        }
        fix(0, 144)
        engine.fuelRate(3.6, at: start)
        fix(10, 144.001)
        engine.fuelRate(3.6, at: at(10))
        let firstLeg = try XCTUnwrap(engine.active?.measuredKM)
        XCTAssertGreaterThan(firstLeg, 0.1)

        engine.lostLocation()
        engine.fuelRate(3.6, at: at(20))
        // A twenty-second gap is short enough that ordinary GPS filtering would
        // otherwise count the 1.1 km jump. The first recovered fix starts a new leg.
        fix(30, 144.011)
        engine.fuelRate(3.6, at: at(30))
        XCTAssertEqual(try XCTUnwrap(engine.active?.measuredKM), firstLeg, accuracy: 1e-9)
        fix(40, 144.012)
        engine.fuelRate(3.6, at: at(40))
        engine.finish(at: at(40))

        let saved = try XCTUnwrap(engine.completed.first)
        XCTAssertEqual(saved.id, id)
        XCTAssertEqual(saved.vehicleID, car)
        XCTAssertEqual(try XCTUnwrap(saved.kilometres), 2 * firstLeg, accuracy: 1e-8)
        XCTAssertTrue(saved.distanceGap)
        XCTAssertTrue(saved.needsReview)
        XCTAssertEqual(saved.route.filter { $0.beginsSegment == true }.map(\.timestamp), [at(0), at(30)])
        XCTAssertTrue(saved.fuelComplete)
        XCTAssertEqual(try XCTUnwrap(saved.vehicleLitres), 0.04, accuracy: 1e-10)
    }

    func testNoGPSOrSensorRemainsUnknown() throws {
        var engine = TripRecorder()
        engine.start(at: start)
        engine.finish(at: at(90))
        let result = try XCTUnwrap(engine.completed.first)
        XCTAssertNil(result.kilometres)
        XCTAssertNil(result.vehicleLitres)
    }

    func testBuiltInReplayFuelCoverage() throws {
        var engine = TripRecorder()
        let car = UUID()
        for trace in DriveTrace.allCases { trace.replay(into: &engine, vehicleID: car, ending: at(120)) }
        let good = engine.completed[0], unsupported = engine.completed[1], interrupted = engine.completed[2]
        XCTAssertTrue(good.fuelComplete)
        XCTAssertEqual(try XCTUnwrap(good.vehicleLitres), 0.36, accuracy: 1e-10)
        XCTAssertNil(unsupported.vehicleLitres)
        XCTAssertGreaterThan(try XCTUnwrap(interrupted.vehicleLitres), 0)
        XCTAssertLessThan(try XCTUnwrap(interrupted.vehicleLitres), 0.36)
        XCTAssertLessThan(interrupted.vehicleCoveredKm, try XCTUnwrap(interrupted.kilometres))
        XCTAssertTrue(interrupted.hasGap)
        XCTAssertFalse(interrupted.fuelComplete)
        XCTAssertFalse(interrupted.distanceGap)
    }

    func testParkedDisconnectAtLastValidSampleKeepsCompleteVehicleFuel() throws {
        var engine = TripRecorder()
        engine.start(at: start)
        for second in 0...10 {
            engine.fuelRate(3.6, at: at(Double(second)))
            engine.fuelCounter(100.0 + Double(second) * 0.001, resolution: 0.0001, at: at(Double(second)))
        }
        engine.disconnected(at: at(11))
        XCTAssertNotNil(engine.active)
        engine.finish(at: at(11))
        let result = try XCTUnwrap(engine.completed.first)
        XCTAssertEqual(result.fuelMethod, "Vehicle fuel counter")
        XCTAssertTrue(result.fuelComplete)
        XCTAssertEqual(try XCTUnwrap(result.vehicleLitres), 0.01, accuracy: 1e-10)
    }

    func testUnannouncedGapAndStaleSample() throws {
        var engine = TripRecorder()
        engine.start(at: start)
        engine.fuelRate(3.6, at: start)
        engine.fuelRate(3.6, at: at(10))
        engine.fuelRate(250, at: at(5))
        engine.fuelRate(3.6, at: at(90))
        engine.fuelRate(3.6, at: at(100))
        engine.finish(at: at(100))
        let result = try XCTUnwrap(engine.completed.first)
        XCTAssertFalse(result.fuelComplete)
        XCTAssertEqual(try XCTUnwrap(result.vehicleLitres), 0.02, accuracy: 1e-10)
    }

    func testValidPreciseCounterBeatsRateButResetAndPoorResolutionFallBack() throws {
        for mode in 0...2 {
            var engine = TripRecorder()
            engine.start(at: start)
            for i in 0...5 {
                let date = at(Double(i) * 10)
                let raw = (mode == 1 && i >= 3 ? 0.0 : 200.0) + Double(i) * 0.01
                engine.fuelCounter(raw, resolution: mode == 2 ? 0.1 : 0.001, at: date)
                engine.fuelRate(7.2, at: date)
            }
            engine.finish(at: at(50))
            let result = try XCTUnwrap(engine.completed.first)
            XCTAssertEqual(try XCTUnwrap(result.vehicleLitres), mode == 0 ? 0.05 : 0.1, accuracy: 1e-10)
            XCTAssertEqual(result.fuelMethod, mode == 0 ? "Vehicle fuel counter" : "Engine fuel rate")
        }
    }

    func testInvalidFixesAndTrafficStopsKeepTheManualRecordingOpen() throws {
        var engine = TripRecorder()
        engine.storeRoute = true
        engine.start(at: start)
        func fix(_ seconds: Double, _ longitude: Double, accuracy: Double = 3, speed: Double = 12, delay: Double = 0) {
            engine.ingest(TrackPoint(latitude: -37, longitude: longitude, timestamp: at(seconds)), accuracy: accuracy,
                          speed: speed, received: at(seconds + delay))
        }
        fix(0, 144)
        fix(10, 144.001)
        let driven = try XCTUnwrap(engine.active?.kilometres)
        XCTAssertGreaterThan(driven, 0.08)
        fix(12, 145, accuracy: 250)
        fix(14, 145)
        fix(16, 145, delay: 40)
        fix(20, 144.001, speed: 0)
        fix(70, 144.001, speed: 0)
        XCTAssertNotNil(engine.active)
        XCTAssertTrue(engine.completed.isEmpty)
        engine.finish(at: at(72))
        let result = try XCTUnwrap(engine.completed.first)
        XCTAssertEqual(try XCTUnwrap(result.kilometres), driven, accuracy: 1e-10)
        XCTAssertEqual(result.endedAt, at(72))
        XCTAssertEqual(result.route.count, 2)
    }

    func testSlowParkingLotDriveKeepsMeasuredDistanceThroughTheStop() throws {
        var engine = TripRecorder()
        engine.start(at: start)
        func fix(_ seconds: Double, _ longitude: Double, speed: Double) {
            engine.ingest(TrackPoint(latitude: 0, longitude: longitude, timestamp: at(seconds)),
                          accuracy: 3, speed: speed, received: at(seconds))
        }
        // All movement is below 9 km/h. The final crawl is below 0.6 m/s.
        fix(0, 144, speed: 0)
        fix(5, 144.00002, speed: 0)
        XCTAssertEqual(engine.active?.measuredKM, 0, "Stationary fixes within their uncertainty overlap.")
        fix(15, 144.00012, speed: 1.1)
        fix(35, 144.00020, speed: 0.45)
        fix(55, 144.00028, speed: 0.45)
        engine.finish(at: at(56))
        let saved = try XCTUnwrap(engine.completed.first)
        XCTAssertEqual(try XCTUnwrap(saved.kilometres), 0.02891, accuracy: 0.0001)
        XCTAssertFalse(saved.distanceGap)
        XCTAssertFalse(saved.hasGap)
        XCTAssertNil(saved.vehicleLitres)
    }

    func testTotalsOnlyRecoveryAndQueuedCompletionAreDurable() throws {
        var engine = TripRecorder()
        let id = engine.start(at: start)
        engine.ingest(TrackPoint(latitude: -37.121, longitude: 144.123, timestamp: start), accuracy: 3,
                      speed: 12, received: start)
        let data = try JSONEncoder().encode(engine)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("longitude"))
        var relaunched = try JSONDecoder().decode(TripRecorder.self, from: data)
        relaunched.recover()
        XCTAssertEqual(relaunched.active?.id, id)
        XCTAssertTrue(try XCTUnwrap(relaunched.active).distanceIncomplete)
        relaunched.finish(at: at(40))
        var delivered = try JSONDecoder().decode(TripRecorder.self, from: JSONEncoder().encode(relaunched))
        XCTAssertEqual(delivered.completed.first?.id, id)
        delivered.acknowledge(id)
        XCTAssertTrue(delivered.completed.isEmpty)
    }

    func testLegacyAutomaticJournalRecoversAsAnOpenManualDrive() throws {
        var engine = TripRecorder()
        engine.storeRoute = true
        engine.start(at: start)
        engine.ingest(TrackPoint(latitude: 0, longitude: 10, timestamp: start), accuracy: 3,
                      speed: 12, received: start)
        XCTAssertEqual(engine.active?.route.count, 1)
        engine.storeRoute = false
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(engine)) as? [String: Any])
        var active = try XCTUnwrap(legacy["active"] as? [String: Any])
        active["autoStarted"] = true
        active["lastMoving"] = start.timeIntervalSinceReferenceDate
        active["pendingDisconnect"] = at(1).timeIntervalSinceReferenceDate
        legacy["active"] = active
        var resumed = try JSONDecoder().decode(TripRecorder.self, from: JSONSerialization.data(withJSONObject: legacy))
        resumed.recover()
        XCTAssertTrue(try XCTUnwrap(resumed.active).route.isEmpty)
        XCTAssertTrue(try XCTUnwrap(resumed.active).hasGap)
        XCTAssertTrue(resumed.completed.isEmpty)
        resumed.finish(at: at(7200))
        XCTAssertEqual(resumed.completed.first?.endedAt, at(7200))
    }
}
