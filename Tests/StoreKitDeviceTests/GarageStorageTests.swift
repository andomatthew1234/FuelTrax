import XCTest
import FuelCore
@testable import FuelTrax

@MainActor
final class GarageStorageTests: XCTestCase {
    func testLocalRelaunchHistoricalPriceAndDemoIsolation() throws {
        let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = GarageStore(demo: false, directory: dir)
        XCTAssertTrue(store.vehicles.isEmpty)
        let v = Vehicle(name: "Prado", average: 9), other = Vehicle(name: "Hatch", average: 6)
        XCTAssertTrue(store.save(v)); XCTAssertTrue(store.save(other))
        let time = Date()
        XCTAssertTrue(store.save(FillUp(vehicleID: v.id, date: time.addingTimeInterval(-300), centsPerLitre: 195)))
        XCTAssertTrue(store.save(FillUp(vehicleID: other.id, date: time.addingTimeInterval(-300), centsPerLitre: 160)))
        let trip = Trip(vehicleID: v.id, start: time, end: time, average: v.average, price: store.price(for: v.id, at: time), originalKM: 24)
        XCTAssertTrue(store.save(trip))
        XCTAssertTrue(store.save(FillUp(vehicleID: v.id, date: time.addingTimeInterval(100), centsPerLitre: 212)))
        let second = GarageStore(demo: false, directory: dir)
        XCTAssertNil(second.error)
        XCTAssertEqual(second.price(for: v.id, at: time.addingTimeInterval(200)), 2.12)
        XCTAssertEqual(second.price(for: other.id, at: time), 1.60)
        XCTAssertEqual(FuelFormat.money(try XCTUnwrap(second.trips.first?.cost)), "A$4.21")
        let demo = GarageStore(demo: true, directory: dir)
        XCTAssertEqual(demo.vehicles.count, 2); XCTAssertGreaterThan(demo.trips.count, 2)
        XCTAssertNil(demo.vehicle(v.id))
        var archived = v; archived.archived = true; XCTAssertTrue(second.save(archived))
        XCTAssertEqual(second.activeVehicles.count, 1); XCTAssertEqual(second.trips.first?.vehicleID, v.id)
    }
}

extension GarageStorageTests {
    func testContinuousDisplayRequestsPublishBeforeInputsStop() async throws {
        let runtime = FuelRuntime.shared
        await runtime.publish()
        let previous = DisplayBridge.shared.snapshot.updated
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(1))
        while clock.now < deadline, DisplayBridge.shared.snapshot.updated == previous {
            runtime.scheduleSnapshot()
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTAssertGreaterThan(DisplayBridge.shared.snapshot.updated, previous)
    }

    func testActiveDriveLinksAndDuplicateActionsStayInTheirGarage() async throws {
        let runtime = FuelRuntime.shared
        try XCTSkipIf(runtime.realTracker.active != nil || TrackingController.demo.active != nil, "A drive is already in progress.")
        let originalGarage = runtime.demo
        let realIDs = Set(runtime.real.trips.map(\.id))
        runtime.switchGarage(demo: true)
        defer { runtime.switchGarage(demo: originalGarage) }
        let before = Set(runtime.examples.trips.map(\.id))
        runtime.startFromToday()
        let id = try XCTUnwrap(runtime.tracker.active?.id)
        defer {
            if runtime.tracker.active?.id == id { runtime.tracker.end() }
            if let trip = runtime.examples.trips.first(where: { $0.id == id }) { runtime.examples.delete(trip) }
        }
        XCTAssertEqual(runtime.presentedDrive?.id, id)
        runtime.startFromToday()
        XCTAssertEqual(runtime.tracker.active?.id, id)
        runtime.presentedDrive = nil
        runtime.open(URL(string: "fueltrax://drive/\(id)?demo=0")!)
        runtime.open(URL(string: "fueltrax://drive/\(UUID())?demo=1")!)
        XCTAssertNil(runtime.presentedDrive)
        let url = try XCTUnwrap(URL(string: "fueltrax://drive/\(id)?demo=1"))
        runtime.open(url)
        XCTAssertEqual(runtime.presentedDrive?.id, id)
        runtime.stopFromDrivingMode(UUID())
        XCTAssertEqual(runtime.tracker.active?.id, id)
        runtime.stopFromDrivingMode(id)
        runtime.stopFromDrivingMode(id)
        await runtime.publish()
        XCTAssertNil(runtime.tracker.active)
        XCTAssertNil(runtime.presentedDrive)
        XCTAssertEqual(Set(runtime.examples.trips.map(\.id)).subtracting(before), [id])
        XCTAssertEqual(runtime.examples.trips.filter { $0.id == id }.count, 1)
        runtime.open(url)
        XCTAssertNil(runtime.presentedDrive)
        XCTAssertEqual(Set(runtime.real.trips.map(\.id)), realIDs)
    }
}
