import ActivityKit
import CarPlay
import FuelCore
import FuelIntegrations
import StoreKit
import StoreKitTest
import XCTest
@testable import FuelTrax

@MainActor
final class FuelStoreKitTests: XCTestCase {
    func testLocalPurchaseExtensionFreshEntitlementsAndRevocation() async throws {
        let configuration = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "FuelTrax", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: configuration)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.storefront = "AUS"
        session.clearTransactions()
        defer { session.clearTransactions() }
        let suite = "FuelTrax.storekit-test." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var now = Date()
        let store = PurchaseStore(startImmediately: false, defaults: defaults, now: { now })
        store.startListening()
        await store.refresh()
        store.grantOnboardingTrial()
        let trial = try XCTUnwrap(store.activeTrial)
        XCTAssertTrue(store.purchased.isEmpty)
        XCTAssertTrue(session.allTransactions().isEmpty)
        let base = try XCTUnwrap(store.offer(isDemo: false))
        XCTAssertEqual(base.window, "v1–v6")
        let product = try XCTUnwrap(store.products[base.id], store.message ?? "StoreKit failed to supply the local base product.")
        XCTAssertEqual(product.price, Decimal(string: "19.99"))
        XCTAssertEqual(product.priceFormatStyle.currencyCode, "AUD")
        await store.buy(base, isDemo: false)
        now = trial.expiration
        store.refreshTrialAccess()
        XCTAssertNil(store.activeTrial)
        XCTAssertTrue(store.owns(.reports))
        let pack = try XCTUnwrap(store.offer(isDemo: false))
        XCTAssertEqual(pack.window, "v7–v8")
        let extensionProduct = try XCTUnwrap(store.products[pack.id])
        XCTAssertEqual(extensionProduct.price, Decimal(string: "5.99"))
        XCTAssertEqual(extensionProduct.priceFormatStyle.currencyCode, "AUD")
        await store.buy(pack, isDemo: false)
        let clean = PurchaseStore(release: 9, startImmediately: false, defaults: defaults, now: { now })
        await clean.restore()
        XCTAssertEqual(clean.coverage(isDemo: false)?.last, 8)
        let refunded = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == base.id })
        try session.refundTransaction(identifier: refunded.identifier)
        for _ in 0..<20 {
            await clean.refresh()
            if !clean.owns(.reports) { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertFalse(clean.owns(.reports))

        session.clearTransactions()
        let lateBuyer = PurchaseStore(release: 4, startImmediately: false, defaults: defaults, now: { now })
        await lateBuyer.refresh()
        let lateOffer = try XCTUnwrap(lateBuyer.offer(isDemo: false))
        XCTAssertEqual(lateOffer.window, "v4–v9")
        await lateBuyer.buy(lateOffer, isDemo: false)
        XCTAssertEqual(lateBuyer.coverage(isDemo: false)?.last, 9)
        XCTAssertTrue(lateBuyer.owns(.reports))
        XCTAssertEqual(lateBuyer.offer(isDemo: false)?.first, 10)
    }

    func testActivationFromIntentAndEnd() async throws {
        let bridge = DisplayBridge.shared
        let runtime = FuelRuntime.shared
        let wasDemo = runtime.demo
        try XCTSkipIf(runtime.realTracker.active != nil || TrackingController.demo.active != nil, "A drive is already recording.")
        runtime.switchGarage(demo: true)
        let tracker = runtime.tracker
        let vehicle = try XCTUnwrap(runtime.store.vehicles.first)
        tracker.start(vehicleID: vehicle.id)
        let id = try XCTUnwrap(tracker.active?.id)
        defer {
            if tracker.active?.id == id { tracker.end() }
            if runtime.demo != wasDemo { runtime.switchGarage(demo: wasDemo) }
        }
        _ = try await ShowActiveTripIntent().perform()
        let snapshot = try XCTUnwrap(DisplaySnapshotFile.read())
        XCTAssertNil(bridge.snapshotError)
        XCTAssertTrue(snapshot.isDemo)
        XCTAssertEqual(snapshot.active?.id, id)
        XCTAssertEqual(snapshot.active?.vehicle, vehicle.name)
        XCTAssertEqual(snapshot.active?.startedAt, tracker.active?.startedAt)
        runtime.open(try XCTUnwrap(snapshot.active?.drivingURL(isDemo: false)))
        XCTAssertNil(runtime.presentedDrive)
        runtime.open(try XCTUnwrap(snapshot.active?.drivingURL(isDemo: true)))
        XCTAssertEqual(runtime.presentedDrive?.id, id)
        let template = FuelCarPlaySceneDelegate.template(for: snapshot)
        XCTAssertEqual(template.title, "FuelTrax")
        XCTAssertEqual(template.actions.map(\.title), ["Stop Driving"])
        XCTAssertEqual(template.items.first { $0.title == "Recording vehicle" }?.detail, vehicle.name)
        XCTAssertEqual(template.items.first { $0.title == "Last trip" }?.detail, snapshot.lastTrip ?? "No saved trips")
        let enabled = ActivityAuthorizationInfo().areActivitiesEnabled
        let hasActivity = Activity<DriveActivityAttributes>.activities.contains { $0.attributes.tripID == id }
        let outcome = bridge.activityStatus
        if hasActivity, let drive = snapshot.active {
            let orphan = try? Activity<DriveActivityAttributes>.request(
                attributes: DriveActivityAttributes(tripID: UUID(), isDemo: true),
                content: ActivityContent(state: .init(drive: drive), staleDate: nil), pushType: nil
            )
            _ = try await ShowActiveTripIntent().perform()
            let current = Activity<DriveActivityAttributes>.activities
            XCTAssertEqual(current.filter { $0.attributes.tripID == id && $0.attributes.isDemo }.count, 1)
            if let orphan { XCTAssertFalse(current.contains { $0.id == orphan.id }) }
        }
        _ = try await StopDisplayedDriveIntent(driveID: UUID(), isDemo: true).perform()
        XCTAssertEqual(tracker.active?.id, id)
        _ = try await StopDisplayedDriveIntent(driveID: id, isDemo: false).perform()
        XCTAssertEqual(tracker.active?.id, id)
        _ = try await StopDisplayedDriveIntent(driveID: id, isDemo: true).perform()
        _ = try await StopDisplayedDriveIntent(driveID: id, isDemo: true).perform()
        XCTAssertNil(tracker.active)
        XCTAssertEqual(runtime.store.trips.filter { $0.id == id }.count, 1)
        XCTAssertFalse(tracker.completed.contains { $0.id == id })
        let parked = try XCTUnwrap(DisplaySnapshotFile.read())
        XCTAssertNil(parked.active)
        XCTAssertEqual(FuelCarPlaySceneDelegate.template(for: parked).actions.map(\.title), ["Start Driving"])
        runtime.switchGarage(demo: wasDemo)
        await runtime.publish()
        if !enabled {
            XCTAssertFalse(hasActivity)
            XCTAssertTrue(outcome.contains("disabled"))
        } else if !hasActivity {
            throw XCTSkip("ActivityKit could not start an activity in the test host: \(outcome)")
        } else {
            XCTAssertFalse(Activity<DriveActivityAttributes>.activities.contains { $0.attributes.tripID == id })
        }
    }
}

