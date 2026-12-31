import XCTest
@testable import FuelCore

final class TripTests: XCTestCase {
    func testAutomaticModeKeepsLegacySavedValue() throws {
        let savedMode = try JSONDecoder().decode(DrivingCondition.self, from: Data("\"Dynamic\"".utf8))
        XCTAssertEqual(savedMode, .dynamic)
        XCTAssertEqual(savedMode.title, "Automatic")
        XCTAssertEqual(DrivingCondition.dynamic.rawValue, "Dynamic")
    }

    func testFullTankAverageCalibratesDrivingRatesWithoutRewritingTrips() throws {
        var car = Vehicle(name: "Prado", average: 10)
        car.cityAverage = 12
        car.highwayAverage = 8
        let existing = Trip(vehicleID: car.id, start: .now, end: .now, average: 10,
                            price: 2, originalKM: 20)

        car.useMeasuredAverage(9)

        XCTAssertEqual(car.average, 9)
        XCTAssertEqual(try XCTUnwrap(car.cityAverage), 10.8, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(car.highwayAverage), 7.2, accuracy: 0.0001)
        XCTAssertEqual(existing.litres, 2)
        car.useMeasuredAverage(.nan)
        XCTAssertEqual(car.average, 9)
    }

    func testDynamicSourceRequiresDrivingPatternData() {
        var recorded = trip
        recorded.drivingCondition = .dynamic
        XCTAssertEqual(recorded.fuelSource, "Estimated")
        recorded.dynamicMovingLitres = 1.7
        recorded.dynamicCoveredKM = 24
        XCTAssertEqual(recorded.fuelSource, "Automatic estimate")
    }

    func testTowingPresetsStayWithinVehicleRatingAndSurviveTripSave() throws {
        let prado = VehiclePresetDefaults.forPreset(VehiclePresetRegistry.prado250).makeVehicle(for: VehiclePresetRegistry.prado250)
        XCTAssertEqual(prado.ratedTowCapacityKG, 3_500)
        for capacity in [750.0, 1_500, 3_500] {
            let weights = TowWeightPreset.allCases.map { $0.kilograms(for: capacity) }
            XCTAssertEqual(weights.count, 3)
            XCTAssertTrue(weights.allSatisfy { $0 > 0 && $0 <= capacity })
            XCTAssertEqual(weights, weights.sorted())
        }
        var trip = self.trip
        trip.drivingCondition = .towing
        trip.towWeightKG = TowWeightPreset.heavy.kilograms(for: 3_500)
        trip.dynamicMovingLitres = 2.4
        trip.dynamicCoveredKM = 24
        let restored = try JSONDecoder().decode(Trip.self, from: JSONEncoder().encode(trip))
        XCTAssertEqual(restored.towWeightKG, 2_975)
        XCTAssertEqual(restored.fuelSource, "Towing estimate")
        var fallback = self.trip
        fallback.drivingCondition = .towing
        fallback.towWeightKG = 1_500
        fallback.fuelTypeAtRecording = "Diesel"
        XCTAssertGreaterThan(try XCTUnwrap(fallback.litres), try XCTUnwrap(self.trip.litres))
        XCTAssertEqual(fallback.fuelSource, "Towing estimate")
    }

    func testDrivingConditionUsesVehicleRatesAndSurvivesSavedTrip() throws {
        var car = Vehicle(name: "Prado", average: 8)
        car.cityAverage = 10.2
        car.highwayAverage = 6.8
        let date = Date()
        XCTAssertEqual(car.average(for: .city, at: date), 10.2)
        XCTAssertEqual(car.average(for: .highway, at: date), 6.8)
        var trip = Trip(vehicleID: car.id, start: date, end: date, average: car.average(for: .city, at: date),
                        price: 2, originalKM: 10)
        trip.drivingCondition = .city
        let restored = try JSONDecoder().decode(Trip.self, from: JSONEncoder().encode(trip))
        XCTAssertEqual(restored.drivingCondition, .city)
        XCTAssertEqual(restored.litres, 1.02)
        car.cityAverage = nil
        XCTAssertEqual(car.average(for: .city, at: date), 8)
        XCTAssertEqual(restored.litres, 1.02)
    }
    var trip: Trip { Trip(vehicleID: UUID(), start: Date(), end: Date(), average: 9, price: 195 / 100, originalKM: 24) }
    func testCorrectionsAndUndo() throws {
        var t = trip
        XCTAssertEqual(try XCTUnwrap(t.litres), 2.16, accuracy: 0.0001)
        XCTAssertEqual(FuelFormat.money(try XCTUnwrap(t.cost)), "A$4.21")
        t.manualLitres = 2.4; t.manualKM = 24.1
        XCTAssertEqual(FuelFormat.money(try XCTUnwrap(t.cost)), "A$4.68")
        XCTAssertEqual(try XCTUnwrap(t.efficiency), 9.96, accuracy: 0.01)
        t.manualKM = nil; XCTAssertEqual(t.litres, 2.4)
        t.manualLitres = nil; XCTAssertEqual(t.litres, 2.16)
        t.manualKM = 30; XCTAssertEqual(t.litres, 2.7)
    }
    func testMeasuredAndMixed() {
        var t = trip
        t.vehicleLitres = 1; t.coveredKM = 10; t.fuelComplete = true; t.manualKM = 20
        XCTAssertEqual(t.litres, 1); t.fuelComplete = false; XCTAssertEqual(t.litres, 1.9)
        t.manualKM = 2; XCTAssertNil(t.litres); XCTAssertTrue(t.partial)
        t.manualKM = 0; t.fuelComplete = true
        XCTAssertEqual(t.cost, 1.95); XCTAssertNil(t.efficiency)
        t.price = nil; XCTAssertNil(t.cost)
        t.price = 0; XCTAssertEqual(t.cost, 0)
    }
    func testReassignmentQuarantinesSensorDataAndPreservesOverrides() {
        var t = trip
        t.vehicleLitres = 4; t.fuelComplete = true; t.manualKM = 10
        let old = t.vehicleID
        t.reassign(to: Vehicle(name: "Hatch", average: 6), price: 2)
        XCTAssertEqual(t.readingVehicleID, old); XCTAssertEqual(t.vehicleLitres, 4)
        XCTAssertEqual(t.litres, 0.6); XCTAssertEqual(t.cost, 1.2)
        t.manualLitres = 2; t.reassign(to: Vehicle(name: "Third"), price: nil)
        XCTAssertEqual(t.litres, 2); XCTAssertNil(t.cost)
    }
    func testUnknownAndOriginalManualZeroSurviveSerialization() throws {
        var t = trip; t.originalKM = nil; XCTAssertNil(t.litres)
        t.enteredLitres = 0; t.manualLitres = 2
        t = try JSONDecoder().decode(Trip.self, from: JSONEncoder().encode(t))
        t.manualLitres = nil; XCTAssertEqual(t.cost, 0); XCTAssertNil(t.km)
    }
}
