import XCTest

@MainActor
final class ReceiptManagementUITests: XCTestCase {
    func testHistoricalPriceAndVehicleAssignmentPreserveManualFuelAndTag() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()

        // Explicitly leave this missed drive unassigned.
        app.buttons["drivingVehicle"].tap()
        app.buttons["Assign after drive"].tap()
        let missed = app.buttons["Manually add a trip"]
        XCTAssertTrue(missed.waitForExistence(timeout: 10))
        missed.tap()
        app.textFields["missedKM"].tap()
        app.textFields["missedKM"].typeText("20")
        app.textFields["missedL"].tap()
        app.textFields["missedL"].typeText("2")
        app.buttons["saveMissed"].tap()

        let cost = app.staticTexts["receiptCost"]
        XCTAssertTrue(cost.waitForExistence(timeout: 8))
        XCTAssertEqual(cost.label, "Price needed")

        let historical = app.buttons["Add historical price"]
        reveal(historical, in: app, towardTop: false)
        historical.tap()
        let pumpPrice = app.textFields["Historical price"]
        pumpPrice.tap()
        pumpPrice.typeText("195")
        app.navigationBars["Trip price"].buttons["Save"].tap()
        reveal(cost, in: app, towardTop: true)
        XCTAssertEqual(cost.label, "A$3.90")

        replace("receiptL", with: "3", in: app)
        let tag = app.textFields["receiptTag"]
        tag.tap()
        tag.typeText("School pickup")
        app.buttons["receiptToolbarSave"].tap()
        reveal(cost, in: app, towardTop: true)
        XCTAssertEqual(cost.label, "A$5.85")

        let assignment = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Assign vehicle")).firstMatch
        reveal(assignment, in: app, towardTop: false)
        assignment.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Assign to")).firstMatch.tap()
        app.buttons["City hatch"].tap()
        let preview = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "A$5.55")).firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5), "3 manual litres at the hatch’s 184.9 c/L historical price")
        app.buttons["Confirm assignment"].tap()
        reveal(cost, in: app, towardTop: true)
        XCTAssertEqual(cost.label, "A$5.55")

        let undo = app.buttons["Undo litres override"]
        reveal(undo, in: app, towardTop: false)
        undo.tap()
        reveal(cost, in: app, towardTop: true)
        XCTAssertEqual(cost.label, "A$3.70", "Undo should restore the original 2 entered litres at the assigned car’s price.")

        app.terminate()
        app.launch()
        app.tabBars.buttons["Trips"].tap()
        let saved = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "School pickup", "City hatch")).firstMatch
        reveal(saved, in: app, towardTop: false)
        saved.tap()
        XCTAssertEqual(cost.label, "A$3.70")
        XCTAssertEqual(app.textFields["receiptTag"].value as? String, "School pickup")
    }

    func testReceiptUpdatesBeforeSaveAndSharesNativeImage() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-FuelTraxDemo"]
        app.launchEnvironment["FUELTRAX_TEST_GARAGE"] = UUID().uuidString
        app.launch()
        let journal = app.tabBars.buttons["Trips"]
        XCTAssertTrue(journal.waitForExistence(timeout: 8))
        journal.tap()
        let prado = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Prado", "A$4.21")).firstMatch
        XCTAssertTrue(prado.waitForExistence(timeout: 6))
        prado.tap()
        let cost = app.staticTexts["receiptCost"]
        XCTAssertTrue(cost.waitForExistence(timeout: 6))
        XCTAssertEqual(cost.label, "A$4.21")
        let receipt = XCTAttachment(screenshot: app.screenshot())
        receipt.name = "Phase1 Receipt"
        receipt.lifetime = .keepAlways
        add(receipt)

        app.buttons["shareReceipt"].tap()
        let sheet = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ OR label IN %@", "ActivityListView",
            ["Copy", "Save Image", "Save to Files", "FuelTrax trip receipt", "AirDrop"]
        )).firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 8))
        let sharing = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        sharing.name = "Phase1 Native Receipt Share Sheet"
        sharing.lifetime = .keepAlways
        add(sharing)
        let close = app.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "Cancel", "Dismiss"])).firstMatch
        if close.exists && close.isHittable {
            close.tap()
        } else {
            // The sheet opens at its default detent. A tap above it dismisses the system controller.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        }
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 8))

        replace("receiptL", with: "2.40", in: app)
        XCTAssertEqual(app.staticTexts["receiptEditingCost"].label, "Trip cost, A$4.68")
        replace("receiptKM", with: "24.1", in: app)
        XCTAssertEqual(app.staticTexts["receiptEditingCost"].label, "Trip cost, A$4.68")
        app.buttons["receiptToolbarSave"].tap()
        reveal(cost, in: app, towardTop: true)
        XCTAssertEqual(cost.label, "A$4.68")
        let undo = app.buttons["Undo litres override"]
        reveal(undo, in: app, towardTop: false)
        undo.tap()
        reveal(cost, in: app, towardTop: true)
        XCTAssertEqual(cost.label, "A$4.23")
        let undoDistance = app.buttons["Undo distance override"]
        reveal(undoDistance, in: app, towardTop: false)
        undoDistance.tap()
        reveal(cost, in: app, towardTop: true)
        XCTAssertEqual(cost.label, "A$4.21")

        replace("receiptKM", with: "30", in: app)
        XCTAssertEqual(app.staticTexts["receiptEditingCost"].label, "Trip cost, A$5.27")
        XCTAssertEqual(app.textFields["receiptL"].value as? String, "2.7")
    }

    private func replace(_ id: String, with value: String, in app: XCUIApplication) {
        let field = app.textFields[id]
        field.tap()
        let clear = app.buttons[id + ".clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 4))
        clear.tap()
        let empty = NSPredicate(format: "value == nil OR value IN %@", ["", "Optional"])
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: empty, object: field)], timeout: 4), .completed, "Clearing should leave an empty editor.")
        field.tap()
        XCTAssertTrue(empty.evaluate(with: field), "Refocusing should preserve the empty value.")
        field.typeText(value)
        XCTAssertEqual(field.value as? String, value)
    }

    private func reveal(_ item: XCUIElement, in app: XCUIApplication, towardTop: Bool,
                        file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<7 {
            if item.exists && item.isHittable { return }
            if towardTop { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(item.isHittable, file: file, line: line)
    }
}