extension FuelStoreKitTests {
    func testStartRecommendationSelectionDismissAndManualStart() async throws {
        let runtime = FuelRuntime.shared
        try XCTSkipIf(runtime.realTracker.active != nil || TrackingController.demo.active != nil)
        let original = runtime.demo
        runtime.switchGarage(demo: true)
        defer {
            if runtime.tracker.active != nil { runtime.tracker.end() }
            runtime.switchGarage(demo: original)
        }
        await runtime.clearStartRecommendations()
        try runtime.showStartRecommendation()
        let card = try XCTUnwrap(Activity<StartRecommendation>.activities.first)
        XCTAssertNil(runtime.tracker.active)
        try runtime.showStartRecommendation()
        XCTAssertEqual(Activity<StartRecommendation>.activities.count, 1)
        XCTAssertLessThanOrEqual(card.content.state.recent.count, 3)
        let session = card.attributes.session
        runtime.open(card.attributes.pickerURL)
        XCTAssertEqual(runtime.recommendationPicker, session)
        await runtime.useRecommendation(session, action: .cycle, vehicleID: card.content.state.selected?.id)
        await runtime.useRecommendation(session, action: .dismiss, vehicleID: nil)
        await runtime.useRecommendation(session, action: .play, vehicleID: nil)
        XCTAssertNil(runtime.tracker.active)
        try runtime.showStartRecommendation()
        let next = try XCTUnwrap(Activity<StartRecommendation>.activities.first { $0.attributes.session != session })
        let car = try XCTUnwrap(runtime.store.activeVehicles.last)
        await runtime.chooseRecommendationCar(car, session: next.attributes.session)
        await runtime.useRecommendation(next.attributes.session, action: .play, vehicleID: car.id)
        XCTAssertEqual(runtime.tracker.active?.vehicleID, car.id)
        XCTAssertEqual(DisplayBridge.shared.snapshot.active?.id, runtime.tracker.active?.id)
        XCTAssertNil(runtime.recommendation(next.attributes.session))
    }

