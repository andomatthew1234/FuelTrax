import Combine
import FuelCore
import FuelIntegrations
import UIKit
import XCTest
@testable import FuelTrax

@MainActor
final class OnboardingTrialAccessTests: XCTestCase {
    func testFinishingOnceUnlocksOnlyTheRealGarageAndPreservesHistoryAtExpiry() throws {
        let suite = "FuelTrax.onboarding-test." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let directory = URL.temporaryDirectory.appending(path: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        var now = Date(timeIntervalSince1970: 1_791_234_567)
        let garage = GarageStore(demo: false, directory: directory)
        let car = Vehicle(name: "Prado", average: 9)
        let fill = FillUp(vehicleID: car.id, date: now, litres: 35, centsPerLitre: 195)
        var trip = Trip(vehicleID: car.id, start: now, end: now, average: 9, price: 1.95, originalKM: 24)
        trip.manualLitres = 2.4
        XCTAssertTrue(garage.save(car, priceEntry: fill))
        XCTAssertTrue(garage.save(trip))
        let payments = PurchaseStore(startImmediately: false, defaults: defaults, now: { now })
        XCTAssertNil(payments.activeTrial)
        XCTAssertFalse(payments.owns(.profiles))
        payments.grantOnboardingTrial()
        let original = try XCTUnwrap(payments.activeTrial)
        let baseOffer = payments.offer(isDemo: false)
        XCTAssertEqual(baseOffer?.window, "v1–v6")
        for feature in ProFeature.allCases {
            XCTAssertTrue(payments.owns(feature))
            XCTAssertFalse(payments.owns(feature, isDemo: true))
        }

        now = original.expiration.addingTimeInterval(-10)
        let reopened = PurchaseStore(startImmediately: false, defaults: defaults, now: { now })
        reopened.grantOnboardingTrial()
        XCTAssertEqual(reopened.activeTrial, original)
        var profileAccess = [Bool]()
        let observation = reopened.accessUpdates(for: .profiles, isDemo: false).sink { profileAccess.append($0) }
        now = original.expiration
        reopened.refreshTrialAccess()
        withExtendedLifetime(observation) { XCTAssertEqual(profileAccess, [true, false]) }
        XCTAssertTrue(reopened.purchased.isEmpty)
        XCTAssertNil(reopened.activeTrial)
        reopened.grantOnboardingTrial()
        XCTAssertFalse(reopened.owns(.profiles))
        let expired = PurchaseStore(startImmediately: false, defaults: defaults, now: { now })
        XCTAssertFalse(expired.owns(.reports))
        XCTAssertEqual(expired.offer(isDemo: false), baseOffer)
        let history = GarageStore(demo: false, directory: directory)
        XCTAssertEqual(history.trips.first, trip)
        XCTAssertEqual(history.fills.first, fill)
        XCTAssertEqual(history.vehicles.first?.id, car.id)
    }

    func testOpenAppExpiresWithoutAnotherAction() async throws {
        let suite = "FuelTrax.trial-timer-test." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var now = Date(timeIntervalSince1970: 1_791_234_567)
        let store = PurchaseStore(startImmediately: false, defaults: defaults, now: { now })
        store.grantOnboardingTrial()
        let end = try XCTUnwrap(store.activeTrial?.expiration)
        now = end.addingTimeInterval(-0.1)
        store.refreshTrialAccess()
        let expired = expectation(description: "Active application publishes expired access")
        let observation = store.accessUpdates(for: .profiles, isDemo: false).dropFirst().sink { enabled in
            if !enabled { expired.fulfill() }
        }
        now = end
        await fulfillment(of: [expired], timeout: 3)
        withExtendedLifetime(observation) { XCTAssertNil(store.activeTrial) }
    }

    func testReturningFromBackgroundRechecksElapsedTime() async throws {
        let suite = "FuelTrax.trial-wake-test." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var now = Date(timeIntervalSince1970: 1_791_234_567)
        let store = PurchaseStore(startImmediately: false, defaults: defaults, now: { now })
        store.grantOnboardingTrial()
        let end = try XCTUnwrap(store.activeTrial?.expiration)
        let expired = expectation(description: "Returning to the app publishes expired access")
        let observation = store.accessUpdates(for: .profiles, isDemo: false).dropFirst().sink { enabled in
            if !enabled { expired.fulfill() }
        }
        now = end.addingTimeInterval(30)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        await fulfillment(of: [expired], timeout: 3)
        withExtendedLifetime(observation) { XCTAssertNil(store.activeTrial) }
    }
}
