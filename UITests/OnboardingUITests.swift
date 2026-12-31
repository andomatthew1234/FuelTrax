import XCTest

@MainActor
extension XCUIApplication {
    func tapSetup(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 6), "Missing button \(id)", file: file, line: line)
        button.tap()
    }

    func skipFirstLaunchSetup() {
        tapSetup("onboardingStart")
        tapSetup("setupCarsLater")
        tapSetup("tourSkip")
        tapSetup("onboardingFinish")
        XCTAssertTrue(buttons["recordControl"].waitForExistence(timeout: 6))
    }
}

@MainActor
final class OnboardingUITests: XCTestCase {
    func testCarPlayPreferenceIsSharedBetweenOnboardingAndMe() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        app.tapSetup("onboardingStart")
        let toggle = app.switches["carPlayAutoStart"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "1")
        app.tapSetup("setupCarsLater")
        app.tapSetup("tourSkip")
        app.tapSetup("onboardingFinish")
        app.tabBars.buttons["Me"].tap()
        XCTAssertEqual(toggle.value as? String, "1")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "0")
        app.terminate()
        app.launch()
        app.tabBars.buttons["Me"].tap()
        XCTAssertEqual(toggle.value as? String, "0")
    }

    func testTwoCarsAverageEditAndSeparatePricesSurviveRelaunch() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        app.tapSetup("onboardingStart")
        app.tapSetup("setupAddCar")
        app.tapSetup("setupPradoPreset")
        XCTAssertFalse(app.textFields["vehiclePrice"].exists)
        app.tapSetup("saveVehicle")
        app.tapSetup("setupAddCar")
        app.tapSetup("setupCustomCar")
        let name = app.textFields["vehicleName"]
        name.tap()
        name.typeText("Hatch")
        app.tapSetup("saveVehicle")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["setupCar.Hatch"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["setupCar.Prado"].exists)
        app.tapSetup("setupCarsContinue")
        let missingAverage = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR label == %@ OR (label == %@ AND value == %@)",
                        "Not set", "Fuel average, Not set", "Fuel average", "Not set")
        ).firstMatch
        XCTAssertTrue(missingAverage.waitForExistence(timeout: 5))
        app.tapSetup("setupEditAverage.Hatch")
        let average = app.textFields["vehicleAverage"]
        average.tap()
        average.typeText("6.2")
        app.tapSetup("saveAverage")
        app.tapSetup("setupUseEstimate")

        let hatch = app.textFields["setupPrice.Hatch"]
        hatch.tap()
        hatch.typeText("184.9")
        app.terminate()
        app.launch()
        XCTAssertTrue(hatch.waitForExistence(timeout: 6))
        XCTAssertEqual(hatch.value as? String, "184.9")
        let prado = app.textFields["setupPrice.Prado"]
        prado.tap()
        prado.typeText("195")
        app.tapSetup("setupPricesContinue")
        app.tapSetup("tourNext")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["tourBack"].waitForExistence(timeout: 7))
        app.tapSetup("tourBack")
        app.tapSetup("tourSkip")
        app.tapSetup("onboardingFinish")
        app.tabBars.buttons["Me"].tap()

        func checkCar(_ name: String, price: String, average: String) {
            let car = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            car.tap()
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", price)).firstMatch.exists)
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", average)).firstMatch.exists)
            app.navigationBars.buttons.firstMatch.tap()
        }
        checkCar("Hatch", price: "184.9 c/L", average: "6.2 L/100 km")
        checkCar("Prado", price: "195 c/L", average: "7.6 L/100 km")
    }

    func testLargeTextSkipSetupAndReadTour() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.tapSetup("onboardingStart")
        app.tapSetup("setupCarsLater")
        XCTAssertTrue(app.staticTexts["tourInstruction"].waitForExistence(timeout: 5))
        app.tapSetup("tourNext")
        app.tapSetup("tourBack")
        app.tapSetup("tourSkip")
        app.tapSetup("onboardingFinish")
        XCTAssertEqual(app.buttons["recordControl"].label, "Start Driving")
    }

    func testDeferPriceShowsPriceNeededAndTrialReportsOpen() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        app.tapSetup("onboardingStart")
        app.tapSetup("setupAddCar")
        app.tapSetup("setupPradoPreset")
        app.tapSetup("saveVehicle")
        app.tapSetup("setupCarsContinue")
        app.tapSetup("setupUseEstimate")
        app.tapSetup("setupPricesLater")
        app.tapSetup("tourSkip")
        app.tapSetup("onboardingFinish")
        app.tabBars.buttons["Reports"].tap()
        XCTAssertTrue(app.buttons["Month"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Today"].tap()
        app.buttons["Manually add a trip"].tap()
        let km = app.textFields["missedKM"]
        km.tap()
        km.typeText("24")
        app.buttons["saveMissed"].tap()
        let cost = app.staticTexts["receiptCost"]
        XCTAssertTrue(cost.waitForExistence(timeout: 6))
        XCTAssertEqual(cost.label, "Price needed")
    }
}
