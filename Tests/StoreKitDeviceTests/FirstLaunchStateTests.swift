import XCTest
import FuelCore
@testable import FuelTrax

@MainActor
final class FirstLaunchStateTests: XCTestCase {
    func testExistingGarageBypassesSetupWithoutChangingItsAccessOrData() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = "FuelTrax.migration." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let store = GarageStore(demo: false, directory: directory)
        let car = Vehicle(name: "Existing car", average: 9)
        let trip = Trip(vehicleID: car.id, start: .now, end: .now, average: 9, price: 1.95, originalKM: 24)
        XCTAssertTrue(store.save(car))
        XCTAssertTrue(store.save(trip))
        let reopened = GarageStore(demo: false, directory: directory)
        let state = OnboardingState(garage: reopened, recoveringDrive: false, defaults: defaults)
        XCTAssertEqual(state.step, .complete)
        state.finish { XCTFail("Existing garage must not grant a trial") }
        XCTAssertEqual(reopened.trips, [trip])
        XCTAssertEqual(reopened.vehicles.map(\.id), [car.id])
    }

    func testInProgressGarageWinsOverExistingCarsAndPriceWritesAreIdempotent() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = "FuelTrax.resume." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { try? FileManager.default.removeItem(at: directory); defaults.removePersistentDomain(forName: suite) }
        let store = GarageStore(demo: false, directory: directory)
        let state = OnboardingState(garage: store, recoveringDrive: false, defaults: defaults)
        XCTAssertEqual(state.step, .ignition)
        state.go(to: .cars)
        let car = Vehicle(name: "Prado", average: 7.6)
        let other = Vehicle(name: "Hatch", average: 6)
        XCTAssertTrue(store.save(car))
        XCTAssertTrue(store.save(other))
        state.go(to: .price)
        state.priceDrafts[car.id.uuidString] = "195"
        let resumed = OnboardingState(garage: store, recoveringDrive: false, defaults: defaults)
        XCTAssertEqual(resumed.step, .price)
        XCTAssertEqual(resumed.priceDrafts[car.id.uuidString], "195")
        let now = Date()
        XCTAssertTrue(store.saveOnboardingPrices([car.id: 195], at: now))
        XCTAssertTrue(store.saveOnboardingPrices([car.id: 195], at: now.addingTimeInterval(1)))
        XCTAssertEqual(store.fills.count, 1)
        XCTAssertEqual(store.price(for: car.id, at: now), 1.95)
        XCTAssertNil(store.price(for: other.id, at: now))
        resumed.beginTour(skippingPrice: false)
        resumed.selectTourStop(1)
        let tour = OnboardingState(garage: store, recoveringDrive: false, defaults: defaults)
        XCTAssertEqual(tour.tourStop, 1)
        tour.go(to: .pro)
        var grants = 0
        tour.finish { grants += 1 }
        tour.finish { grants += 1 }
        XCTAssertEqual(grants, 1)
        XCTAssertEqual(OnboardingState(garage: store, recoveringDrive: false, defaults: defaults).step, .complete)
        XCTAssertTrue(store.trips.isEmpty)
    }
}
