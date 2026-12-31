import XCTest

@MainActor
final class VehicleIdentityUITests: XCTestCase {
    func testQ5CustomisationProtectsAndSavesDrafts() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        app.tabBars.buttons["Me"].tap()
        app.buttons["Add Vehicle"].tap()
        app.tapSetup("catalogue.Q5")
        app.tapSetup("customiseAppearance")
        app.segmentedControls.buttons["Gear"].tap()
        app.tapSetup("vehicleAccessory.roofRack")
        let editorBar = app.navigationBars["Customise car"]
        editorBar.buttons["saveVehicle"].tap()
        XCTAssertTrue(editorBar.waitForNonExistence(timeout: 5))
        app.tapSetup("saveVehicle")
        car("Q5", in: app).tap()
        app.tapSetup("customiseAppearance")
        app.segmentedControls.buttons["Gear"].tap()
        let rack = app.buttons["vehicleAccessory.roofRack"]
        XCTAssertEqual(rack.value as? String, "Selected")
        XCTAssertFalse(app.buttons["saveVehicle"].isEnabled)
        rack.tap()
        app.tapSetup("leaveAppearance")
        let prompt = app.alerts["Leave without saving?"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 3))
        prompt.buttons["Keep editing"].tap()
        XCTAssertEqual(rack.value as? String, "Not selected")
        app.tapSetup("leaveAppearance")
        prompt.buttons["Leave without saving"].tap()
        app.tapSetup("customiseAppearance")
        app.segmentedControls.buttons["Gear"].tap()
        XCTAssertEqual(rack.value as? String, "Selected")
        capture("Q5 customisation page")
        rack.tap()
        app.tapSetup("saveVehicle")
        app.tapSetup("customiseAppearance")
        app.segmentedControls.buttons["Gear"].tap()
        XCTAssertEqual(rack.value as? String, "Not selected")
        app.tapSetup("leaveAppearance")
        XCTAssertTrue(app.buttons["customiseAppearance"].waitForExistence(timeout: 3))
        XCTAssertFalse(prompt.exists)
    }

    func testCustomCaravanCanBePreviewedSavedAndReopened() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        app.tabBars.buttons["Me"].tap()
        car("Prado", in: app).tap()

        func openGear() {
            app.tapSetup("customiseAppearance")
            app.segmentedControls.buttons["Gear"].tap()
        }
        func goBack(_ title: String) {
            app.navigationBars[title].buttons.element(boundBy: 0).tap()
        }
        openGear()
        app.tapSetup("openTrailer")
        app.tapSetup("towModel.cageTrailer")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "towModel.")).count, 3)
        capture("Trailer models")
        goBack("Trailer")
        app.tapSetup("openCaravan")
        app.tapSetup("towModel.offRoad")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "towModel.")).count, 5)
        if !app.buttons["towRim"].isHittable { app.swipeUp() }
        app.tapSetup("towPaint.Ocean blue")
        choose("Machined five-spoke", using: "towRim", in: app)
        capture("Caravan models")
        goBack("Caravan")
        app.tapSetup("saveVehicle")
        openGear()
        app.tapSetup("openCaravan")
        XCTAssertTrue(app.buttons["towModel.offRoad"].isSelected)
        if !app.buttons["towRim"].isHittable { app.swipeUp() }
        XCTAssertTrue(app.buttons["towPaint.Ocean blue"].isSelected)
        XCTAssertEqual(app.buttons["towRim"].value as? String, "Machined five-spoke")
    }

    func testSavedPradoBuildOnVehicleDetail() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        app.tabBars.buttons["Me"].tap()
        car("Prado", in: app).tap()
        app.tapSetup("customiseAppearance")
        app.segmentedControls.buttons["Gear"].tap()
        for id in ["bullBar", "roofBasket", "lightBar"] { togglePradoAccessory(id, in: app) }
        app.tapSetup("saveVehicle")
        XCTAssertTrue(app.buttons["customiseAppearance"].waitForExistence(timeout: 5))
        capture("Saved Prado on Me")
    }

    func testPradoAppearanceComparisonCapture() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        app.tabBars.buttons["Me"].tap()
        car("Prado", in: app).tap()
        app.tapSetup("customiseAppearance")
        let preview = app.descendants(matching: .any).matching(identifier: "appearancePreview").firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 6))

        app.segmentedControls.buttons["Gear"].tap()
        capturePrado("01-Factory", preview: preview, app: app)
        for id in ["bullBar", "roofRack", "snorkel", "sideSteps", "roofBasket", "lightBar",
                   "awning", "rearLadder", "spareWheel", "towHitch"] {
            if id == "spareWheel" {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.83))
                    .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.61)))
            }
            togglePradoAccessory(id, in: app)
            capturePrado(id, preview: preview, app: app)
            togglePradoAccessory(id, in: app)
        }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.86)))
        let prominent = ["bullBar", "roofRack", "snorkel", "sideSteps", "lightBar"]
        for id in prominent { togglePradoAccessory(id, in: app) }
        capturePrado("02-ProminentGear", preview: preview, app: app)
        for id in prominent.reversed() { togglePradoAccessory(id, in: app) }

        app.segmentedControls.buttons["Finish"].tap()
        capturePrado("04-LightTint", preview: preview, app: app)
        choose("Dark", using: "windowTint", in: app)
        capturePrado("05-DarkTint", preview: preview, app: app)
        choose("Light", using: "windowTint", in: app)

        app.segmentedControls.buttons["Wheels"].tap()
        capturePrado("06-FactoryWheels", preview: preview, app: app)
        choose("Off-road look", using: "rimDesign", in: app)
        capturePrado("07-OffRoadRims", preview: preview, app: app)
        choose("Dark", using: "wheelColour", in: app)
        capturePrado("08-DarkOffRoadRims", preview: preview, app: app)
    }

    func testQ5YearAndImprezaBodyPersistWithTheirVariantsAndPaints() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        app.tabBars.buttons["Me"].tap()

        app.buttons["Add Vehicle"].tap()
        app.tapSetup("catalogue.Q5")
        choose("2017", using: "vehicleYear", in: app)
        chooseTrim("2.0 TFSI quattro sport", in: app)
        choosePaint("matador-red-metallic", in: app)
        capture("Audi Q5")
        app.tapSetup("saveVehicle")
        car("Q5", in: app).tap()
        XCTAssertTrue(profileSummary("2017 Audi Q5", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(profileSummary("2.0 TFSI quattro sport · Matador Red Metallic", in: app).exists)
        XCTAssertTrue(profileSummary("7.3 L/100 km", in: app).exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.buttons["Add Vehicle"].tap()
        app.tapSetup("catalogue.Impreza")
        choose("Sedan", using: "vehicleBody", in: app)
        chooseTrim("2.0i-S AWD", in: app)
        choosePaint("sapphire-blue-pearl", in: app)
        capture("Subaru Impreza")
        app.tapSetup("saveVehicle")
        app.terminate()
        app.launch()
        app.tabBars.buttons["Me"].tap()
        car("Impreza", in: app).tap()
        XCTAssertTrue(profileSummary("2022 Subaru Impreza Sedan", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(profileSummary("2.0i-S AWD · Sapphire Blue Pearl", in: app).exists)
        XCTAssertTrue(profileSummary("7.2 L/100 km", in: app).exists)
    }

    func testTwoPradosKeepSeparateAppearancesAcrossOnboardingGarageAndRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        app.tapSetup("onboardingStart")
        app.tapSetup("setupAddCar")
        let preset = app.buttons["setupPradoPreset"]
        XCTAssertTrue(preset.waitForExistence(timeout: 6))
        capture("Preset grid")
        preset.tap()
        chooseTrim("VX", in: app)
        app.buttons["paint.dusty-bronze"].tap()
        capture("Configurator")
        app.tapSetup("saveVehicle")
        app.tapSetup("setupCarsContinue")
        app.tapSetup("setupUseEstimate")
        app.tapSetup("setupPricesLater")
        app.tapSetup("tourSkip")
        app.tapSetup("onboardingFinish")

        let garage = app.tabBars.buttons["Me"]
        garage.tap()
        app.buttons["Add Vehicle"].tap()
        app.tapSetup("pradoPreset")
        app.buttons["paint.ebony"].tap()
        enterName("City Prado", in: app)
        app.tapSetup("saveVehicle")
        XCTAssertTrue(car("City Prado", in: app).waitForExistence(timeout: 5))
        capture("Garage")
        car("Prado", in: app).tap()
        XCTAssertTrue(profileSummary("VX · Dusty Bronze", in: app).waitForExistence(timeout: 5))
        app.tapSetup("customiseAppearance")
        app.buttons["paint.eclipse-black"].tap()
        app.tapSetup("saveVehicle")
        XCTAssertTrue(profileSummary("VX · Eclipse Black", in: app).waitForExistence(timeout: 5))
        capture("Profile")
        app.terminate()
        app.launch()
        garage.tap()
        car("Prado", in: app).tap()
        XCTAssertTrue(profileSummary("VX · Eclipse Black", in: app).waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        car("City Prado", in: app).tap()
        XCTAssertTrue(profileSummary("GX · Ebony", in: app).waitForExistence(timeout: 5))
    }

    private func car(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")).firstMatch
    }

    private func profileSummary(_ text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func chooseTrim(_ name: String, in app: XCUIApplication) {
        choose(name, using: "vehicleTrim", in: app)
    }

    private func choose(_ name: String, using identifier: String, in app: XCUIApplication) {
        let picker = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        app.buttons[name].tap()
    }

    private func choosePaint(_ id: String, in app: XCUIApplication) {
        let paint = app.buttons["paint." + id]
        let swatches = app.scrollViews.containing(.button, identifier: "paint." + id).element(boundBy: 0)
        for _ in 0..<4 {
            if paint.exists && paint.isHittable { break }
            swatches.swipeLeft()
        }
        paint.tap()
    }

    private func enterName(_ name: String, in app: XCUIApplication) {
        let field = app.textFields["vehicleName"]
        if !field.isHittable { app.swipeUp() }
        field.tap()
        if let old = field.value as? String {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        }
        field.typeText(name)
    }

    private func capture(_ name: String) {
        RunLoop.current.run(until: Date().addingTimeInterval(0.65))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "VehicleIdentity-" + name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func capturePrado(_ name: String, preview: XCUIElement, app: XCUIApplication) {
        RunLoop.current.run(until: Date().addingTimeInterval(0.7))
        let closeUp = XCTAttachment(screenshot: preview.screenshot())
        closeUp.name = "PradoReview-" + name + "-Preview"
        closeUp.lifetime = .keepAlways
        add(closeUp)
        let screen = XCTAttachment(screenshot: app.screenshot())
        screen.name = "PradoReview-" + name + "-Screen"
        screen.lifetime = .keepAlways
        add(screen)
    }

    private func togglePradoAccessory(_ id: String, in app: XCUIApplication) {
        let control = app.buttons["pradoAccessory." + id]
        for _ in 0..<3 where !control.isHittable {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.84))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)))
        }
        XCTAssertTrue(control.isHittable, "Prado accessory \(id) is not reachable")
        control.tap()
    }
}
