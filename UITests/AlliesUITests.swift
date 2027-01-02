import XCTest

/// Uses the real app with made-up people, by keyboard and mouse, as its owner does.
@MainActor
final class AlliesUITests: XCTestCase {
    private let app = XCUIApplication()
    private let coffee = "Coffee, wants the term sheet. Follow up in 2 weeks"
    private let promise = "Send the repayment figures and a note on the currency hedge."
    // SampleData.day is 30 December 2026; 42 days later is 10 February 2027.
    private let sixWeeksNotice = "Saved. Next follow-up 10 Feb"

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchArguments = ["--sample"]
        app.launch()
        see("list-title", "The main window did not open")
    }

    override func tearDown() async throws {
        if testRun?.hasSucceeded == false {
            keep(XCTAttachment(screenshot: XCUIScreen.main.screenshot()), "screen")
            keep(XCTAttachment(string: app.debugDescription), "elements")
        }
        app.terminate()
    }

    func testTypingSearchesReturnOpensAndEscapeEndsIt() {
        app.typeKey("b", modifierFlags: [])
        app.typeKey("a", modifierFlags: [])
        value(search, "ba")
        title("Search")
        see(row("Amina Okello"))
        gone(row("Mei Tanaka"))

        // Nobody was chosen, so Today is back.
        app.typeKey(.escape, modifierFlags: [])
        title("Wednesday 30 December")
        see(row("Mei Tanaka"))

        app.typeKey("b", modifierFlags: [])
        app.typeKey("a", modifierFlags: [])
        value(search, "ba")
        app.typeKey(.return, modifierFlags: [])
        selected(row("Amina Okello"))
        app.typeKey(.downArrow, modifierFlags: [])
        selected(row("Rafael Costa"))
        app.typeKey(.escape, modifierFlags: [])
        value(search, "")
        title("Everyone")
        selected(row("Rafael Costa"))
    }

    func testFindSomeoneFromToday() {
        app.typeKey("f", modifierFlags: .command)
        title("Everyone")
        app.typeKey(.escape, modifierFlags: [])
        title("Wednesday 30 December")

        app.typeKey("f", modifierFlags: .command)
        title("Everyone")
        app.typeText("mei")
        value(search, "mei")
        app.typeKey(.escape, modifierFlags: [])
        title("Wednesday 30 December")
    }

    func testAShortcutLeavesTheNoteBehind() {
        row("Mei Tanaka").click()
        app.typeText("Lunch")
        value(note, "Lunch")
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        app.typeText("costa")
        value(search, "costa")
        see(row("Rafael Costa"))
    }

    func testANoteOnTodayKeepsItsKeys() {
        row("Amina Okello").click()
        see(note)
        app.typeText("Lunch")
        app.typeKey(.return, modifierFlags: [])
        app.typeText("Tea")
        app.typeKey(.leftArrow, modifierFlags: [])
        app.typeKey(.upArrow, modifierFlags: [])
        app.typeText("x")
        value(note, "Luxnch\nTea")
        selected(row("Amina Okello"))
    }

    func testLettersTypedFastOnTodayAllReachTheSearch() {
        app.typeText("costa")
        value(search, "costa")
        see(row("Rafael Costa"))
        app.typeText("x")
        value(search, "costax")
    }

    func testDestinationShortcutsClearSearch() {
        app.typeKey("f", modifierFlags: .command)
        app.typeText("mei")
        value(search, "mei")
        app.typeKey("2", modifierFlags: .command)
        title("Upcoming")
        value(search, "")

        app.typeText("mei")
        value(search, "mei")
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        value(search, "")

        app.typeText("mei")
        value(search, "mei")
        app.typeKey("1", modifierFlags: .command)
        title("Wednesday 30 December")
        gone(search)
    }

    func testDueKeepsAPersonChosenFromNoteResults() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        element("Due").click()
        title("Everyone")
        search.click()
        app.typeText("rural finance")
        value(search, "rural finance")
        see("In your notes")
        row("Rafael Costa").click()
        see("What happened with Rafael?")
        element("Clear search").click()
        value(search, "")
        see("What happened with Rafael?")
    }

    func testANoteSavedOnTodayMovesThePersonToInTouchToday() {
        value(sidebar("Today"), "3 people")
        row("Amina Okello").click()
        see(note)
        app.typeText(coffee)
        value(note, coffee)
        see("Follow up on Wednesday 13 January")

        app.typeKey(.return, modifierFlags: .command)
        // She is gone from "Talk to" and stands under "In touch today".
        value(sidebar("Today"), "2 people")
        see(done("Amina Okello"))
        see(app.buttons["Undo"].firstMatch, "The note box is gone, so the window confirms the note")
        app.typeKey("z", modifierFlags: .command)
        value(sidebar("Today"), "3 people")
        gone(done("Amina Okello"))
        see(row("Amina Okello"))
    }

    func testTodayWorksWithTheKeyboardAlone() {
        app.typeKey(.downArrow, modifierFlags: [])
        selected(row("Amina Okello"))
        app.typeKey(.return, modifierFlags: [])
        see(note)
        app.typeText(coffee)
        value(note, coffee)
        app.typeKey(.return, modifierFlags: .command)
        value(sidebar("Today"), "2 people")
        see(done("Amina Okello"))
        gone(note)
        // Saving gives the list the keyboard back, so the next arrow chooses Jonas.
        app.typeKey(.downArrow, modifierFlags: [])
        selected(row("Jonas Lindqvist"))
    }

    func testTheGotInTouchButtonLogsAPerson() {
        gotInTouch("Amina Okello")
        value(sidebar("Today"), "2 people")
        see(done("Amina Okello"))
        see("Saved. Next follow-up 30 Jan")
    }

    func testTheNoteBoxOffersGotInTouchOnlyWhileNothingIsWritten() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        // Amina's newest entry is from 24 days ago, so today is not noted yet.
        row("Amina Okello").click()
        see("What happened with Amina?")
        let quiet = app.buttons["Got in touch with Amina Okello"].firstMatch
        see(quiet)
        note.click()
        app.typeText("Lunch")
        see(app.buttons["Save"].firstMatch)
        gone(quiet)
        app.typeKey("a", modifierFlags: .command)
        app.typeKey(.delete, modifierFlags: [])
        value(note, "")
        see(quiet)
        app.typeText("Lunch")
        app.typeKey(.return, modifierFlags: .command)
        // The note is from today now, so the quiet choice stays away.
        gone(quiet)
        scrollToHistory()
        see("Lunch")
    }

    func testACardOpensTheFullProfile() {
        let birthday = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Leo turns 2'")).firstMatch
        see(birthday)
        scrollTo(birthday)
        birthday.click()
        inPopover("Open full profile").click()
        see("Back to Today")
        see("What happened with Amina?")
        app.typeKey(.escape, modifierFlags: [])
        title("Wednesday 30 December")
    }

    func testACircleInTheWeekOpensItsCard() {
        let rafael = app.buttons.matching(NSPredicate(
            format: "label == 'Rafael Costa' AND identifier == 'week-circle'"
        )).firstMatch
        see(rafael)
        rafael.click()
        see(inPopover("Open full profile"))
    }

    func testAPageOpenedFromTodayScrollsWithTheKeyboard() {
        app.typeKey(.downArrow, modifierFlags: [])
        selected(row("Amina Okello"))
        app.typeKey(.return, modifierFlags: .command)
        see("Back to Today")
        let brief = element("Before you meet")
        see(brief)
        let before = brief.frame.minY
        app.typeKey(.pageDown, modifierFlags: [])
        var now = before
        for _ in 0..<20 where now >= before {
            usleep(200_000)
            now = brief.frame.minY
        }
        XCTAssertLessThan(now, before)
        app.typeKey(.home, modifierFlags: [])
        for _ in 0..<20 where now < before {
            usleep(200_000)
            now = brief.frame.minY
        }
        XCTAssertEqual(now, before)
    }

    func testAHelloCardSetsAFollowUpAndLeavesWorthAHello() {
        // A card's label also holds when you last spoke and what was said.
        let grace = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Grace Nakato")).firstMatch
        scrollTo(grace)
        grace.click()
        see(inPopover("Open full profile"))
        inPopover("In a week").click()
        // With a follow-up she is no longer a candidate, so her card and its popover go away.
        gone(grace)
        value(sidebar("Upcoming"), "3 people")
    }

    func testDontSuggestKeepsSomebodyOutOfWorthAHello() {
        // The cards stand below the edge of the window and exist only once they are scrolled into view.
        let daniel = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Daniel Mensah")).firstMatch
        let grace = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Grace Nakato")).firstMatch
        // The heading in the list has the same words, but is no button.
        let quietLine = app.buttons["Not suggested"].firstMatch
        scrollTo(daniel)
        app.typeKey("3", modifierFlags: .command)
        row("Daniel Mensah").click()
        scrollTo("Set a follow-up")
        element("Set a follow-up").click()
        inPopover("Don’t suggest").click()
        see(quietLine)
        see("Not suggested any more.")
        app.typeKey("1", modifierFlags: .command)
        title("Wednesday 30 December")
        scrollTo(grace)
        gone(daniel)
        app.typeKey("z", modifierFlags: .command)
        see(daniel)
        // The menu does the same, and the page turns it round.
        app.typeKey("3", modifierFlags: .command)
        row("Daniel Mensah").click()
        app.menuBarItems["People"].firstMatch.click()
        app.menuItems["Don’t suggest"].firstMatch.click()
        see(quietLine)
        element("Suggest again").click()
        see(app.buttons["Set a follow-up"].firstMatch)
    }

    func testAnIgnoredDateIsNotUsed() {
        row("Amina Okello").click()
        see(note)
        app.typeText(coffee)
        element("Ignore this date").click()
        see("No follow-up from this note")
        element("Save").click()
        gone(element("Follow up on Wednesday 13 January"))

        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Amina Okello").click()
        scrollToHistory()
        see(coffee)
    }

    func testDownContinuesWhereTheLeftLineStood() {
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.downArrow, modifierFlags: [])
        selected(row("Jonas Lindqvist"))
        app.typeKey("d", modifierFlags: .command)
        value(sidebar("Today"), "2 people")
        app.typeKey(.downArrow, modifierFlags: [])
        selected(row("Mei Tanaka"))
    }

    func testTodayKeepsItsPartsInOrder() {
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey("d", modifierFlags: .command)
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey("d", modifierFlags: .command)
        value(sidebar("Today"), "1 person")
        let talk = element("Talk to")
        let hello = element("Worth a hello")
        let birthdays = element("Birthdays")
        let touched = element("In touch today")
        see(talk)
        see(hello)
        see(birthdays)
        see(touched)
        XCTAssertLessThan(talk.frame.minY, hello.frame.minY)
        XCTAssertLessThan(hello.frame.minY, birthdays.frame.minY)
        XCTAssertLessThan(birthdays.frame.minY, touched.frame.minY)
    }

    func testGotInTouchAndUndoInTheNotice() {
        value(sidebar("Today"), "3 people")
        app.typeKey(.downArrow, modifierFlags: [])
        selected(row("Amina Okello"))
        app.typeKey("d", modifierFlags: .command)
        value(sidebar("Today"), "2 people")
        see("Saved. Next follow-up 30 Jan")
        app.buttons["Undo"].firstMatch.click()
        gone(app.buttons["Undo"].firstMatch)
        value(sidebar("Today"), "3 people")
        see(row("Amina Okello"))
    }

    func testEditingAPersonAndDiscarding() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        app.typeKey("e", modifierFlags: .command)
        see("Edit person")
        replaceText(app.textFields["Role"], with: "Principal investor")
        app.typeKey(.return, modifierFlags: .command)
        gone(element("Edit person"))
        see("Principal investor, Baobab Growth Fund")

        app.typeKey("e", modifierFlags: .command)
        see("Edit person")
        replaceText(app.textFields["Role"], with: "Someone else")
        // macOS keeps an app open while a sheet is, so ⌘Q loses nothing.
        app.typeKey("q", modifierFlags: .command)
        value(app.textFields["Role"], "Someone else")
        app.typeKey(.escape, modifierFlags: [])
        see("Discard your changes?")
        element("Discard changes").click()
        gone(element("Edit person"))
        see("Principal investor, Baobab Growth Fund")
    }

    func testABirthdayAddedInTheEditorAppearsAndUndoRemovesIt() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Rafael Costa").click()
        app.typeKey("e", modifierFlags: .command)
        see("Edit person")
        let day = app.textFields["Day"].firstMatch
        see(day)
        if !day.isHittable {
            app.sheets.firstMatch.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -300)
        }
        replaceText(day, with: "15")
        see("A birthday needs a day and a month.")
        let month = app.menuButtons["Month, Month"].firstMatch
        see(month)
        month.click()
        app.menuItems["January"].firstMatch.click()
        replaceText(app.textFields["Year"], with: "1990")
        app.typeKey(.return, modifierFlags: .command)
        gone(element("Edit person"))
        see("Friday 15 January, turns 37")
        app.buttons["Undo"].firstMatch.click()
        gone(element("Friday 15 January, turns 37"))
    }

    func testABirthdayTodayLeavesTalkToAfterGotInTouch() {
        see("Turns 38 today")
        // Only the waiting line has the organisation in its label; the line in touch does not.
        let waiting = app.buttons["Mei Tanaka, Harbour Textiles"].firstMatch
        see(waiting)
        gotInTouch("Mei Tanaka")
        value(sidebar("Today"), "2 people")
        gone(waiting)
        see(done("Mei Tanaka"))
        see("In touch today")
    }

    func testTheFirstScreenAsksForPeopleAndSuggestsThemAtOnce() {
        app.terminate()
        app.launchArguments = ["--sample", "--empty"]
        app.launch()
        see("Who would you like to hear from more often?")
        app.buttons["Add someone"].firstMatch.click()
        see("New person")
        app.typeText("Nadia Test")
        app.typeKey(.return, modifierFlags: .command)
        title("Everyone")
        app.typeKey("1", modifierFlags: .command)
        see("Worth a hello")
        gone(element("Who would you like to hear from more often?"))
    }

    func testANewPersonIsShown() {
        app.typeKey("n", modifierFlags: .command)
        see("New person")
        app.typeText("Nadia Test")
        value(app.textFields["Name"], "Nadia Test")
        app.typeKey(.return, modifierFlags: .command)
        title("Everyone")
        selected(row("Nadia Test"))
    }

    func testAQuickNoteForANamedPerson() {
        app.typeKey("l", modifierFlags: [.shift, .command])
        see("Log a note")
        app.typeText("Mei Tanaka: Lunch at the market")
        value(app.textViews["Note"], "Lunch at the market")
        app.typeKey(.return, modifierFlags: .command)
        gone(element("Log a note"))

        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Mei Tanaka").click()
        scrollToHistory()
        see("Lunch at the market")
    }

    func testAQuickNoteSurvivesEscape() {
        app.typeKey("l", modifierFlags: [.shift, .command])
        see("Log a note")
        app.typeText("Jonas Lindqvist")
        app.typeKey(.return, modifierFlags: [])
        app.typeText("Coffee next week, still")
        value(app.textViews["Note"], "Coffee next week, still")
        app.typeKey(.escape, modifierFlags: [])
        gone(element("Log a note"))

        app.typeKey("l", modifierFlags: [.shift, .command])
        see("Log a note")
        see("Jonas Lindqvist")
        value(app.textViews["Note"], "Coffee next week, still")
    }

    func testAPromiseIsKeptAndComesBack() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Amina Okello").click()
        see(promise)
        element("Kept").click()
        see("Promise kept")
        gone(element(promise))
        see("Add what you promised")
        app.typeKey("z", modifierFlags: .command)
        see(promise)
    }

    func testTheKeyboardReachesEveryList() {
        for (key, name) in [("2", "Upcoming"), ("3", "Everyone"), ("1", "Wednesday 30 December")] {
            app.typeKey(key, modifierFlags: .command)
            title(name)
        }
        // On Today the arrow keys walk "Talk to"; ⌘Return opens the page inside Today.
        app.typeKey(.downArrow, modifierFlags: [])
        selected(row("Amina Okello"))
        app.typeKey(.downArrow, modifierFlags: [])
        selected(row("Jonas Lindqvist"))
        app.typeKey(.return, modifierFlags: .command)
        see("Back to Today")
        app.typeKey(.escape, modifierFlags: [])
        selected(row("Jonas Lindqvist"))
        app.typeKey(.return, modifierFlags: [])
        app.typeText("Hello")
        value(note, "Hello")
        app.typeKey(.escape, modifierFlags: [])
        app.typeKey(.escape, modifierFlags: [])
        gone(note)
        app.typeKey(.leftArrow, modifierFlags: [])
        app.typeKey(.downArrow, modifierFlags: [])
        title("Upcoming")
        value(sidebar("Upcoming"), "2 people")
        see(row("Rafael Costa"))
        see(row("Sofie Maas"))
        gone(row("Daniel Mensah"))
        gone(row("Priti Sharma"))
        app.typeKey(.rightArrow, modifierFlags: [])
        app.typeKey(.downArrow, modifierFlags: [])
        selected(row("Sofie Maas"))
        app.typeKey(.return, modifierFlags: [])
        app.typeText("Hello")
        value(note, "Hello")
    }

    func testTheSentenceTellsWhoYouWereInTouchWith() {
        for (name, remaining) in [("Amina Okello", "2 people"), ("Jonas Lindqvist", "1 person"), ("Mei Tanaka", "")] {
            gotInTouch(name)
            value(sidebar("Today"), remaining)
        }
        // Rafael's sample history already holds an entry from today.
        let words = "You were in touch with four people today."
        see(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", words, words)).firstMatch)
    }

    func testAnEntryIsCorrected() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Amina Okello").click()
        scrollToHistory()
        element("Call, change type").click()
        app.menuItems["Over a meal"].firstMatch.click()
        see("Over a meal, 6 Dec, change the date")

        app.buttons["Met at a conference dinner. Offered to introduce her credit lead."].firstMatch.click()
        let field = app.textFields["History entry"]
        see(field)
        replaceText(field, with: "Met at a dinner in Nairobi.")
        app.typeKey(.return, modifierFlags: [])
        gone(field)
        see("Met at a dinner in Nairobi.")
    }

    func testAGroupIsMadeFilledAndDeleted() {
        element("New group").click()
        app.typeText("Advisers")
        app.typeKey(.return, modifierFlags: .command)
        see(sidebar("Advisers"))

        row("Amina Okello").rightClick()
        see(app.menuItems["Group"].firstMatch)
        app.menuItems["Group"].firstMatch.hover()
        // The line at the bottom leaves after six seconds, and the submenu would close with it.
        sleep(7)
        see("Saved.")
        XCTAssertTrue(app.menuItems["Group"].firstMatch.menuItems["Advisers"].firstMatch.isHittable, "The submenu closed by itself")
        choose("Advisers", in: "Group")
        value(sidebar("Advisers"), "1 person")

        sidebar("Advisers").rightClick()
        // The menu bar has one of this name too, which is off while no group is open.
        let delete = app.windows.menuItems["Delete group"].firstMatch
        see(delete)
        delete.click()
        see("Delete Advisers?")
        app.sheets.buttons["Delete"].firstMatch.click()
        gone(sidebar("Advisers"))
        value(sidebar("Everyone"), "8 people")
    }

    func testAFamilyMemberIsAddedFoundAndRemoved() {
        let familyNote = "Loves painting"
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Amina Okello").click()
        scrollToFamily()
        element("Add family").click()
        see(inPopover("Name"))
        let name = familyField("Name")
        name.click()
        app.typeText("Nia")
        app.typeKey(.return, modifierFlags: [])
        gone(familyField("Name"))
        let added = familyLine("Nia, child")
        see(added)

        added.click()
        see(inPopover("Name"))
        let note = familyField("Note")
        note.click()
        app.typeText(familyNote)
        inPopover("Save").click()
        gone(familyField("Name"))
        see(row("Nia"))
        XCTAssertTrue(row("Nia").label.contains(familyNote), "The note belongs to Nia's family line")

        search.click()
        app.typeText("Nia")
        value(search, "Nia")
        title("Search")
        let notesHeading = element("In your notes")
        see(notesHeading)
        let amina = row("Amina Okello")
        see(amina)
        XCTAssertGreaterThan(amina.frame.minY, notesHeading.frame.maxY, "Amina is listed under her notes")

        amina.click()
        scrollToFamily()
        row("Nia").click()
        see(inPopover("Name"))
        inPopover("Remove").click()
        gone(row("Nia"))

        app.typeKey("z", modifierFlags: .command)
        see(row("Nia"))
        XCTAssertTrue(row("Nia").label.contains(familyNote), "Undo brings back Nia's note too")
    }

    func testClickingAwayKeepsTheFamilyMember() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Rafael Costa").click()
        see("What happened with Rafael?")
        scrollToFamily()
        element("Add family").click()
        let name = familyField("Name")
        see(inPopover("Name"))
        name.click()
        app.typeText("Nia")
        clickAwayFromPopover()
        gone(familyField("Name"))
        let added = familyLine("Nia, child")
        see(added)

        // Escape still leaves without saving.
        added.click()
        see(inPopover("Name"))
        replaceText(familyField("Name"), with: "Someone else")
        familyField("Note").click()
        app.typeKey(.escape, modifierFlags: [])
        gone(familyField("Name"))
        see(familyLine("Nia, child"))
        gone(familyLine("Someone else, child"))
    }

    func testClickingAwayKeepsTheNameWithoutHalfABirthday() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Rafael Costa").click()
        see("What happened with Rafael?")
        scrollToFamily()
        element("Add family").click()
        let name = familyField("Name")
        see(inPopover("Name"))
        name.click()
        app.typeText("Nia")
        // A day without a month is half a birthday: the name is still kept, the birthday is not.
        replaceText(familyField("Day"), with: "15")
        clickAwayFromPopover()
        gone(familyField("Name"))
        see(familyLine("Nia, child"))
    }

    func testEscapeCancelsTheFamilyEditorWithoutAFocusedField() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Rafael Costa").click()
        see("What happened with Rafael?")
        scrollToFamily()
        element("Add family").click()
        let name = familyField("Name")
        see(inPopover("Name"))
        name.click()
        app.typeText("Nia")
        // The menu leaves no field with the keyboard, so Escape must still cancel, not save.
        let relation = app.menuButtons["Relation, Child"].firstMatch
        see(relation)
        relation.click()
        app.menuItems["Partner"].firstMatch.click()
        app.typeKey(.escape, modifierFlags: [])
        gone(familyField("Name"))
        gone(familyLine("Nia, partner"))
        gone(familyLine("Nia, child"))
        see("Add family")
    }

    func testClickingAwayKeepsWhoIntroducedYou() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Rafael Costa").click()
        see("What happened with Rafael?")
        scrollTo("Add who introduced you")
        element("Add who introduced you").click()
        let name = familyField("Name")
        see(name)
        name.click()
        app.typeText("Nadia Test")
        clickAwayFromPopover()
        gone(name)
        let added = element("Nadia Test")
        see(added)

        // Escape still leaves without saving.
        added.click()
        see(inPopover("Name"))
        replaceText(familyField("Name"), with: "Someone else")
        app.typeKey(.escape, modifierFlags: [])
        gone(familyField("Name"))
        see("Nadia Test")
        gone(element("Someone else"))
    }

    func testAContactAsFamilyOpensTheirPage() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Amina Okello").click()
        scrollToFamily()
        element("Add family").click()
        see(inPopover("Name"))
        let name = familyField("Name")
        name.click()
        app.typeText("Jon")
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])
        value(name, "Jonas Lindqvist")
        gone(familyField("Note"))
        app.typeKey(.return, modifierFlags: [])
        gone(familyField("Name"))

        familyLine("Jonas Lindqvist, child").click()
        selected(row("Jonas Lindqvist"))
        see("What happened with Jonas?")
        scrollToFamily()
        see(familyLine("Amina Okello, parent"))
    }

    func testAnIntroductionStandsOnBothPages() {
        let words = "Introduced her to Rafael over coffee"
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Amina Okello").click()
        note.click()
        app.typeText(words)
        see("Also on Rafael Costa’s page")
        app.typeKey(.return, modifierFlags: .command)
        gone(element("Also on Rafael Costa’s page"))

        scrollToHistory()
        see(words)
        linked("Rafael Costa").click()
        selected(row("Rafael Costa"))
        see("What happened with Rafael?")
        scrollToHistory()
        see(words)
        see(linked("Amina Okello"))

        app.typeKey("z", modifierFlags: .command)
        gone(element(words))
        row("Amina Okello").click()
        see("What happened with Amina?")
        scrollToHistory()
        see("Introduced by Jonas over email.")
        gone(element(words))
    }

    func testAnIgnoredIntroductionStaysOnOnePage() {
        let words = "Introduced her to Rafael over coffee"
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Amina Okello").click()
        note.click()
        app.typeText(words)
        element("Keep the note off Rafael Costa’s page").click()
        see("Not on Rafael Costa’s page")
        element("Save").click()
        scrollToHistory()
        see(words)
        row("Rafael Costa").click()
        see("What happened with Rafael?")
        scrollToHistory()
        see("Dinner with colleagues. Agreed to compare their credit checklist.")
        gone(element(words))
    }

    func testWhoIntroducedTheOwnerIsKeptFromTheNote() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Mei Tanaka").click()
        note.click()
        app.typeText("Lunch. Jonas introduced us")
        see("Jonas Lindqvist introduced you to Mei Tanaka")
        element("Don’t keep who introduced you").click()
        see("Not kept as an introduction")
        element("Keep who introduced you").click()
        gone(element("Not kept as an introduction"))
        app.typeKey(.return, modifierFlags: .command)
        scrollTo("Met through")
        see("Met through")
        see(linked("Jonas Lindqvist"))
        linked("Jonas Lindqvist").click()
        selected(row("Jonas Lindqvist"))
        scrollTo("Introduced you to")
        see(linked("Mei Tanaka"))
    }

    func testWhoIntroducedSomeoneIsAddedAndOpens() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Mei Tanaka").click()
        scrollTo("Add who introduced you")
        element("Add who introduced you").click()
        let name = familyField("Name")
        see(name)
        app.typeText("Raf")
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])
        value(name, "Rafael Costa")
        app.typeKey(.return, modifierFlags: [])
        gone(name)

        linked("Rafael Costa").click()
        selected(row("Rafael Costa"))
        see("What happened with Rafael?")
        scrollTo("Introduced you to")
        see(linked("Mei Tanaka"))
    }

    func testEscapeLeavesTheImport() {
        app.menuBarItems["File"].firstMatch.click()
        app.menuItems["Import…"].firstMatch.click()
        see("Bring in the people you already know")
        app.typeKey(.escape, modifierFlags: [])
        gone(element("Bring in the people you already know"))
    }

    func testTabLeavesALongText() {
        app.typeKey("n", modifierFlags: .command)
        see("New person")
        let cares = app.textViews["Cares about"], promised = app.textViews["You promised"]
        see(cares)
        app.sheets.firstMatch.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -500)
        cares.click()
        app.typeText("Open archives")
        app.typeKey(.tab, modifierFlags: [])
        app.typeText("Old maps")
        value(promised, "Old maps")
        value(cares, "Open archives")
        app.typeKey(.tab, modifierFlags: .shift)
        app.typeText("!")
        value(cares, "Open archives!")
    }

    func testSettingsOpenAndClose() {
        for (key, modifiers) in [(XCUIKeyboardKey.escape.rawValue, XCUIElement.KeyModifierFlags()), ("w", .command)] {
            app.typeKey(",", modifierFlags: .command)
            see("Reminders for follow-ups and birthdays")
            app.typeKey(key, modifierFlags: modifiers)
            gone(element("Reminders for follow-ups and birthdays"))
        }
        title("Wednesday 30 December")
    }

    func testNoReplyEndsWithTheNextAnswer() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Sofie Maas").click()
        element("No reply?").click()
        element("No reply").click()
        title("Everyone")
        see(row("Sofie Maas"))
        gone(row("Amina Okello"))
        element("They replied").click()
        // An empty list is read as one sentence: the title, then the explanation.
        see(app.windows.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH 'Everybody has replied' OR value BEGINSWITH 'Everybody has replied'"
        )).firstMatch)
        gone(row("Sofie Maas"))
    }

    func testARhythmPlansTheNextFollowUp() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        let priti = row("Priti Sharma")
        scrollTo(priti)
        priti.click()
        see("Set a follow-up")
        chooseRhythm("Every 3 months")

        let rhythm = element("Rhythm, every 3 months")
        see(rhythm)
        gone(element("Set a follow-up"))
        let planned = app.buttons.matching(NSPredicate(
            format: "label BEGINSWITH 'Follow up'"
        )).firstMatch
        see(planned, "Choosing a rhythm did not plan a follow-up")
        app.typeKey("z", modifierFlags: .command)
        see("Set a follow-up")
        see("Rhythm, set a rhythm")
    }

    func testGotInTouchFollowsTheRhythm() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        let amina = row("Amina Okello")
        scrollTo(amina)
        amina.click()
        chooseRhythm("Every 6 weeks")
        app.typeKey("d", modifierFlags: .command)
        see(sixWeeksNotice)
        scrollToHistory()
        see("Got in touch.")
        see("Follow up on Wednesday 10 February")
    }

    func testTheShortcutOpensAQuickNoteOverAnotherApp() {
        let finder = XCUIApplication(bundleIdentifier: "com.apple.finder")
        finder.activate()
        finder.typeKey("l", modifierFlags: [.control, .command])

        let panel = quickNotePanel()
        see(panel)
        see(inPanel(panel, "Log a note"))
        let person = panel.textFields["Person"].firstMatch
        see(person)
        person.click()
        app.typeText("Grace Nakato")
        value(person, "Grace Nakato")
        let suggestion = panel.buttons.matching(NSPredicate(
            format: "label BEGINSWITH 'Grace Nakato'"
        )).firstMatch
        see(suggestion)
        app.typeKey(.return, modifierFlags: [])
        let note = panel.textViews["Note"].firstMatch
        see(note)
        app.typeText("Tea after the survey")
        value(note, "Tea after the survey")
        app.typeKey(.return, modifierFlags: .command)
        gone(inPanel(panel, "Log a note"))

        app.activate()
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        let grace = row("Grace Nakato")
        scrollTo(grace)
        grace.click()
        scrollToHistory()
        see("Tea after the survey")
    }

    func testUndoGoesOnAfterTheWindowWasClosed() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        let amina = row("Amina Okello")
        see(amina)
        amina.click()
        app.typeKey("d", modifierFlags: .command)
        see("Saved. Next follow-up 30 Jan")
        app.menuBarItems["People"].firstMatch.click()
        app.menuItems["Delete person…"].firstMatch.click()
        // The question is a dialog of its own, outside the windows.
        see(app.buttons["Delete"].firstMatch)
        app.buttons["Delete"].firstMatch.click()
        gone(row("Amina Okello"))

        app.typeKey("w", modifierFlags: .command)
        gone(element("list-title"))
        // Asked of this menu alone, because the Apple menu names Allies among the recent items.
        let menu = app.menuBarItems["Window"].firstMatch
        menu.click()
        menu.menuItems["Allies"].firstMatch.click()
        title("Everyone")
        app.typeKey("z", modifierFlags: .command)
        see(row("Amina Okello"))
        // One step at a time: the note from before the deletion is still there.
        row("Amina Okello").click()
        scrollToHistory()
        see("Got in touch.")
    }

    func testAClosedWindowOpensForWhatIsShownInIt() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        row("Amina Okello").click()
        app.typeKey("w", modifierFlags: .command)
        gone(element("list-title"))
        // Nothing is noted for somebody who cannot be seen.
        app.typeKey("d", modifierFlags: .command)

        app.typeKey("n", modifierFlags: .command)
        see("New person")
        app.typeKey(.escape, modifierFlags: [])
        gone(element("New person"))
        title("Everyone")
        app.typeKey("d", modifierFlags: .command)
        see("Saved. Next follow-up 30 Jan")
        app.typeKey("z", modifierFlags: .command)
        scrollToHistory()
        see("Introduced by Jonas over email.")
        gone(element("Got in touch."))

        app.typeKey("w", modifierFlags: .command)
        gone(element("list-title"))
        app.typeKey("1", modifierFlags: .command)
        title("Wednesday 30 December")
    }

    /// After a crash macOS brings windows back as they were, and here the window was closed.
    func testTheWindowIsThereAfterAHardStop() {
        closeTheWindowAndStop()
        // For the log: whether macOS still leaves the window away without the setting in `Start`.
        app.launchArguments = ["--sample", "-ApplePersistenceIgnoreState", "NO"]
        app.launch()
        let isThere = element("list-title").waitForExistence(timeout: 5)
        keep(XCTAttachment(string: ""), "without the setting the window is \(isThere ? "there" : "missing")")
        if isThere { closeTheWindowAndStop() } else { app.terminate() }

        app.launchArguments = ["--sample"]
        app.launch()
        see("list-title", "Allies opened without its window")
    }

    private func closeTheWindowAndStop() {
        app.typeKey("w", modifierFlags: .command)
        gone(element("list-title"))
        // macOS writes down which windows are open a moment later.
        sleep(3)
        app.terminate()
    }

    // MARK: Finding and waiting

    private func chooseRhythm(_ title: String) {
        app.menuBarItems["People"].firstMatch.click()
        choose(title, in: "Rhythm")
    }

    /// Goes through the submenu with the keys.
    private func choose(_ title: String, in submenu: String) {
        let parent = app.menuItems[submenu].firstMatch
        let item = parent.menuItems[title].firstMatch
        see(parent)
        parent.hover()
        see(item)
        app.typeKey(.rightArrow, modifierFlags: [])
        for _ in 0..<12 where !item.isSelected { app.typeKey(.downArrow, modifierFlags: []) }
        XCTAssertTrue(item.isSelected, "“\(title)” cannot be reached in “\(submenu)”")
        app.typeKey(.return, modifierFlags: [])
    }

    /// The non-activating panel is exposed as a dialog on some systems and a window on others.
    private func quickNotePanel() -> XCUIElement {
        let title = NSPredicate(format: "label == 'Quick note' OR title == 'Quick note'")
        let dialog = app.dialogs.matching(title).firstMatch
        if dialog.waitForExistence(timeout: 5) { return dialog }
        return app.windows.matching(title).firstMatch
    }

    private func inPanel(_ panel: XCUIElement, _ words: String) -> XCUIElement {
        panel.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ OR title == %@ OR value == %@ OR identifier == %@",
            words, words, words, words
        )).firstMatch
    }

    private var search: XCUIElement { app.textFields["Find someone"].firstMatch }
    private var note: XCUIElement {
        app.textViews.matching(NSPredicate(format: "label BEGINSWITH 'What happened'")).firstMatch
    }

    private func sidebar(_ name: String) -> XCUIElement { app.buttons[name].firstMatch }

    /// A person in the list. Its words are the name, the organisation and when to talk next.
    private func row(_ name: String) -> XCUIElement {
        // A circle in the week has the same name, but is not a line.
        app.buttons.matching(NSPredicate(
            format: "(label == %@ OR label BEGINSWITH %@) AND identifier != 'week-circle'", name, name + ", "
        )).firstMatch
    }

    /// On Today, "Got in touch" takes two clicks: one on the line to open its note box, one in the
    /// box. The two buttons share a label, but the line's is hidden while the box is open.
    private func gotInTouch(_ name: String) {
        let label = "Got in touch with \(name)"
        let line = app.buttons[label].firstMatch
        see(line)
        scrollTo(line)
        line.click()
        see(note)
        // The box opens below the line, which can stand near the bottom of the screen.
        let box = app.buttons[label].firstMatch
        scrollTo(box)
        box.click()
    }

    /// A line under "In touch today": the name, what was written and the next day.
    private func done(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS ', Next '", name + ", ")).firstMatch
    }

    /// The history is drawn once it comes near the screen, and the screen of the build Mac is small.
    private func scrollToHistory() {
        app.windows["main"].scrollViews.element(boundBy: 2).scroll(byDeltaX: 0, deltaY: -900)
    }

    private func scrollToFamily() { scrollTo("Add family") }

    /// Brings a line of the page into reach.
    private func scrollTo(_ words: String) {
        let found = element(words)
        see(found)
        if !found.isHittable {
            app.windows["main"].scrollViews.element(boundBy: 2).scroll(byDeltaX: 0, deltaY: -400)
        }
    }

    /// A name on a page that opens another page. In the list the same name is a longer line.
    private func linked(_ name: String) -> XCUIElement {
        app.windows["main"].scrollViews.element(boundBy: 2).descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR title == %@", name, name)).firstMatch
    }

    /// Today has one scrolling view; bring a line near the bottom into reach before clicking it.
    private func scrollTo(_ found: XCUIElement) {
        let window = app.windows["main"]
        if !found.exists || !window.frame.contains(found.frame) {
            window.scrollViews.element(boundBy: 1).scroll(byDeltaX: 0, deltaY: -500)
        }
        see(found)
    }

    /// A family line's combined label holds its name, relation and note. A contact's line is a link.
    private func familyLine(_ label: String) -> XCUIElement {
        app.windows.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// A click on the page beside a popover: the quiet "Before you meet" heading changes nothing
    /// and, like empty space, closes the popover. No fixed sleep: the helpers wait for it to go.
    private func clickAwayFromPopover() {
        let heading = element("Before you meet")
        scrollTo(heading)
        heading.click()
        gone(app.popovers.firstMatch)
    }

    /// A popover can be its own window or a child of the main window.
    private func inPopover(_ words: String) -> XCUIElement {
        let predicate = NSPredicate(
            format: "label == %@ OR title == %@ OR value == %@ OR identifier == %@", words, words, words, words
        )
        let found = app.popovers.descendants(matching: .any).matching(predicate).firstMatch
        return found.waitForExistence(timeout: 5) ? found : element(words)
    }

    private func familyField(_ label: String) -> XCUIElement {
        let popover = app.popovers.firstMatch
        let fields = popover.exists ? popover.textFields : app.textFields
        return fields[label].firstMatch
    }

    /// Anything with these words in a window: the menus hold some of them too.
    /// SwiftUI gives some of them as a label, some as a title or a value.
    private func element(_ words: String) -> XCUIElement {
        app.windows.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ OR title == %@ OR value == %@ OR identifier == %@", words, words, words, words
        )).firstMatch
    }

    private func see(_ words: String, _ message: String = "", line: UInt = #line) {
        see(element(words), message.isEmpty ? "“\(words)” is not on the screen" : message, line: line)
    }

    private func see(_ found: XCUIElement, _ message: String = "", line: UInt = #line) {
        XCTAssertTrue(found.waitForExistence(timeout: 5), message, line: line)
    }

    private func gone(_ found: XCUIElement, line: UInt = #line) {
        wait(for: NSPredicate(format: "exists == false"), found, line: line)
    }

    private func selected(_ found: XCUIElement, line: UInt = #line) {
        wait(for: NSPredicate(format: "exists == true AND isSelected == true"), found, line: line)
    }

    private func value(_ found: XCUIElement, _ words: String, line: UInt = #line) {
        let written = NSPredicate(format: "value == %@", words)
        wait(for: words.isEmpty ? NSCompoundPredicate(orPredicateWithSubpredicates: [written, NSPredicate(format: "value == nil")]) : written, found, line: line)
    }

    private func title(_ words: String, line: UInt = #line) {
        // Asked of the window rather than of the element, and for any kind of element: on Today the
        // title is a heading, which XCTest does not always count among the texts.
        let titles = app.windows.descendants(matching: .any).matching(identifier: "list-title")
        let found = titles.matching(NSPredicate(format: "label == %@ OR value == %@", words, words)).firstMatch
        if !found.waitForExistence(timeout: 5) {
            let shown = titles.firstMatch
            XCTFail("The title is \(shown.label.debugDescription), \(String(describing: shown.value)), not \(words)", line: line)
        }
    }

    private func wait(for condition: NSPredicate, _ found: XCUIElement, line: UInt) {
        let expectation = XCTNSPredicateExpectation(predicate: condition, object: found)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed, "Not in time: \(condition)", line: line)
    }

    private func replaceText(_ field: XCUIElement, with words: String, line: UInt = #line) {
        see(field, line: line)
        field.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeText(words)
        value(field, words, line: line)
    }

    private func keep(_ attachment: XCTAttachment, _ name: String) {
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

/// The owner looking at what an assistant did. The app starts with a record of one waiting picture
/// and two changes in the sample, by `--sample-assistants`.
@MainActor
final class AlliesAssistantUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchArguments = ["--sample", "--sample-assistants"]
        app.launch()
        see("list-title", "The main window did not open")
    }

    override func tearDown() async throws {
        if testRun?.hasSucceeded == false {
            keep(XCTAttachment(screenshot: XCUIScreen.main.screenshot()), "screen")
            keep(XCTAttachment(string: app.debugDescription), "elements")
        }
        app.terminate()
    }

    /// Takes back the person the assistant added, and Command-Z brings them back.
    func testTakingBackAnAddedPersonAndUndo() {
        app.typeKey("3", modifierFlags: .command)
        title("Everyone")
        see(row("Nadia Test"))
        openReview()
        see("From assistants")
        // Taking back somebody added asks first, because the sample record was changed since.
        element("Take back, Nadia Test").click()
        let delete = element("Delete Nadia Test?")
        if delete.waitForExistence(timeout: 2) {
            app.sheets.buttons["Delete"].firstMatch.click()
        }
        gone(row("Nadia Test"))
        closeReview()
        gone(row("Nadia Test"))
        app.typeKey("z", modifierFlags: .command)
        see(row("Nadia Test"))
    }

    /// "Not them" takes one picture away.
    func testNotThemTakesOnePictureAway() {
        openReview()
        see("Pictures")
        see("Use this picture")
        element("Not them, Jonas Lindqvist").click()
        gone(element("Pictures"))
        gone(element("Use this picture"))
        // The changes are still there.
        see("Added")
    }

    /// "Use this picture" empties the part "Pictures".
    func testUsingThePictureEmptiesThePicturesPart() {
        openReview()
        see("Pictures")
        element("Use this picture").click()
        gone(element("Pictures"))
        gone(element("Use this picture"))
        see("Added")
        closeReview()
        gone(app.buttons["1 picture to look at"].firstMatch)
    }

    // MARK: Finding and waiting

    private func openReview() {
        let line = app.buttons.matching(NSPredicate(format: "label CONTAINS 'picture' OR label CONTAINS 'new from'")).firstMatch
        if line.waitForExistence(timeout: 3) {
            line.click()
        } else {
            app.menuBarItems["People"].firstMatch.click()
            app.menuItems["From Assistants"].firstMatch.click()
        }
        see("From assistants")
    }

    private func closeReview() {
        app.sheets.buttons["Close"].firstMatch.click()
        gone(element("From assistants"))
    }

    private func row(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "(label == %@ OR label BEGINSWITH %@) AND identifier != 'week-circle'", name, name + ", "
        )).firstMatch
    }

    private func element(_ words: String) -> XCUIElement {
        app.windows.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ OR title == %@ OR value == %@ OR identifier == %@", words, words, words, words
        )).firstMatch
    }

    private func see(_ words: String, _ message: String = "", line: UInt = #line) {
        see(element(words), message.isEmpty ? "“\(words)” is not on the screen" : message, line: line)
    }

    private func see(_ found: XCUIElement, _ message: String = "", line: UInt = #line) {
        XCTAssertTrue(found.waitForExistence(timeout: 5), message, line: line)
    }

    private func gone(_ found: XCUIElement, line: UInt = #line) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: found)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed, line: line)
    }

    private func title(_ words: String, line: UInt = #line) {
        let titles = app.windows.descendants(matching: .any).matching(identifier: "list-title")
        let found = titles.matching(NSPredicate(format: "label == %@ OR value == %@", words, words)).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 5), "The title is not \(words)", line: line)
    }

    private func keep(_ attachment: XCTAttachment, _ name: String) {
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