    func testOptInCarPlayStartsLastDrivenCarInAutomaticOnce() async throws {
        let runtime = FuelRuntime.shared
        try XCTSkipIf(runtime.realTracker.active != nil || TrackingController.demo.active != nil)
        let original = runtime.demo
        runtime.switchGarage(demo: true)
        let key = runtime.carPlayAutoStartKey
        let old = UserDefaults.standard.object(forKey: key)
        defer {
            if runtime.tracker.active != nil { runtime.tracker.end() }
            UserDefaults.standard.set(old, forKey: key)
            runtime.switchGarage(demo: original)
        }
        let ids = Set(runtime.store.activeVehicles.map(\.id))
        let expected = try XCTUnwrap(runtime.store.trips.compactMap(\.vehicleID).first(where: ids.contains))
        runtime.selectTodayVehicle(runtime.store.activeVehicles.first { $0.id != expected }?.id)
        runtime.drivingCondition = .towing
        UserDefaults.standard.set(true, forKey: key)
        XCTAssertTrue(try runtime.carPlayConnected())
        let drive = try XCTUnwrap(runtime.tracker.active)
        XCTAssertEqual(drive.vehicleID, expected)
        XCTAssertEqual(drive.context?.drivingCondition, .dynamic)
        XCTAssertFalse(try runtime.carPlayConnected())
        XCTAssertEqual(runtime.tracker.active?.id, drive.id)
        runtime.tracker.end()
        await runtime.publish()
        UserDefaults.standard.set(false, forKey: key)
        XCTAssertFalse(try runtime.carPlayConnected())
        XCTAssertNil(runtime.tracker.active)
        await runtime.clearStartRecommendations()
    }

