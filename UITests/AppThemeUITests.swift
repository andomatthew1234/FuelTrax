import XCTest

@MainActor
final class AppThemeUITests: XCTestCase {
    func testSwitchHomeScreenIconsAndKeepSelectionAfterRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        openAppTheme(in: app)
        unlockAppTheme(in: app)

        let classic = app.buttons["appIcon.classic"]
        let gauge = app.buttons["appIcon.gauge"]
        let serviceStation = app.buttons["appIcon.serviceStation"]
        let switchback = app.buttons["appIcon.switchback"]
        let rally = app.buttons["appIcon.rally"]
        let reserve = app.buttons["appIcon.reserve"]
        for (row, title) in [(classic, "Classic"), (gauge, "Gauge"), (serviceStation, "Service Station"),
                             (switchback, "Switchback"), (rally, "Rally"), (reserve, "Reserve")] {
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            XCTAssertTrue(row.label.localizedCaseInsensitiveContains(title))
        }

        if !classic.isSelected { select(classic, in: app) }
        select(gauge, in: app)
        XCTAssertFalse(classic.isSelected)
        select(serviceStation, in: app)
        select(switchback, in: app)
        XCTAssertFalse(serviceStation.isSelected)
        let preview = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        preview.name = "App theme – Switchback selected"
        preview.lifetime = .keepAlways
        add(preview)

        app.terminate()
        app.launch()
        openAppTheme(in: app)
        XCTAssertTrue(switchback.isSelected)
        select(rally, in: app)
        select(reserve, in: app)
        XCTAssertFalse(rally.isSelected)
        select(classic, in: app)
        XCTAssertFalse(reserve.isSelected)
    }

    func testAlternateIconsRequireProButClassicCanBeRestored() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        openAppTheme(in: app)

        let classic = app.buttons["appIcon.classic"]
        if !classic.isSelected { select(classic, in: app) }
        let gauge = app.buttons["appIcon.gauge"]
        XCTAssertTrue(app.buttons["unlockAppTheme"].exists)
        gauge.tap()
        XCTAssertTrue(app.navigationBars["FuelTrax Pro"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(classic.isSelected)
        XCTAssertFalse(gauge.isSelected)
    }

    private func openAppTheme(in app: XCUIApplication) {
        app.tabBars.buttons["Me"].tap()
        let settings = app.buttons["appThemeSettings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        XCTAssertTrue(app.buttons["appIcon.classic"].waitForExistence(timeout: 5))
    }

    private func unlockAppTheme(in app: XCUIApplication) {
        app.buttons["unlockAppTheme"].tap()
        XCTAssertTrue(app.navigationBars["FuelTrax Pro"].waitForExistence(timeout: 5))
        let purchase = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Simulate")).firstMatch
        XCTAssertTrue(purchase.waitForExistence(timeout: 5))
        purchase.tap()
        app.buttons["Done"].tap()
        XCTAssertFalse(app.buttons["unlockAppTheme"].exists)
    }

    private func select(_ icon: XCUIElement, in app: XCUIApplication) {
        icon.tap()
        // Depending on the iOS version, the icon-change notice belongs to the app or SpringBoard.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let mentionsIcon = NSPredicate(format: "label CONTAINS[c] %@", "icon")
        for host in [springboard, app] {
            let notice = host.alerts.firstMatch
            guard notice.waitForExistence(timeout: 1.5),
                  notice.label.localizedCaseInsensitiveContains("icon")
                    || notice.staticTexts.matching(mentionsIcon).firstMatch.exists else { continue }
            let confirmation = notice.buttons["OK"]
            if confirmation.exists {
                confirmation.tap()
                break
            }
        }
        XCTAssertTrue(icon.wait(for: \.isSelected, toEqual: true, timeout: 5))
    }
}
