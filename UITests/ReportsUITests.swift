import XCTest

@MainActor
final class ReportsUITests: XCTestCase {
    private func expose(_ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<8 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        XCTFail("Could not reach \(element.description)", file: file, line: line)
    }

    func testDemoReportsToolsAndFillUp() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        let reports = app.tabBars.buttons["Reports"]
        XCTAssertTrue(reports.waitForExistence(timeout: 12))
        reports.tap()
        let month = app.buttons["Month"]
        if !month.exists {
            let unlock = app.buttons["Explore FuelTrax Pro"]
            expose(unlock, in: app)
            unlock.tap()
            let simulate = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Simulate v1–v6")).firstMatch
            expose(simulate, in: app)
            simulate.tap()
            app.buttons["Done"].tap()
            for _ in 0..<5 where !month.isHittable { app.swipeDown() }
        }
        XCTAssertTrue(month.waitForExistence(timeout: 6))
        month.tap()
        app.buttons["Year"].tap()
        XCTAssertTrue(app.staticTexts["report.cost"].exists)
        app.buttons["Custom"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "reportThroughDate").firstMatch.waitForExistence(timeout: 4))
        app.buttons["Week"].tap()
        app.buttons["Day"].tap()

        let breakdown = app.buttons["report.breakdown"]
        expose(breakdown, in: app)
        breakdown.tap()
        XCTAssertTrue(app.navigationBars["Detailed Breakdown"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.tabBars.buttons["Tools"].tap()
        let planner = app.buttons["Trip Planner"]
        expose(planner, in: app)
        planner.tap()
        let km = app.textFields["plannerDistance"]
        XCTAssertTrue(km.waitForExistence(timeout: 5))
        // SwiftUI includes the leading label in this field’s accessibility frame.
        km.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        km.typeText("25")
        XCTAssertTrue(app.staticTexts["plannerCost"].waitForExistence(timeout: 4))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let budget = app.buttons["Fuel Budgets"]
        expose(budget, in: app)
        budget.tap()
        let limit = app.textFields["budgetLimit"]
        XCTAssertTrue(limit.waitForExistence(timeout: 5))
        if app.buttons["Remove budget"].exists { app.buttons["Remove budget"].tap() }
        limit.tap()
        limit.typeText("275")
        app.buttons["Save budget"].tap()
        XCTAssertTrue(app.buttons["Remove budget"].waitForExistence(timeout: 4))
        let savedLimit = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "A$275.00")).firstMatch
        expose(savedLimit, in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let commutes = app.buttons["Commute Comparison"]
        expose(commutes, in: app)
        commutes.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Average priced drive")).firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let learn = app.buttons["Learn My Car"]
        expose(learn, in: app)
        learn.tap()
        let accept = app.buttons["Use for future trips"]
        expose(accept, in: app)
        accept.tap()
        XCTAssertTrue(app.buttons["Average saved"].waitForExistence(timeout: 4))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let dongle = app.buttons["Dongle Tools"]
        expose(dongle, in: app)
        dongle.tap()
        XCTAssertTrue(app.navigationBars["Dongle Tools"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let scanner = app.buttons["Receipt Scanner"]
        expose(scanner, in: app)
        scanner.tap()
        XCTAssertTrue(app.buttons["Choose receipt photo"].waitForExistence(timeout: 6))
        app.buttons["Cancel"].tap()

        app.tabBars.buttons["Reports"].tap()
        let export = app.buttons["Export report as CSV"]
        expose(export, in: app)
        export.tap()
        let shareSheet = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ OR label IN %@", "ActivityListView",
            ["Copy", "Save to Files", "FuelTrax trip report", "AirDrop"]
        )).firstMatch
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 8), "Expected the system share sheet")
        let closeShare = app.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "Cancel", "Dismiss"])).firstMatch
        let popover = app.popovers.firstMatch
        if popover.exists {
            // Toolbar sharing can present an anchored popover. Tap its backdrop to dismiss it.
            let points = [CGVector(dx: 0.1, dy: 0.85), CGVector(dx: 0.9, dy: 0.85),
                          CGVector(dx: 0.1, dy: 0.2), CGVector(dx: 0.9, dy: 0.2)]
            let bounds = popover.frame.insetBy(dx: -8, dy: -8)
            let backdrop = try XCTUnwrap(points.map { app.coordinate(withNormalizedOffset: $0) }
                .first { !bounds.contains($0.screenPoint) })
            backdrop.tap()
        } else if closeShare.exists && closeShare.isHittable {
            closeShare.tap()
        } else {
            app.swipeDown()
        }
        XCTAssertTrue(shareSheet.waitForNonExistence(timeout: 5))

        app.tabBars.buttons["Today"].tap()
        let fill = app.buttons["Log Fill-Up"]
        expose(fill, in: app)
        fill.tap()
        XCTAssertTrue(app.buttons["Choose receipt photo"].waitForExistence(timeout: 7))
        let volume = app.textFields["fill.Litres added"]
        volume.tap()
        volume.typeText("29.3")
        let pump = app.textFields["fill.Pump price"]
        pump.tap()
        pump.typeText("195")
        let save = app.buttons["Save"]
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(app.buttons["Log Fill-Up"].waitForExistence(timeout: 6))
    }
}
