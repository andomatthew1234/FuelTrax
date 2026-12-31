import XCTest

@MainActor
final class TripPlayerUITests: XCTestCase {
    func testDynamicDriveOpensLiveCalculation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()

        let start = app.buttons["recordControl"]
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        app.buttons["drivingVehicle"].tap()
        app.buttons["City hatch"].tap()
        app.buttons["drivingCondition"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Automatic,")).firstMatch.tap()
        start.tap()

        let live = app.buttons["driveLiveCalculation"]
        XCTAssertTrue(live.waitForExistence(timeout: 8))
        live.tap()
        XCTAssertTrue(app.navigationBars["Live fuel estimate"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Road blend"].waitForExistence(timeout: 15))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "Automatic live calculation"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["driveStop"].exists)
        app.buttons["driveStop"].tap()
    }

    func testDragBetweenVehicleAndMiniPlayerKeepsOneRecording() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()

        func capture(_ name: String) {
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = "P15-" + name
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        let start = app.buttons["recordControl"]
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        app.buttons["drivingVehicle"].tap()
        app.buttons["Prado"].tap()
        capture("Today")
        start.tap()

        let stop = app.buttons["driveStop"]
        let vehicle = app.staticTexts["driveVehicle"]
        XCTAssertTrue(stop.waitForExistence(timeout: 8))
        XCTAssertEqual(vehicle.label, "Prado")
        let liveCost = app.staticTexts["drivingModeCost"]
        let moving = NSPredicate(format: "label BEGINSWITH %@ AND NOT (label IN %@)",
                                 "A$", ["A$0.00", "A$0.01", "A$0.02"])
        let measured = XCTNSPredicateExpectation(predicate: moving, object: liveCost)
        XCTAssertEqual(XCTWaiter.wait(for: [measured], timeout: 22), .completed)
        capture("Driving")
        let header = vehicle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        header.press(forDuration: 0.1, thenDragTo: header.withOffset(CGVector(dx: 0, dy: 180)))

        let mini = app.buttons["activeDriveBanner"]
        XCTAssertTrue(mini.waitForExistence(timeout: 5))
        XCTAssertTrue(mini.label.contains("Prado"))
        capture("Mini-player")
        let source = mini.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        source.press(forDuration: 0.1, thenDragTo: source.withOffset(CGVector(dx: 0, dy: -160)))
        XCTAssertTrue(stop.waitForExistence(timeout: 6))
        XCTAssertEqual(vehicle.label, "Prado")
        stop.tap()

        XCTAssertTrue(app.navigationBars["Trip receipt"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["receiptCost"].exists)
        XCTAssertFalse(mini.exists)
        capture("Receipt")
    }

    func testDownwardSwipesOutsideMapMinimiseWithoutStopping() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()

        let start = app.buttons["recordControl"]
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        app.buttons["drivingVehicle"].tap()
        app.buttons["Prado"].tap()
        start.tap()

        let stop = app.buttons["driveStop"]
        let mini = app.buttons["activeDriveBanner"]
        let receipt = app.navigationBars["Trip receipt"]
        XCTAssertTrue(stop.waitForExistence(timeout: 8))

        func minimiseAndReopen(from origin: XCUICoordinate, region: String) {
            let travel = min(175, app.frame.maxY - origin.screenPoint.y - 8)
            let target = origin.withOffset(CGVector(dx: 0, dy: travel))
            origin.press(forDuration: 0.08, thenDragTo: target, withVelocity: .fast, thenHoldForDuration: 0)
            let visibleMini = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: mini)
            XCTAssertEqual(XCTWaiter.wait(for: [visibleMini], timeout: 5), .completed, "Swipe from " + region)
            XCTAssertFalse(stop.isHittable, region)
            XCTAssertTrue(mini.label.contains("Prado"), region)
            XCTAssertFalse(receipt.exists, region)
            mini.tap()
            XCTAssertTrue(stop.waitForExistence(timeout: 5), region)
            XCTAssertEqual(app.staticTexts["driveVehicle"].label, "Prado", region)
        }

        // The empty top inset is outside the padded vehicle header and clear of the camera cutout.
        let top = app.coordinate(withNormalizedOffset: .zero)
        let insetY = min(34, app.buttons["driveMinimise"].frame.minY - 5)
        minimiseAndReopen(from: top.withOffset(CGVector(dx: app.frame.width * 0.23, dy: insetY)), region: "top inset")

        let footer = app.staticTexts["journeyRoutePrivacy"]
        minimiseAndReopen(from: footer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), region: "map caption")
        let cost = app.staticTexts["drivingModeCost"]
        minimiseAndReopen(from: cost.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), region: "trip readings")
        minimiseAndReopen(from: stop.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.12)), region: "Stop Driving button")

        let map = app.descendants(matching: .any).matching(identifier: "journeyMap").firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 5))
        let mapStart = map.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22))
        let mapEnd = map.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
        mapStart.press(forDuration: 0.1, thenDragTo: mapEnd)
        XCTAssertTrue(app.buttons["journeyRecenter"].waitForExistence(timeout: 5), "Map drag should pan the live map")
        XCTAssertTrue(stop.isHittable)
        XCTAssertFalse(mini.isHittable)

        stop.tap()
        XCTAssertTrue(receipt.waitForExistence(timeout: 8))
        XCTAssertFalse(mini.exists)
    }
}
