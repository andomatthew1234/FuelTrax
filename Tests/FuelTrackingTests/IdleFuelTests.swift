import Foundation
import XCTest
import FuelCore
@testable import FuelTracking

final class IdleFuelTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

    private func recorder(fuel: String = "Petrol", average: Double? = 8, hybrid: Bool = false) -> TripRecorder {
        var recorder = TripRecorder()
        recorder.start(at: start, chosen: UUID(), context: .init(fuelType: fuel, average: average, price: 2, isHybrid: hybrid))
        return recorder
    }

    private func fix(_ recorder: inout TripRecorder, _ seconds: Double, metres: Double = 0, speed: Double = 0) {
        let date = at(seconds)
        let point = TrackPoint(latitude: 0, longitude: metres / 6_371_000 * 180 / .pi, timestamp: date)
        XCTAssertTrue(recorder.ingest(point, accuracy: 3, speed: speed, received: date))
    }

    func testHourOfJitteringTrafficStopsUsesFuelWithoutDistanceOrRequiredDrivingAverage() throws {
        var recorder = recorder(fuel: "Diesel", average: nil)
        for second in stride(from: 0, through: 3600, by: 10) {
            fix(&recorder, Double(second), metres: second.isMultiple(of: 20) ? 0 : 3.5, speed: 0.1)
        }
        let active = try XCTUnwrap(recorder.active)
        let trip = active.trip(at: at(3600))
        XCTAssertEqual(trip.km, 0)
        XCTAssertNil(trip.efficiency)
        XCTAssertEqual(trip.litres, 0.64)
        XCTAssertEqual(trip.cost, 1.28)
        XCTAssertEqual(trip.idleFuel?.estimatedSeconds, 3600)
        XCTAssertEqual(trip.fuelSource, "Estimated")
        XCTAssertTrue(active.isEstimatingIdle(at: at(3602)))
        XCTAssertEqual(try XCTUnwrap(active.trip(at: at(3602)).litres), 3602 * 0.64 / 3600, accuracy: 1e-10)
        var resumed = try JSONDecoder().decode(TripRecorder.self, from: JSONEncoder().encode(recorder))
        resumed.finish(at: at(3600))
        XCTAssertEqual(resumed.completed.first?.trip(), trip)
        resumed.finish(at: at(7200))
        XCTAssertEqual(resumed.completed.count, 1)
        XCTAssertFalse(resumed.engineRPM(900, at: at(7201)))
    }

    func testOnlyObservedStopsAddToDistanceEstimate() throws {
        var recorder = recorder()
        fix(&recorder, 0, speed: 10)
        fix(&recorder, 10, metres: 100, speed: 10)
        fix(&recorder, 20, metres: 200)
        fix(&recorder, 60, metres: 201)
        fix(&recorder, 70, metres: 300, speed: 10)
        fix(&recorder, 80, metres: 305, speed: 0.5)
        fix(&recorder, 90, metres: 310, speed: 0.5)
        let live = try XCTUnwrap(recorder.active).trip(at: at(90))
        XCTAssertEqual(live.idleFuel?.estimatedSeconds, 50)
        XCTAssertEqual(try XCTUnwrap(live.litres), try XCTUnwrap(live.km) * 8 / 100 + 50 * 0.87 / 3600, accuracy: 1e-10)
        recorder.finish(at: at(90))
        XCTAssertEqual(recorder.completed.first?.trip(), live)
    }

    func testDisplacedZeroSpeedFixesDoNotChargeBothTravelAndIdling() throws {
        var recorder = recorder()
        fix(&recorder, 0)
        fix(&recorder, 10, metres: 100)
        fix(&recorder, 20, metres: 200)
        let driving = try XCTUnwrap(recorder.active).trip(at: at(20))
        XCTAssertEqual(try XCTUnwrap(driving.km), 0.2, accuracy: 1e-10)
        XCTAssertNil(driving.estimatedIdleLitres)
        fix(&recorder, 30, metres: 201)
        XCTAssertEqual(recorder.active?.trip(at: at(30)).idleFuel?.estimatedSeconds, 10)
    }

    func testPoorSpeedAndNoGPSSignalDoNotTurnRecordingTimeIntoIdleTime() throws {
        var recorder = recorder()
        XCTAssertNil(recorder.active?.trip(at: at(900)).litres)
        fix(&recorder, 10, speed: -1)
        fix(&recorder, 20, metres: 1, speed: -1)
        fix(&recorder, 30, metres: 80, speed: -1)
        fix(&recorder, 40, metres: 80, speed: 0)
        fix(&recorder, 50, metres: 80, speed: 0)
        recorder.lostLocation()
        fix(&recorder, 500, metres: 80)
        fix(&recorder, 510, metres: 80)
        recorder.finish(at: at(1800))
        let trip = try XCTUnwrap(recorder.completed.first).trip()
        XCTAssertEqual(trip.idleFuel?.estimatedSeconds, 115) // The final silent interval stops at the 75-second boundary.
        XCTAssertTrue(trip.hasGap)
        XCTAssertFalse(try JSONEncoder().encode(recorder).isEmpty)
    }

    func testStopProjectsBetweenSparseFixesAndFreezesWhenLocationIsDisabledOrMovementResumes() throws {
        var recorder = recorder()
        fix(&recorder, 0)
        let open = try XCTUnwrap(recorder.active)
        XCTAssertEqual(try XCTUnwrap(open.trip(at: at(30)).litres), 0.87 / 120, accuracy: 1e-10)
        XCTAssertTrue(open.isEstimatingIdle(at: at(30)))
        XCTAssertFalse(open.isEstimatingIdle(at: at(80)))
        XCTAssertEqual(open.trip(at: at(800)).idleFuel?.estimatedSeconds, 75)
        fix(&recorder, 30, metres: 80, speed: 10)
        XCTAssertEqual(recorder.active?.trip(at: at(35)).idleFuel?.estimatedSeconds, 30)
        fix(&recorder, 40, metres: 100)
        recorder.lostLocation(at: at(55))
        let delayed = TrackPoint(latitude: 0, longitude: 0, timestamp: at(52))
        XCTAssertFalse(recorder.ingest(delayed, accuracy: 3, speed: 0, received: at(56)))
        XCTAssertEqual(recorder.active?.trip(at: at(300)).idleFuel?.estimatedSeconds, 45)
        XCTAssertEqual(recorder.active?.isEstimatingIdle(at: at(60)), false)
        fix(&recorder, 400, metres: 1000)
        fix(&recorder, 405, metres: 1000)
        recorder.finish(at: at(405))
        XCTAssertEqual(recorder.completed.first?.trip().idleFuel?.estimatedSeconds, 50)
    }

    func testEachFuelSensorOverridesExactlyItsOwnIntervalsRegardlessOfGPSDeliveryOrder() throws {
        for useCounter in [false, true] {
            var recorder = recorder(average: nil)
            for s in [0, 10, 20, 40, 50, 60] {
                if useCounter {
                    recorder.fuelCounter(5 + Double(s) / 1_000, resolution: 0.0001, at: at(Double(s)))
                } else {
                    recorder.fuelRate(3.6, at: at(Double(s)))
                }
            }
            // Core Location batches can arrive after the adapter readings.
            for s in [0, 12, 24, 36, 48, 60] { fix(&recorder, Double(s)) }
            recorder.finish(at: at(60))
            let trip = try XCTUnwrap(recorder.completed.first).trip()
            XCTAssertEqual(trip.fuelSource, "Partly estimated")
            XCTAssertEqual(trip.idleFuel?.estimatedSeconds, 20)
            XCTAssertEqual(try XCTUnwrap(trip.litres), 0.04 + 20 * 0.87 / 3600, accuracy: 1e-10)
        }

        var full = recorder()
        for s in 0...10 {
            fix(&full, Double(s))
            full.fuelRate(0, at: at(Double(s)))
        }
        full.finish(at: at(10))
        let trip = try XCTUnwrap(full.completed.first).trip()
        XCTAssertEqual(trip.litres, 0)
        XCTAssertEqual(trip.idleFuel?.estimatedSeconds, 0)
        XCTAssertNil(trip.estimatedIdleLitres)
        XCTAssertEqual(trip.fuelSource, "Vehicle")
    }

    func testStationaryPartialSensorChoosesTheLongerMeasurement() throws {
        var recorder = recorder()
        for s in stride(from: 0, through: 50, by: 10) { fix(&recorder, Double(s)) }
        for s in stride(from: 0, through: 30, by: 10) {
            recorder.fuelCounter(10 + Double(s) / 1000, resolution: 0.0001, at: at(Double(s)))
        }
        recorder.fuelRate(7.2, at: at(10))
        recorder.fuelRate(7.2, at: at(20))
        recorder.finish(at: at(50))
        let trip = try XCTUnwrap(recorder.completed.first).trip()
        XCTAssertEqual(trip.fuelMethod, "Vehicle fuel counter")
        XCTAssertEqual(trip.idleFuel?.estimatedSeconds, 20)
        XCTAssertEqual(try XCTUnwrap(trip.litres), 0.03 + 20 * 0.87 / 3600, accuracy: 1e-10)
    }

    func testRPMStopsFallbackWhenEngineIsOffAndConfirmsHybridEngineOperation() throws {
        for hybrid in [false, true] {
            var recorder = recorder(hybrid: hybrid)
            for second in stride(from: 0, through: 60, by: 5) { fix(&recorder, Double(second)) }
            for second in [0, 10] { XCTAssertTrue(recorder.engineRPM(0, at: at(Double(second)))) }
            XCTAssertTrue(recorder.engineRPM(800, at: at(20)))
            XCTAssertFalse(recorder.engineRPM(0, at: at(19)))
            XCTAssertTrue(recorder.engineRPM(800, at: at(30)))
            recorder.disconnected(at: at(33))
            // 0–20 engine off, 20–33 running, 33–60 engine state unknown.
            let trip = try XCTUnwrap(recorder.active).trip(at: at(60))
            XCTAssertEqual(trip.idleFuel?.estimatedSeconds, hybrid ? 13 : 40)
        }

        var hybrid = recorder(fuel: "Petrol hybrid")
        fix(&hybrid, 0)
        fix(&hybrid, 50)
        hybrid.engineRPM(900, at: start)
        let trip = try XCTUnwrap(hybrid.active).trip(at: at(50))
        XCTAssertEqual(trip.idleFuel?.estimatedSeconds, 12, "One positive RPM reading cannot stay fresh indefinitely.")
    }

    func testLegacyJournalRestoresHybridMetadataWithoutChangingOriginalInputs() throws {
        for fuel in ["Petrol", "Petrol hybrid"] {
            var recorder = recorder(fuel: fuel)
            fix(&recorder, 0)
            fix(&recorder, 60)
            var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(recorder)) as? [String: Any])
            var active = try XCTUnwrap(json["active"] as? [String: Any])
            var context = try XCTUnwrap(active["context"] as? [String: Any])
            context.removeValue(forKey: "isHybrid")
            active["context"] = context
            json["active"] = active
            var recovered = try JSONDecoder().decode(TripRecorder.self, from: JSONSerialization.data(withJSONObject: json))
            XCTAssertNil(recovered.active?.context?.isHybrid)
            if fuel == "Petrol" { recovered.restoreContextIfMissing(.init(average: 22, price: 3, isHybrid: true)) }
            recovered.restoreContextIfMissing(.init(average: 33, price: 4, isHybrid: false))
            XCTAssertNil(recovered.active?.trip(at: at(60)).estimatedIdleLitres)
            XCTAssertEqual(recovered.active?.trip(at: at(60)).average, 8)
            XCTAssertEqual(recovered.active?.trip(at: at(60)).price, 2)
        }
    }

    func testHistoricalReceiptsStayUnchangedAndOverridesAndReassignmentKeepTheirPrecedence() throws {
        var recorder = recorder(fuel: "Diesel")
        fix(&recorder, 0)
        fix(&recorder, 60)
        recorder.finish(at: at(60))
        var trip = try XCTUnwrap(recorder.completed.first).trip()
        let original = try XCTUnwrap(trip.vehicleID)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(trip)) as? [String: Any])
        json.removeValue(forKey: "idleFuel")
        let old = try JSONDecoder().decode(Trip.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(old.idleFuel)
        XCTAssertEqual(old.litres, 0)
        trip.manualLitres = 0
        XCTAssertEqual(trip.litres, 0)
        XCTAssertNil(trip.estimatedIdleLitres)
        trip.manualLitres = nil
        trip.reassign(to: Vehicle(name: "Hybrid", fuelType: "Petrol hybrid", average: 5), price: 2)
        XCTAssertNil(trip.estimatedIdleLitres)
        trip.reassign(to: Vehicle(id: original, name: "Original", fuelType: "Diesel", average: 8), price: 2)
        XCTAssertEqual(try XCTUnwrap(trip.estimatedIdleLitres), 0.64 / 60, accuracy: 1e-10)
    }
}
