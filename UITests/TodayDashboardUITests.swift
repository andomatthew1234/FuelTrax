import XCTest

@MainActor
final class TodayDashboardUITests: XCTestCase {
    func testTodayVehicleSelectionStartsThatCarAndShowsNewActions() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["Me"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Manually add a trip"].exists)
        let mode = app.buttons["drivingCondition"]
        XCTAssertTrue(mode.isHittable)
        XCTAssertEqual(mode.label, "Driving mode: Automatic")
        let car = app.buttons["drivingVehicle"]
        XCTAssertTrue(car.label.contains("Prado"))
        car.tap()
        XCTAssertFalse(app.buttons["All Cars"].exists)
        app.buttons["City hatch"].tap()
        XCTAssertTrue(car.label.contains("City hatch"))
        app.buttons["recordControl"].tap()
        XCTAssertTrue(app.staticTexts["driveVehicle"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["driveVehicle"].label, "City hatch")
        app.buttons["driveStop"].tap()
    }

    func testEmptyDashboardKeepsManualStartAndLogActionsAvailable() {
        let app = XCUIApplication()
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        app.skipFirstLaunchSetup()
        XCTAssertEqual(app.staticTexts["weekCost"].label, "A$0.00")
        XCTAssertTrue(app.buttons["recordControl"].isHittable)
        XCTAssertTrue(app.buttons["Log Fill-Up"].isHittable)
        XCTAssertTrue(app.buttons["Manually add a trip"].isHittable)
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = "Phase15-EmptyToday"
        image.lifetime = .keepAlways
        add(image)
        app.buttons["Manually add a trip"].tap()
        XCTAssertTrue(app.textFields["missedKM"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertFalse(app.buttons["activeDriveBanner"].exists)
    }
}
