import CoreLocation
import XCTest

@MainActor
final class JourneyMapUITests: XCTestCase {
    func testLiveRouteFollowsManualGPSWithoutSavingCoordinates() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        let device = XCUIDevice.shared
        let previousLocation = device.location
        app.resetAuthorizationStatus(for: .location)
        defer {
            app.terminate()
            device.location = previousLocation
            app.resetAuthorizationStatus(for: .location)
        }
        app.launch()
        app.skipFirstLaunchSetup()
        app.buttons["addVehicle"].tap()
        app.buttons["pradoPreset"].tap()
        let price = app.textFields["vehiclePrice"]
        price.tap()
        price.typeText("195")
        app.buttons["saveVehicle"].tap()

        let start = app.buttons["recordControl"]
        XCTAssertTrue(start.waitForExistence(timeout: 6))
        func sample(_ step: Int) {
            let coordinate = CLLocationCoordinate2D(latitude: -37.8172 + Double(max(0, step - 7)) * 0.00016,
                                                    longitude: 144.9601 + Double(min(step, 7)) * 0.00021)
            device.location = XCUILocation(location: CLLocation(coordinate: coordinate, altitude: 9,
                horizontalAccuracy: 3, verticalAccuracy: 3, course: step < 7 ? 90 : 0, speed: 15, timestamp: Date()))
        }
        sample(0)
        start.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow While Using App"]
        XCTAssertTrue(allow.waitForExistence(timeout: 8))
        allow.tap()
        let stop = app.buttons["driveStop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 6))
        for step in 0...10 {
            sample(step)
            try await Task.sleep(for: .milliseconds(1250))
        }

        let map = app.descendants(matching: .any).matching(identifier: "journeyMap").firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Live route clears when you stop"].exists)
        let cost = app.staticTexts["drivingModeCost"]
        let measured = NSPredicate(format: "label CONTAINS %@ AND label != %@", "$", "A$0.00")
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: measured, object: cost)], timeout: 5)
        let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        capture.name = "Phase 1.5 live journey – real Core Location simulation"
        capture.lifetime = .keepAlways
        add(capture)

        let from = map.coordinate(withNormalizedOffset: .init(dx: 0.62, dy: 0.40))
        let to = map.coordinate(withNormalizedOffset: .init(dx: 0.21, dy: 0.43))
        from.press(forDuration: 0.12, thenDragTo: to)
        let recenter = app.buttons["journeyRecenter"]
        XCTAssertTrue(recenter.waitForExistence(timeout: 5))
        sample(11)
        try await Task.sleep(for: .milliseconds(1250))
        XCTAssertTrue(recenter.exists, "New fixes should leave an inspected map in place.")
        recenter.tap()
        XCTAssertTrue(recenter.waitForNonExistence(timeout: 5))

        stop.tap()
        let distance = app.textFields["receiptKM"]
        XCTAssertTrue(distance.waitForExistence(timeout: 7))
        XCTAssertGreaterThan(Double(distance.value as? String ?? "") ?? 0, 0.07)
        let savedMap = app.buttons["receiptExpandMap"]
        XCTAssertFalse(savedMap.exists)
        for _ in 0..<3 {
            app.swipeUp()
            XCTAssertFalse(savedMap.exists)
        }
    }
}
