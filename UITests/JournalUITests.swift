import XCTest

@MainActor
final class JournalUITests: XCTestCase {
    func testPradoReceiptEditsAndRelaunch() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.resetAuthorizationStatus(for: .location)
        defer {
            app.terminate()
            app.resetAuthorizationStatus(for: .location)
        }
        app.launch()
        XCTAssertTrue(app.buttons["onboardingStart"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
        let launchImage = XCTAttachment(screenshot: app.screenshot())
        launchImage.name = "First launch ignition"
        launchImage.lifetime = .keepAlways
        add(launchImage)
        app.tapSetup("onboardingStart")
        app.tapSetup("setupAddCar")
        app.tapSetup("setupPradoPreset")
        app.tapSetup("saveVehicle")
        app.tapSetup("setupCarsContinue")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "7.6 L/100 km")).firstMatch.exists)
        app.tapSetup("setupUseEstimate")
        let price = app.textFields["setupPrice.Prado"]
        price.tap()
        price.typeText("195")
        XCTAssertEqual(app.staticTexts["setupConversion.Prado"].label, "195 c/L = A$1.95/L")
        app.tapSetup("setupPricesContinue")
        XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch.exists)
        XCTAssertFalse(app.buttons["recordControl"].exists)
        app.tapSetup("tourNext")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Example trip")).firstMatch.waitForExistence(timeout: 4))
        let tourImage = XCTAttachment(screenshot: app.screenshot())
        tourImage.name = "Example receipt tour"
        tourImage.lifetime = .keepAlways
        add(tourImage)
        app.tapSetup("tourNext")
        app.tapSetup("tourNext")
        XCTAssertTrue(app.staticTexts["You’ve unlocked 3 days of Pro."].exists)
        app.tapSetup("onboardingFinish")
        XCTAssertEqual(app.buttons["recordControl"].label, "Start Driving")
        XCTAssertTrue(app.buttons["GPS access needed to measure distance"].exists)
        app.tabBars.buttons["Trips"].tap()
        XCTAssertTrue(app.staticTexts["No trips here yet"].waitForExistence(timeout: 6))
        app.tabBars.buttons["Today"].tap()
        let missed = app.buttons["Manually add a trip"]
        XCTAssertTrue(missed.waitForExistence(timeout: 8))
        missed.tap()
        app.textFields["missedKM"].tap()
        app.textFields["missedKM"].typeText("24")
        app.buttons["saveMissed"].tap()
        let receipt = app.staticTexts["receiptCost"]
        XCTAssertTrue(receipt.waitForExistence(timeout: 8))
        XCTAssertEqual(receipt.label, "A$3.56")
        replace(app.textFields["receiptL"], "2.40")
        app.buttons["receiptToolbarSave"].tap()
        XCTAssertEqual(receipt.label, "A$4.68")
        replace(app.textFields["receiptKM"], "24.1")
        app.buttons["receiptToolbarSave"].tap()
        XCTAssertEqual(receipt.label, "A$4.68")
        app.terminate(); app.launch()
        let today = app.staticTexts["weekCost"]
        XCTAssertTrue(today.waitForExistence(timeout: 7)); XCTAssertEqual(today.label, "A$4.68")
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = "Prado dashboard"; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testVehicleFilterKeepsRecordingIndependent() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        let start = app.buttons["recordControl"]
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        XCTAssertEqual(start.label, "Start Driving")
        app.buttons["drivingVehicle"].tap()
        app.buttons["Prado"].tap()
        start.tap()
        let stop = app.buttons["driveStop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        XCTAssertTrue(stop.isHittable)
        let cost = app.staticTexts["drivingModeCost"]
        let priced = NSPredicate(format: "label BEGINSWITH %@ AND label != %@", "A$", "A$0.00")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: priced, object: cost)], timeout: 12), .completed)
        let firstCost = cost.label
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", firstCost), object: cost)], timeout: 12), .completed)
        capture("Phase1 Driving Mode", in: app)
        app.buttons["driveMinimise"].tap()
        let banner = app.buttons["activeDriveBanner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["recordingVehicle"].label.contains("Prado"))
        let filter = app.buttons["drivingVehicle"]
        filter.tap()
        app.buttons["City hatch"].tap()
        XCTAssertTrue(app.staticTexts["recordingVehicle"].label.contains("Prado"))
        XCTAssertTrue(filter.label.contains("City hatch"))
        let dailyReport = app.buttons["Open filtered reports"]
        dailyReport.tap()
        XCTAssertTrue(app.navigationBars["Reports"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Today"].tap()
        for tab in ["Me", "Trips", "Today"] {
            app.tabBars.buttons[tab].tap()
            XCTAssertTrue(banner.isHittable)
        }
        capture("Phase1 Active Trip Banner", in: app)
        banner.tap()
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["driveVehicle"].label.contains("Prado"))
        stop.tap()
        XCTAssertTrue(app.navigationBars["Trip receipt"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.textFields["receiptKM"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.textFields["receiptL"].exists)
        app.tabBars.buttons["Today"].tap()
        XCTAssertEqual(start.label, "Start Driving")
        XCTAssertTrue(app.buttons["drivingVehicle"].label.contains("City hatch"))
    }

    func testExplicitUnassignedDriveSurvivesRelaunch() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        let control = app.buttons["recordControl"]
        XCTAssertTrue(control.waitForExistence(timeout: 8))
        XCTAssertEqual(control.label, "Start Driving")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Manual driving dashboard"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.buttons["drivingVehicle"].tap()
        app.buttons["Assign after drive"].tap()
        control.tap()
        let stop = app.buttons["driveStop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["driveVehicle"].label, "Assign after drive")
        app.terminate()
        app.launch()
        let banner = app.buttons["activeDriveBanner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 8))
        banner.tap()
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["driveVehicle"].label, "Assign after drive")
        stop.tap()
        XCTAssertTrue(app.navigationBars["Trip receipt"].waitForExistence(timeout: 6))
        app.tabBars.buttons["Today"].tap()
        XCTAssertEqual(control.label, "Start Driving")
    }

    func testDrivingControlsStayReachableAtAccessibilityTextSize() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        app.buttons["recordControl"].tap()
        let stop = app.buttons["driveStop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 8))
        XCTAssertTrue(stop.isHittable)
        XCTAssertTrue(app.buttons["driveMinimise"].isHittable)
        app.swipeUp()
        XCTAssertTrue(stop.isHittable)
        stop.tap()
        XCTAssertTrue(app.navigationBars["Trip receipt"].waitForExistence(timeout: 8))
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    private func replace(_ field: XCUIElement, _ text: String) {
        field.tap()
        let clear = XCUIApplication().buttons[field.identifier + ".clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 4))
        clear.tap()
        field.tap()
        field.typeText(text)
        XCTAssertEqual(field.value as? String, text)
    }
}
