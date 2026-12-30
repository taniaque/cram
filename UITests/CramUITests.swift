import XCTest

final class CramUITests: XCTestCase {
    private let app = XCUIApplication()
    private let coffee = "Coffee, wants the term sheet. Follow up in 2 weeks"
    private let aminaPromise = "Send the repayment figures and a note on the currency hedge."

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments = ["--sample"]
        app.launch()
        XCTAssertTrue(app.staticTexts["list-title"].waitForExistence(timeout: 5), "The main window did not open")
        XCTAssertEqual(app.staticTexts["list-title"].label, "Today")
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    override func record(_ issue: XCTIssue) {
        super.record(issue)
        let picture = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        picture.name = "The window when the test failed"
        picture.lifetime = .deleteOnSuccess
        add(picture)
    }

    func testTypingSearchesInOrderReturnOpensAndEscapeEndsIt() {
        app.typeKey("a", modifierFlags: [])
        waitForValue(app.textFields["Find someone"], "a")
        app.typeKey("m", modifierFlags: [])
        waitForValue(app.textFields["Find someone"], "am")
        XCTAssertTrue(row("Amina Okello").exists)
        XCTAssertFalse(row("Jonas Lindqvist").exists)

        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(row("Amina Okello").isSelected)
        waitForFocus(app.textFields["Find someone"], false)
        app.typeKey(.downArrow, modifierFlags: [])
        XCTAssertTrue(row("Jonas Lindqvist").isSelected, "Return left the keyboard outside the list")

        app.typeKey(.escape, modifierFlags: [])
        waitForValue(app.textFields["Find someone"], "")
        XCTAssertEqual(app.staticTexts["list-title"].label, "Today")
        XCTAssertTrue(row("Amina Okello").exists)
        XCTAssertTrue(row("Mei Tanaka").exists)
    }

    func testSavingACoffeeNoteSetsTheHintStoresItAndUndoTakesItBack() {
        openAminaNote()
        waitForFocus(note("Amina"), true)
        app.textAreas["What happened with Amina?"].typeText(coffee)
        XCTAssertTrue(app.staticTexts["Follow up on Wednesday 13 January"].waitForExistence(timeout: 5))

        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons[coffee].waitForExistence(timeout: 5), "The note is not in the history")
        XCTAssertTrue(app.buttons["Over a meal, 30 Dec, change the date"].waitForExistence(timeout: 5))
        waitForValue(note("Amina"), "")
        waitForValue(app.buttons["Today"], "2 people")
        waitForAbsence(row("Amina Okello"))

