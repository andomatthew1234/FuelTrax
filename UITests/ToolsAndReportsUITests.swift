import XCTest

@MainActor
final class ToolsAndReportsUITests: XCTestCase {
    func testReportPeriodsAndToolDestinations() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launchArguments = ["-FuelTraxDemo"]
        app.launch()
        func capture(_ name: String) {
            // The destination appears in the AX tree before the push/sheet has settled visually.
            RunLoop.current.run(until: Date().addingTimeInterval(0.65))
            let image = XCUIScreen.main.screenshot()
            let attachment = XCTAttachment(screenshot: image)
            attachment.name = "Phase15-" + name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        func reveal(_ el: XCUIElement) {
            for _ in 0..<8 where !el.isHittable { app.swipeUp() }
            XCTAssertTrue(el.isHittable, el.debugDescription)
        }
        func back() { app.navigationBars.buttons.element(boundBy: 0).tap() }

        XCTAssertTrue(app.tabBars.buttons["Reports"].waitForExistence(timeout: 12))
        app.tabBars.buttons["Reports"].tap()
        if !app.buttons["Month"].exists {
            let unlock = app.buttons["Explore FuelTrax Pro"]
            reveal(unlock)
            XCTAssertFalse(app.buttons["Year"].exists)
            app.tabBars.buttons["Tools"].tap()
            app.buttons["Trip Planner"].tap()
            XCTAssertTrue(app.navigationBars["FuelTrax Pro"].waitForExistence(timeout: 6))
            app.buttons["Done"].tap()
            app.tabBars.buttons["Reports"].tap()
            reveal(unlock)
            unlock.tap()
            let simulate = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Simulate v1–v6")).firstMatch
            reveal(simulate)
            simulate.tap()
            app.buttons["Done"].tap()
            for _ in 0..<5 where !app.buttons["Month"].isHittable { app.swipeDown() }
        }
        app.buttons["Year"].tap()
        XCTAssertTrue(app.staticTexts["report.cost"].waitForExistence(timeout: 4))
        capture("Reports-Year")
        app.buttons["Week"].tap()
        capture("Reports")
        let details = app.buttons["report.breakdown"]
        reveal(details)
        details.tap()
        XCTAssertTrue(app.navigationBars["Detailed Breakdown"].waitForExistence(timeout: 5))
        capture("Detailed-Breakdown")
        app.tabBars.buttons["Tools"].tap()
        XCTAssertTrue(app.buttons["Trip Planner"].waitForExistence(timeout: 5))
        capture("Tools")
        for title in ["Trip Planner", "Fuel Budgets", "Commute Comparison", "Learn My Car", "Receipt Scanner", "Dongle Tools"] {
            let tile = app.buttons[title]
            reveal(tile)
            tile.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
            capture(title.replacingOccurrences(of: " ", with: "-"))
            switch title {
            case "Trip Planner": XCTAssertTrue(app.textFields["plannerDistance"].exists)
            case "Fuel Budgets": XCTAssertTrue(app.textFields["budgetLimit"].exists)
            case "Commute Comparison":
                XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Average priced drive")).firstMatch.exists)
            case "Learn My Car": XCTAssertTrue(app.buttons["Use for future trips"].exists)
            case "Receipt Scanner":
                XCTAssertTrue(app.buttons["Choose receipt photo"].exists)
                app.buttons["Cancel"].tap()
                continue
            default:
                let prado = app.buttons["Prado"]
                reveal(prado)
                prado.tap()
                XCTAssertTrue(app.navigationBars["Adapter & Sensors"].waitForExistence(timeout: 5))
                capture("Dongle-Sensors")
                back()
            }
            back()
        }
    }
}
