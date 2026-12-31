import XCTest
import CoreLocation

@MainActor
final class TrackingUITests: XCTestCase {
    func testTrackingStatusAndInterruptedDemoAdapter() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        let garage = app.tabBars.buttons["Me"]
        XCTAssertTrue(garage.waitForExistence(timeout: 12))
        garage.tap()

        let status = app.buttons["Tracking & route privacy"]
        expose(status, in: app)
        status.tap()
        XCTAssertTrue(app.navigationBars["Tracking Status"].waitForExistence(timeout: 5))
        let privacy = app.switches["Save route map"]
        expose(privacy, in: app)
        XCTAssertEqual(privacy.value as? String, "0", "A fresh garage keeps routes private by default.")
        let switchControl = privacy.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.5))
        switchControl.tap()
        let enabled = NSPredicate(format: "value == %@", "1")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: enabled, object: privacy)], timeout: 4), .completed)
        app.navigationBars.buttons.firstMatch.tap()

        let prado = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Prado")).firstMatch
        for _ in 0..<4 where !prado.isHittable { app.swipeDown() }
        XCTAssertTrue(prado.waitForExistence(timeout: 6))
        prado.tap()
        let diagnostics = app.buttons["Pairing & sensor diagnostics"]
        expose(diagnostics, in: app)
        diagnostics.tap()
        let replay = app.buttons["Interrupted fuel rate"]
        XCTAssertTrue(replay.waitForExistence(timeout: 7))
        replay.tap()
        let receipt = app.staticTexts["receiptCost"]
        XCTAssertTrue(receipt.waitForExistence(timeout: 8))
        XCTAssertTrue(receipt.label.contains("$"))
        XCTAssertTrue(app.textFields["receiptKM"].exists)
        XCTAssertTrue(app.textFields["receiptL"].exists)
        XCTAssertTrue(app.staticTexts["Partly estimated"].exists)
        let expandMap = app.buttons["receiptExpandMap"]
        expose(expandMap, in: app)
        expandMap.tap()
        let expanded = app.navigationBars["Saved route"]
        XCTAssertTrue(expanded.waitForExistence(timeout: 5))
        expanded.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Trip receipt"].waitForExistence(timeout: 5))
    }

    func testStartAndStopWithSingleCarEvenWhenLocationIsDeclined() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.resetAuthorizationStatus(for: .location)
        defer {
            app.terminate()
            app.resetAuthorizationStatus(for: .location)
        }
        app.launch()
        app.skipFirstLaunchSetup()
        app.buttons["addVehicle"].tap()
        app.buttons["pradoPreset"].tap()
        app.textFields["vehiclePrice"].tap()
        app.textFields["vehiclePrice"].typeText("195")
        app.buttons["saveVehicle"].tap()

        let control = app.buttons["recordControl"]
        XCTAssertTrue(control.waitForExistence(timeout: 5))
        XCTAssertEqual(control.label, "Start Driving")
        control.tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deny = springboard.alerts.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@ AND label ENDSWITH[c] %@", "Don", "Allow")).firstMatch
        XCTAssertTrue(deny.waitForExistence(timeout: 10), "Expected the native location authorisation prompt.")
        deny.tap()
        let stop = app.buttons["driveStop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 6))
        XCTAssertEqual(stop.label, "Stop Driving")
        XCTAssertTrue(app.staticTexts["driveVehicle"].label.contains("Prado"))
        XCTAssertTrue(app.staticTexts["GPS unavailable · Enter distance after the drive"].exists)
        XCTAssertEqual(app.staticTexts["drivingModeCost"].label, "Distance pending")
        stop.tap()
        let fuel = app.textFields["receiptL"]
        XCTAssertTrue(fuel.waitForExistence(timeout: 6))
        fuel.tap()
        fuel.typeText("2")
        app.buttons["receiptToolbarSave"].tap()
        let cost = app.staticTexts["receiptCost"]
        XCTAssertEqual(cost.label, "A$3.90")
    }

    private func expose(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable)
    }

    func testStoppedDriveAccruesCostAndSavesZeroKilometres() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        let device = XCUIDevice.shared
        let previous = device.location
        app.resetAuthorizationStatus(for: .location)
        defer {
            app.terminate()
            device.location = previous
            app.resetAuthorizationStatus(for: .location)
        }
        app.launch()
        app.skipFirstLaunchSetup()
        app.buttons["addVehicle"].tap()
        app.tapSetup("pradoPreset")
        let price = app.textFields["vehiclePrice"]
        expose(price, in: app)
        price.tap()
        price.typeText("200")
        app.buttons["saveVehicle"].tap()

        func parkedFix() {
            let fix = CLLocation(coordinate: .init(latitude: -37.81, longitude: 144.96), altitude: 8,
                                 horizontalAccuracy: 3, verticalAccuracy: 3, course: -1, speed: 0, timestamp: Date())
            device.location = XCUILocation(location: fix)
        }
        parkedFix()
        app.buttons["recordControl"].tap()
        let permission = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow While Using App"]
        XCTAssertTrue(permission.waitForExistence(timeout: 8))
        permission.tap()
        let stop = app.buttons["driveStop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 8))
        let cost = app.staticTexts["drivingModeCost"]
        for _ in 0..<3 {
            parkedFix()
            try await Task.sleep(for: .seconds(1))
        }
        // At 0.64 L/h and A$2/L, four cents requires more than 98 seconds.
        // The simulator remains parked beyond a single GPS freshness window.
        let longIdle = NSPredicate(format: "label IN %@", ["A$0.04", "A$0.05", "A$0.06"])
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: longIdle, object: cost)], timeout: 145)
        XCTAssertEqual(app.staticTexts["driveSource"].label, "Includes estimated idling")
        stop.tap()
        let distance = app.textFields["receiptKM"]
        XCTAssertTrue(distance.waitForExistence(timeout: 8))
        XCTAssertEqual(Double(distance.value as? String ?? ""), 0)
        XCTAssertNotEqual(app.staticTexts["receiptCost"].label, "A$0.00")
        let calculation = app.buttons["Calculation details"]
        expose(calculation, in: app)
        calculation.tap()
        let idleLine = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "Estimated idling")
        ).firstMatch
        XCTAssertTrue(idleLine.waitForExistence(timeout: 5))
    }

    func testFirstDriveCapturesSimulatedGPSBeforeAddingACar() async throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        let device = XCUIDevice.shared
        let originalLocation = device.location
        app.resetAuthorizationStatus(for: .location)
        defer {
            app.terminate()
            device.location = originalLocation
            app.resetAuthorizationStatus(for: .location)
        }
        app.launch()
        app.skipFirstLaunchSetup()
        let control = app.buttons["recordControl"]
        XCTAssertTrue(control.waitForExistence(timeout: 8))
        func sample(_ step: Int) {
            let coordinate = CLLocationCoordinate2D(latitude: -37.81 + Double(step) * 0.00016, longitude: 144.96)
            let fix = CLLocation(coordinate: coordinate, altitude: 10, horizontalAccuracy: 3,
                                 verticalAccuracy: 3, course: 0, speed: 14, timestamp: Date())
            device.location = XCUILocation(location: fix)
        }
        // Permission can deliver the simulator's last location before the first moving fix.
        sample(0)
        control.tap()
        let permission = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow While Using App"]
        XCTAssertTrue(permission.waitForExistence(timeout: 8))
        permission.tap()
        let stop = app.buttons["driveStop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 6))
        XCTAssertEqual(stop.label, "Stop Driving")

        // Drive a short, continuous route with enough time between fixes to pass the speed filter.
        for step in 0...6 {
            sample(step)
            try await Task.sleep(for: .milliseconds(1250))
        }
        stop.tap()
        let distance = app.textFields["receiptKM"]
        XCTAssertTrue(distance.waitForExistence(timeout: 6))
        let displayedDistance = try XCTUnwrap(distance.value as? String)
        let km = try XCTUnwrap(Double(displayedDistance), "Expected recorded GPS distance, got ‘\(displayedDistance)’")
        XCTAssertGreaterThan(km, 0.02)
        XCTAssertLessThan(km, 0.3)
        app.tabBars.buttons["Today"].tap()
        XCTAssertEqual(control.label, "Start Driving")
    }

    func testCarPlayFillUpFlowAndPostTripPrompt() async throws {
        continueAfterFailure = false
        let device = XCUIDevice.shared
        let previous = device.location
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxCarPlayFillUpDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        defer {
            app.terminate()
            device.location = previous
        }

        func dismissSystemAlertsIfPresent() {
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let allowLocation = springboard.alerts.buttons["Allow While Using App"]
            if allowLocation.waitForExistence(timeout: 1.5) { allowLocation.tap() }
            let allowAlerts = springboard.alerts.buttons["Allow"]
            if allowAlerts.waitForExistence(timeout: 0.8) { allowAlerts.tap() }
        }

        func driveSample(_ step: Int) {
            let coord = CLLocationCoordinate2D(latitude: -37.7920 + Double(step) * 0.0008, longitude: 144.9990)
            let fix = CLLocation(coordinate: coord, altitude: 25, horizontalAccuracy: 4,
                                 verticalAccuracy: 4, course: 0, speed: 15, timestamp: Date())
            device.location = XCUILocation(location: fix)
        }

        driveSample(0)
        app.launch()
        let start = app.buttons["recordControl"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        try await Task.sleep(for: .milliseconds(900))
        start.tap()
        dismissSystemAlertsIfPresent()

        let stopDriving = app.buttons["driveStop"]
        XCTAssertTrue(stopDriving.waitForExistence(timeout: 8))
        dismissSystemAlertsIfPresent()

        for step in 1...4 {
            driveSample(step)
            try await Task.sleep(for: .milliseconds(950))
        }

        // 1. Stop near BP Clifton Hill -> CarPlay disconnects & reconnects -> Fill-up suggested!
        let triggerStop = app.buttons["debugSimulateServoStop"]
        XCTAssertTrue(triggerStop.waitForExistence(timeout: 5))
        triggerStop.tap()

        XCTAssertTrue(app.staticTexts["Approve fill-up?"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Log a fill-up?"].exists)
        let enterNow = app.buttons["fuelStopEnterNow"]
        XCTAssertTrue(enterNow.exists)
        try await Task.sleep(for: .milliseconds(2200))

        // 2. Tap green "Enter total price or L filled-up" -> CarPlay shows "Continue on iPhone"
        enterNow.tap()
        XCTAssertTrue(app.staticTexts["Continue on iPhone"].waitForExistence(timeout: 5))
        let primaryField = app.textFields["bigFillPrimaryInput"]
        XCTAssertTrue(primaryField.waitForExistence(timeout: 5))
        primaryField.typeText("85")
        try await Task.sleep(for: .milliseconds(1500))

        let saveButton = app.buttons["bigFillSave"]
        XCTAssertTrue(saveButton.isEnabled)
        saveButton.tap()

        // 3. Green "All good!" confirmation -> transitions back to normal active-drive layout
        XCTAssertTrue(app.staticTexts["All good!"].waitForExistence(timeout: 5))
        try await Task.sleep(for: .milliseconds(2700))
        XCTAssertTrue(stopDriving.waitForExistence(timeout: 5))

        // 4. Second stop: tap grey "Approve and enter later" -> post-trip prompt after Stop Driving
        XCTAssertTrue(triggerStop.waitForExistence(timeout: 5))
        triggerStop.tap()
        let enterLater = app.buttons["fuelStopEnterLater"]
        XCTAssertTrue(enterLater.waitForExistence(timeout: 6))
        try await Task.sleep(for: .milliseconds(1800))
        enterLater.tap()

        XCTAssertTrue(app.staticTexts["All good!"].waitForExistence(timeout: 5))
        try await Task.sleep(for: .milliseconds(2700))
        XCTAssertTrue(stopDriving.waitForExistence(timeout: 5))
        stopDriving.tap()

        // 5. Post-trip prompt appears automatically! Switch to Litres filled (L) and save.
        XCTAssertTrue(app.staticTexts["Complete your fill-up"].waitForExistence(timeout: 8))
        try await Task.sleep(for: .milliseconds(1000))
        app.buttons["Litres filled (L)"].tap()
        let deferredInput = app.textFields["bigFillPrimaryInput"]
        XCTAssertTrue(deferredInput.waitForExistence(timeout: 5))
        deferredInput.typeText("42")
        try await Task.sleep(for: .milliseconds(1500))
        app.buttons["bigFillSave"].tap()

        XCTAssertTrue(app.navigationBars["Trip receipt"].waitForExistence(timeout: 8))
        try await Task.sleep(for: .milliseconds(1500))
    }
}