        app.typeKey("z", modifierFlags: .command)
        waitForAbsence(app.buttons[coffee])
        waitForValue(app.buttons["Today"], "3 people")
        XCTAssertTrue(row("Amina Okello").exists)
    }

    func testIgnoringTheDateUsesTheOrdinaryFollowUpRule() {
        openAminaNote()
        app.textAreas["What happened with Amina?"].typeText(coffee)
        XCTAssertTrue(app.buttons["Ignore this date"].waitForExistence(timeout: 5))
        app.buttons["Ignore this date"].tap()
        XCTAssertTrue(app.staticTexts["No follow-up from this note"].waitForExistence(timeout: 5))

        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons[coffee].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Follow up on Saturday 30 January"].waitForExistence(timeout: 5),
                      "An ignored date was used instead of the ordinary one-month rule")
        XCTAssertTrue(app.buttons["Over a meal, 30 Dec, change the date"].exists)
        waitForValue(note("Amina"), "")
        waitForValue(app.buttons["Today"], "2 people")
    }

    func testGotInTouchReducesTodaysCountAndTheNoticeUndoesIt() {
        waitForValue(app.buttons["Today"], "3 people")
        app.typeKey("d", modifierFlags: .command)
        waitForValue(app.buttons["Today"], "2 people")
        XCTAssertTrue(app.staticTexts["Saved. Next follow-up 30 Jan"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Got in touch."].exists)
        waitForAbsence(row("Amina Okello"))

        app.buttons["Undo"].tap()
        waitForValue(app.buttons["Today"], "3 people")
        XCTAssertTrue(row("Amina Okello").waitForExistence(timeout: 5))
        waitForAbsence(app.buttons["Got in touch."])
    }

    func testEditingARoleSavesAndEscapeAsksBeforeDiscarding() {
        app.typeKey("e", modifierFlags: .command)
        let editorTitle = app.staticTexts["Edit person"]
        XCTAssertTrue(editorTitle.waitForExistence(timeout: 5))
        replaceText(app.textFields["Role"], with: "Principal investor")
        app.typeKey(.return, modifierFlags: .command)
        waitForAbsence(editorTitle)
        XCTAssertTrue(app.staticTexts["Principal investor, Baobab Growth Fund"].waitForExistence(timeout: 5))

        app.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(editorTitle.waitForExistence(timeout: 5))
        app.textFields["Role"].click()
        app.typeKey("x", modifierFlags: [])
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Discard your changes?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Discard changes"].exists)
    }

    func testAddingAPersonSelectsAndShowsThem() {
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["New person"].waitForExistence(timeout: 5))
        app.textFields["Name"].typeText("Nadia Test")
        app.typeKey(.return, modifierFlags: .command)

        XCTAssertTrue(app.staticTexts["Nadia Test"].waitForExistence(timeout: 5))
        XCTAssertTrue(row("Nadia Test").isSelected)
        XCTAssertEqual(app.staticTexts["list-title"].label, "Everyone")
    }

    func testQuickLogSavesANoteForTheNamedPerson() {
        app.typeKey("l", modifierFlags: [.shift, .command])
        XCTAssertTrue(app.staticTexts["Log a note"].waitForExistence(timeout: 5))
        app.textFields["Person"].typeText("Mei Tanaka: Lunch at the market")
        waitForValue(app.textFields["Person"], "Mei Tanaka")
        waitForValue(note("Note"), "Lunch at the market")
        app.typeKey(.return, modifierFlags: [])
        app.typeKey(.return, modifierFlags: .command)

        XCTAssertTrue(app.staticTexts["Saved for Mei."].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        waitForAbsence(app.staticTexts["Log a note"])
        app.typeKey("3", modifierFlags: .command)
        waitForTitle("Everyone")
        row("Mei Tanaka").tap()
        XCTAssertTrue(app.buttons["Lunch at the market"].waitForExistence(timeout: 5))
    }

    func testQuickLogKeepsAHalfWrittenNoteAfterEscape() {
        openQuickLogFor("Jonas Lindqvist")
        let half = "Coffee next week, still"
        app.textAreas["Note"].typeText(half)
        waitForValue(app.textAreas["Note"], half)
        app.typeKey(.escape, modifierFlags: [])
        waitForAbsence(app.staticTexts["Log a note"])

        app.typeKey("l", modifierFlags: [.shift, .command])
        XCTAssertTrue(app.staticTexts["Log a note"].waitForExistence(timeout: 5))
        waitForValue(app.textFields["Person"], "Jonas Lindqvist")
        waitForValue(app.textAreas["Note"], half)
    }

    func testKeepingAPromiseCanBeUndone() {
        XCTAssertTrue(app.buttons[aminaPromise].waitForExistence(timeout: 5))
        app.buttons["Mark as kept"].tap()
        XCTAssertTrue(app.staticTexts["Promise kept"].waitForExistence(timeout: 5))
        waitForAbsence(app.buttons[aminaPromise])
        XCTAssertTrue(app.buttons["Add what you promised"].waitForExistence(timeout: 5))

        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(app.buttons[aminaPromise].waitForExistence(timeout: 5))
    }

    func testListShortcutsArrowKeysAndSidebarFocus() {
        for (key, title) in [("1", "Today"), ("2", "Upcoming"), ("3", "Everyone")] {
            app.typeKey(key, modifierFlags: .command)
            waitForTitle(title)
            XCTAssertTrue(app.buttons[title].isSelected)
        }

        app.typeKey(.downArrow, modifierFlags: [])
        XCTAssertTrue(row("Jonas Lindqvist").isSelected)
        app.typeKey(.upArrow, modifierFlags: [])
        XCTAssertTrue(row("Amina Okello").isSelected)
        app.typeKey(.leftArrow, modifierFlags: [])
        app.typeKey(.rightArrow, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])
        waitForFocus(note("Amina"), true)
    }

    func testChangingAHistoryTypeAndEditingItsWords() {
        let old = "Call. Likes the structure, worried about currency risk. Asked for repayment figures."
        XCTAssertTrue(app.buttons["Call, change type"].waitForExistence(timeout: 5))
        app.buttons["Call, change type"].click()
        XCTAssertTrue(app.menuItems["Over a meal"].waitForExistence(timeout: 5))
        app.menuItems["Over a meal"].tap()
        XCTAssertTrue(app.buttons["Over a meal, change type"].waitForExistence(timeout: 5))

        app.buttons[old].click()
        XCTAssertTrue(app.textFields["History entry"].waitForExistence(timeout: 5))
        let revised = "Lunch. Discussed the currency hedge."
        replaceText(app.textFields["History entry"], with: revised)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.buttons[revised].waitForExistence(timeout: 5))
        waitForAbsence(app.buttons[old])
    }

    func testMakingAGroupMovingAPersonAndDeletingTheGroupKeepsThem() {
        app.buttons["New group"].tap()
        XCTAssertTrue(app.staticTexts["New group"].waitForExistence(timeout: 5))
        app.textFields["Name"].typeText("Advisers")
        app.typeKey(.return, modifierFlags: .command)
        XCTAssertTrue(app.buttons["Advisers"].waitForExistence(timeout: 5))

        row("Amina Okello").rightClick()
        XCTAssertTrue(app.menuItems["Group"].waitForExistence(timeout: 5))
        app.menuItems["Group"].tap()
        XCTAssertTrue(app.menuItems["Advisers"].waitForExistence(timeout: 5))
        app.menuItems["Advisers"].tap()
        waitForValue(app.buttons["Advisers"], "1 person")
        XCTAssertTrue(row("Amina Okello").exists)

        app.buttons["Advisers"].rightClick()
        app.menuItems["Delete group"].tap()
        XCTAssertTrue(app.staticTexts["Delete Advisers?"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        waitForAbsence(app.buttons["Advisers"])
        XCTAssertTrue(row("Amina Okello").waitForExistence(timeout: 5))
        waitForValue(app.buttons["Everyone"], "7 people")
    }

    func testSettingsOpensAndClosesWithEscapeAndCommandW() {
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Reminders"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.toggles["Follow-up reminders"].exists)
        app.typeKey(.escape, modifierFlags: [])
        waitForAbsence(app.staticTexts["Reminders"])

        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Reminders"].waitForExistence(timeout: 5))
        app.typeKey("w", modifierFlags: .command)
        waitForAbsence(app.staticTexts["Reminders"])
        XCTAssertEqual(app.staticTexts["list-title"].label, "Today")
    }

    private func row(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    private func note(_ label: String) -> XCUIElement {
        app.textAreas[label]
    }

    private func waitForValue(_ element: XCUIElement, _ value: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        waitFor(NSPredicate(format: "value == %@", value), element, file: file, line: line)
    }

    private func waitForFocus(_ element: XCUIElement, _ focused: Bool,
                              file: StaticString = #filePath, line: UInt = #line) {
        waitFor(NSPredicate(format: "hasKeyboardFocus == %@", focused ? "true" : "false"),
                element, file: file, line: line)
    }

    private func waitForTitle(_ title: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        waitFor(NSPredicate(format: "label == %@", title), app.staticTexts["list-title"],
                file: file, line: line)
    }

    private func waitForAbsence(_ element: XCUIElement,
                                file: StaticString = #filePath, line: UInt = #line) {
        waitFor(NSPredicate(format: "exists == false"), element, file: file, line: line)
    }

    private func waitFor(_ predicate: NSPredicate, _ element: XCUIElement,
                         file: StaticString = #filePath, line: UInt = #line) {
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed,
                       "Timed out waiting for \(element): \(predicate.predicateFormat)", file: file, line: line)
    }

    private func replaceText(_ field: XCUIElement, with text: String) {
        field.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeText(text)
        waitForValue(field, text)
    }

    private func openAminaNote() {
        row("Amina Okello").tap()
        app.typeKey(.return, modifierFlags: [])
        waitForFocus(note("What happened with Amina?"), true)
    }

    private func openQuickLogFor(_ name: String) {
        app.typeKey("l", modifierFlags: [.shift, .command])
        XCTAssertTrue(app.staticTexts["Log a note"].waitForExistence(timeout: 5))
        app.textFields["Person"].typeText(name)
        app.typeKey(.return, modifierFlags: [])
        waitForValue(app.textFields["Person"], name)
        waitForFocus(note("Note"), true)
    }
}