    func testSuggestedFillUsesOneReceiptAndKeepsRecording() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FUELTRAX_TEST_GARAGE"] != nil)
        let runtime = FuelRuntime.shared
        try XCTSkipIf(runtime.realTracker.active != nil || TrackingController.demo.active != nil)
        let wasDemo = runtime.demo
        runtime.switchGarage(demo: false)
        let car = Vehicle(name: "Fuel stop test")
        XCTAssertTrue(runtime.real.save(car))
        runtime.realTracker.start(vehicleID: car.id)
        let id = try XCTUnwrap(runtime.realTracker.active?.id)
        defer {
            runtime.realTracker.end()
            runtime.switchGarage(demo: wasDemo)
        }
        let stop = FuelStopSuggestion(id: UUID(), driveID: id, vehicleID: car.id, date: Date(), station: "Test station")
        runtime.offerFuelStop(stop)
        await runtime.publish()
        let drive = try XCTUnwrap(DisplayBridge.shared.snapshot.active)
        XCTAssertEqual(drive.fuelStopID, stop.id)
        let url = try XCTUnwrap(drive.fuelStopURL)
        runtime.open(url)
        XCTAssertEqual(runtime.fuelStopSheet?.vehicleID, car.id)
        XCTAssertFalse(runtime.saveFuelStop(stop, vehicleID: car.id, cents: 0, total: 80))
        XCTAssertTrue(runtime.saveFuelStop(stop, vehicleID: car.id, cents: 199.9, total: 80))
        XCTAssertFalse(runtime.saveFuelStop(stop, vehicleID: car.id, cents: 199.9, total: 80))
        let fill = try XCTUnwrap(runtime.real.fills.first { $0.id == stop.id })
        XCTAssertEqual(try XCTUnwrap(fill.litres), 40.02001, accuracy: 0.0001)
        XCTAssertEqual(fill.receiptTotal, 80)
        runtime.open(url)
        XCTAssertNil(runtime.fuelStopSheet)
        let second = FuelStopSuggestion(id: UUID(), driveID: id, vehicleID: car.id, date: Date(), station: "Next station")
        runtime.offerFuelStop(second)
        await runtime.publish()
        XCTAssertEqual(DisplayBridge.shared.snapshot.active?.lastPumpPrice, 199.9)
        _ = try await DismissFuelStopIntent(second.id).perform()
        XCTAssertNil(DisplayBridge.shared.snapshot.active?.fuelStopID)
        XCTAssertEqual(runtime.realTracker.active?.id, id)
    }

    func testConnectingAndDisconnectingCarPlayOnlyObservesTheManualRecording() async throws {
        let runtime = FuelRuntime.shared
        try XCTSkipIf(runtime.realTracker.active != nil || TrackingController.demo.active != nil, "A drive is already recording.")
        let wasDemo = runtime.demo
        runtime.switchGarage(demo: true)
        let scene = FuelCarPlaySceneDelegate()
        var manualID: UUID?
        defer {
            scene.disconnect()
            if let manualID, runtime.tracker.active?.id == manualID { runtime.tracker.end() }
            runtime.switchGarage(demo: wasDemo)
        }
        await runtime.publish()
        let originalCount = runtime.store.trips.count
        var displayed: CPInformationTemplate?
        scene.connect { displayed = $0 }
        await runtime.publish()
        XCTAssertEqual(displayed?.actions.map(\.title), ["Start Driving"])
        scene.disconnect()
        await runtime.publish()
        XCTAssertNil(runtime.tracker.active)
        XCTAssertEqual(runtime.store.trips.count, originalCount)

        runtime.startDriving()
        let id = try XCTUnwrap(runtime.tracker.active?.id)
        manualID = id
        await runtime.publish()
        scene.connect { displayed = $0 }
        await runtime.publish()
        XCTAssertEqual(displayed?.actions.map(\.title), ["Stop Driving"])
        XCTAssertEqual(runtime.tracker.active?.id, id)
        scene.disconnect()
        await runtime.publish()
        XCTAssertEqual(runtime.tracker.active?.id, id)
        XCTAssertEqual(runtime.store.trips.count, originalCount)

        runtime.tracker.end()
        await runtime.publish()
        XCTAssertEqual(runtime.store.trips.count, originalCount + 1)
        XCTAssertEqual(runtime.store.trips.filter { $0.id == id }.count, 1)
    }

    func testAppGroupWidgetSummaryAfterTripCorrections() async throws {
        let runtime = FuelRuntime.shared
        try XCTSkipIf(runtime.realTracker.active != nil, "A real drive is already recording.")
        let wasDemo = runtime.demo
        runtime.switchGarage(demo: true)
        let garage = runtime.store
        defer { runtime.switchGarage(demo: wasDemo) }
        let vehicles = garage.activeVehicles
        let target = try XCTUnwrap(vehicles.first)
        let other = try XCTUnwrap(vehicles.dropFirst().first)
        let now = Date()

        await runtime.publish()
        let before = try XCTUnwrap(DisplaySnapshotFile.read())
        let targetBefore = try XCTUnwrap(before.today(vehicleID: target.id, at: now))
        let otherBefore = try XCTUnwrap(before.today(vehicleID: other.id, at: now))
        let group = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "FuelTraxAppGroup") as? String)
        let container = try XCTUnwrap(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group))
        let snapshotURL = try XCTUnwrap(DisplaySnapshotFile.url)
        XCTAssertEqual(snapshotURL.deletingLastPathComponent().standardizedFileURL.path, container.standardizedFileURL.path)

        var trip = Trip(vehicleID: target.id, start: now, end: now, average: 9, price: 1.95,
                        originalKM: 24, route: [RoutePoint(latitude: -37.8, longitude: 144.9, date: now)])
        XCTAssertTrue(garage.save(trip))
        defer { garage.delete(trip) }
        await runtime.publish()
        let initial = try XCTUnwrap(DisplaySnapshotFile.read()?.today(vehicleID: target.id, at: now))
        XCTAssertEqual(initial.cost - targetBefore.cost, 4.212, accuracy: 0.000001)
        XCTAssertEqual(initial.tripCount, targetBefore.tripCount + 1)

        trip.manualLitres = 2.4
        trip.manualKM = 24.1
        XCTAssertTrue(garage.save(trip))
        await runtime.publish()
        XCTAssertNil(DisplayBridge.shared.snapshotError)
        let edited = try XCTUnwrap(DisplaySnapshotFile.read())
        let corrected = try XCTUnwrap(edited.today(vehicleID: target.id, at: now))
        XCTAssertEqual(corrected.cost - targetBefore.cost, 4.68, accuracy: 0.000001)
        XCTAssertEqual(corrected.km - targetBefore.km, 24.1, accuracy: 0.000001)
        XCTAssertEqual(edited.household.cost - before.household.cost, 4.68, accuracy: 0.000001)
        XCTAssertEqual(edited.today(vehicleID: other.id, at: now), otherBefore)
        let prado = try XCTUnwrap(vehicles.first { $0.appearance.preset != nil })
        var repainted = prado
        repainted.appearance.paintID = "eclipse-black"
        XCTAssertTrue(garage.save(repainted))
        defer { _ = garage.save(prado) }
        await runtime.publish()
        let newAppearance = try XCTUnwrap(DisplaySnapshotFile.read())
        XCTAssertEqual(newAppearance.vehicles.first { $0.id == prado.id }?.appearance, repainted.appearance)
        XCTAssertEqual(newAppearance.household, edited.household)
        XCTAssertEqual(newAppearance.vehicles.map(\.totals), edited.vehicles.map(\.totals))

        let payload = try String(contentsOf: snapshotURL, encoding: .utf8)
        XCTAssertFalse(payload.contains("latitude"))
        XCTAssertFalse(payload.contains("longitude"))
        XCTAssertFalse(payload.contains("route"))
    }

    func testCarPlayFuelStopRequiresDisconnectReconnectAndSupportsEnterLaterFlow() async throws {
        let runtime = FuelRuntime.shared
        try XCTSkipIf(runtime.realTracker.active != nil || TrackingController.demo.active != nil)
        let wasDemo = runtime.demo
        let previousDuration = runtime.approvedBannerDuration
        let previousFinder = runtime.stationFinder
        let previousPrices = runtime.stationPriceLookup
        let previousAlerts = DriveAlerts.shared.fuelStops
        runtime.switchGarage(demo: false)
        DriveAlerts.shared.fuelStops = true
        runtime.approvedBannerDuration = 0.65
        runtime.stationFinder = { _ in
            NearbyFuelStation(name: "BP Clifton Hill", latitude: -37.7880, longitude: 144.9990)
        }
        runtime.stationPriceLookup = { _, _, _, _, _ in
            [StationPumpPrices.Quote(id: "DSL", cents: 195.9, boardDate: "2026-12-14")]
        }

        let car = Vehicle(name: "Roadtrip Prado", fuelType: "Diesel", average: 8.9)
        XCTAssertTrue(runtime.real.save(car))
        _ = try await runtime.handleCarPlayConnected()
        XCTAssertTrue(runtime.isCarPlayConnected)

        runtime.realTracker.start(vehicleID: car.id)
        let active = try XCTUnwrap(runtime.realTracker.active)
        defer {
            if runtime.realTracker.active != nil { runtime.realTracker.end() }
            runtime.approvedBannerDuration = previousDuration
            runtime.stationFinder = previousFinder
            runtime.stationPriceLookup = previousPrices
            DriveAlerts.shared.fuelStops = previousAlerts
            runtime.switchGarage(demo: wasDemo)
        }

        let stoppedFix = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: -37.7880, longitude: 144.9990),
            altitude: 25, horizontalAccuracy: 5, verticalAccuracy: 5,
            course: 0, speed: 0, timestamp: Date()
        )
        runtime.observeAcceptedFixForFuelStop(active, fix: stoppedFix)
        // Still connected to CarPlay: should not prompt before disconnect + reconnect.
        XCTAssertNil(runtime.activeFuelStop)

        await runtime.carPlayDisconnected()
        XCTAssertFalse(runtime.isCarPlayConnected)
        XCTAssertNil(runtime.activeFuelStop)

        _ = try await runtime.handleCarPlayConnected()
        XCTAssertTrue(runtime.isCarPlayConnected)
        let suggested = try XCTUnwrap(runtime.activeFuelStop)
        XCTAssertEqual(suggested.station, "BP Clifton Hill")
        XCTAssertEqual(suggested.phase, .suggested)
        XCTAssertEqual(try XCTUnwrap(suggested.suggestedCentsPerLitre), 195.9, accuracy: 0.001)
        XCTAssertEqual(suggested.fuelType, "Diesel")

        let snapshotSuggested = try XCTUnwrap(DisplayBridge.shared.snapshot.active?.fuelStop)
        XCTAssertEqual(snapshotSuggested.phase, .suggested)
        XCTAssertEqual(snapshotSuggested.pricePerLitreLabel, "195.9 c/L")

        // Opening the green "Enter total price or L filled-up" link switches CarPlay to "Continue on iPhone".
        runtime.open(snapshotSuggested.enterURL)
        await runtime.publish()
        XCTAssertEqual(DisplayBridge.shared.snapshot.active?.fuelStop?.phase, .enteringOnPhone)

        // Approving for later switches to green "All good!" (.approved), then clears back to normal layout.
        _ = try await ApproveFuelStopLaterIntent(suggested.id).perform()
        XCTAssertEqual(DisplayBridge.shared.snapshot.active?.fuelStop?.phase, .approved)
        XCTAssertEqual(runtime.deferredFillUps.first?.id, suggested.id)

        try await Task.sleep(for: .milliseconds(900))
        XCTAssertNil(runtime.activeFuelStop)
        XCTAssertNil(DisplayBridge.shared.snapshot.active?.fuelStop)

        // Ending the trip queues the post-trip deferred prompt and upgrades the saved FillUp when completed.
        runtime.realTracker.end()
        await runtime.publish()
        let deferred = try XCTUnwrap(runtime.deferredFillUps.first { $0.id == suggested.id })
        XCTAssertTrue(runtime.saveDeferredFillUp(deferred, vehicleID: car.id, cents: 195.9, litres: 45.0, total: 88.16))
        XCTAssertFalse(runtime.deferredFillUps.contains { $0.id == suggested.id })
        let savedFill = try XCTUnwrap(runtime.real.fills.first { $0.id == suggested.id })
        XCTAssertEqual(try XCTUnwrap(savedFill.litres), 45.0, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(savedFill.receiptTotal), 88.16, accuracy: 0.001)
    }

    func testCarPlayFuelStopTwentyMinuteOneKilometreAndUnstoppedTripRules() async throws {
        let runtime = FuelRuntime.shared
        try XCTSkipIf(runtime.realTracker.active != nil || TrackingController.demo.active != nil)
        let wasDemo = runtime.demo
        let previousFinder = runtime.stationFinder
        let previousPrices = runtime.stationPriceLookup
        let previousLocationProvider = runtime.currentLocationProvider
        let previousAlerts = DriveAlerts.shared.fuelStops
        runtime.switchGarage(demo: false)
        DriveAlerts.shared.fuelStops = true

        let stationCoord = CLLocationCoordinate2D(latitude: -37.7880, longitude: 144.9990)
        runtime.stationFinder = { _ in
            NearbyFuelStation(name: "BP Clifton Hill", latitude: stationCoord.latitude, longitude: stationCoord.longitude)
        }
        runtime.stationPriceLookup = { _, _, _, _, _ in
            [StationPumpPrices.Quote(id: "DSL", cents: 196.9, boardDate: "2026-12-23")]
        }

        var simulatedLocation: CLLocation?
        runtime.currentLocationProvider = { simulatedLocation }

        let car = Vehicle(name: "Algorithm Test Prado", fuelType: "Diesel", average: 8.9)
        XCTAssertTrue(runtime.real.save(car))
        defer {
            if runtime.realTracker.active != nil { runtime.realTracker.end() }
            if let stop = runtime.activeFuelStop { runtime.dismissFuelStop(stop.id) }
            runtime.stationFinder = previousFinder
            runtime.stationPriceLookup = previousPrices
            runtime.currentLocationProvider = previousLocationProvider
            DriveAlerts.shared.fuelStops = previousAlerts
            runtime.switchGarage(demo: wasDemo)
        }

        let baseTime = Date()
        // ~750 m north of stationCoord (0.00675 deg latitude ≈ 750 m, well within 1 km)
        let withinOneKM = CLLocation(latitude: stationCoord.latitude + 0.00675, longitude: stationCoord.longitude)
        // ~1.45 km north of stationCoord (0.01305 deg latitude ≈ 1,450 m, outside 1 km)
        let outsideOneKM = CLLocation(latitude: stationCoord.latitude + 0.01305, longitude: stationCoord.longitude)

        // Start trip WITHOUT calling carPlayConnected() beforehand.
        runtime.isCarPlayConnected = false
        runtime.realTracker.start(vehicleID: car.id)
        XCTAssertNotNil(runtime.realTracker.active)

        // 1. Outside 1 km (> 1,000 m): disconnect + reconnect within 5 min -> MUST NOT trigger.
        simulatedLocation = outsideOneKM
        await runtime.carPlayDisconnected(at: baseTime)
        _ = try await runtime.handleCarPlayConnected(at: baseTime.addingTimeInterval(5 * 60))
        XCTAssertNil(runtime.activeFuelStop)

        // 2. Outside 10 minutes (11 min > 10 min): even within 1 km -> MUST NOT trigger.
        simulatedLocation = withinOneKM
        await runtime.carPlayDisconnected(at: baseTime)
        _ = try await runtime.handleCarPlayConnected(at: baseTime.addingTimeInterval(11 * 60))
        XCTAssertNil(runtime.activeFuelStop)

        // 3. Within 10 minutes (9 min <= 10 min) AND within 1 km (~750 m) AND trip still running -> MUST TRIGGER!
        simulatedLocation = withinOneKM
        await runtime.carPlayDisconnected(at: baseTime)
        _ = try await runtime.handleCarPlayConnected(at: baseTime.addingTimeInterval(9 * 60))
        let triggered = try XCTUnwrap(runtime.activeFuelStop)
        XCTAssertEqual(triggered.station, "BP Clifton Hill")
        XCTAssertEqual(try XCTUnwrap(triggered.suggestedCentsPerLitre), 196.9, accuracy: 0.001)
        runtime.dismissFuelStop(triggered.id)
        XCTAssertNil(runtime.activeFuelStop)

        // 4. Trip is STOPPED before CarPlay reconnects (even if a new trip is started) -> MUST NOT trigger!
        simulatedLocation = withinOneKM
        await runtime.carPlayDisconnected(at: baseTime)
        runtime.realTracker.end()
        await runtime.publish()
        runtime.realTracker.start(vehicleID: car.id)
        _ = try await runtime.handleCarPlayConnected(at: baseTime.addingTimeInterval(3 * 60))
        XCTAssertNil(runtime.activeFuelStop)
    }
}
