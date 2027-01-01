import Foundation
import Testing
@testable import AlliesCore

private let created = Date(timeIntervalSince1970: 1_790_000_000)
private let later = created.addingTimeInterval(60)

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

/// Noon on the day, so `CalendarDay(now)` is that day in any time zone.
private func now(on day: CalendarDay) -> Date { day.date(hour: 12) }

private func temporaryFolder() -> LibraryFolder {
    LibraryFolder(url: FileManager.default.temporaryDirectory.appendingPathComponent("AlliesRhythmTests-\(UUID())"))
}

private func person(
    _ id: UUID = UUID(), name: String = "Amina Okello", followUp: CalendarDay? = nil,
    rhythm: Rhythm? = nil, history: [Interaction] = [], deleted: Date? = nil
) -> Person {
    Person(
        id: id, name: name, followUp: followUp, rhythm: rhythm, history: history,
        created: created, modified: created, deleted: deleted
    )
}

@Test func titlesReadLikeTheOwnerSaysThem() {
    #expect(Rhythm(count: 1, unit: .weeks).title == "Every week")
    #expect(Rhythm(count: 2, unit: .weeks).title == "Every 2 weeks")
    #expect(Rhythm(count: 6, unit: .weeks).title == "Every 6 weeks")
    #expect(Rhythm(count: 1, unit: .months).title == "Every month")
    #expect(Rhythm(count: 3, unit: .months).title == "Every 3 months")
    #expect(Rhythm(count: 6, unit: .months).title == "Every 6 months")
    #expect(Rhythm(count: 12, unit: .months).title == "Every year")
    #expect(Person(name: "Amina Okello").rhythm == nil)
}

@Test func choicesAreTheSixTheMenuOffers() {
    #expect(Rhythm.choices.map(\.title) == [
        "Every 2 weeks", "Every month", "Every 6 weeks", "Every 3 months", "Every 6 months", "Every year"
    ])
}

@Test func nextAfterUsesCalendarArithmeticAtMonthEndsAndLeapDays() {
    let january31 = day("2027-01-31")
    #expect(Rhythm(count: 2, unit: .weeks).next(after: january31) == day("2027-02-14"))
    #expect(Rhythm(count: 1, unit: .months).next(after: january31) == day("2027-02-28"))
    #expect(Rhythm(count: 3, unit: .months).next(after: january31) == day("2027-04-30"))
    // 2028 is a leap year.
    #expect(Rhythm(count: 1, unit: .months).next(after: day("2028-01-31")) == day("2028-02-29"))
    #expect(Rhythm(count: 12, unit: .months).next(after: day("2028-02-29")) == day("2029-02-28"))
    #expect(Rhythm(count: 6, unit: .months).next(after: day("2027-08-31")) == day("2028-02-29"))
}

@Test func oddDurationStringsAreNoRhythm() {
    for text in ["P2W", "P3M", "P1M", "P12M", "P1000W", "P007M"] {
        #expect(Rhythm(text) != nil)
    }
    for text in [
        "", "P", "PM", "P2", "2W", "p2w", "P2Y", "PT3M", "P1W2D", "P0W", "P0M", "P-3M", "P+3M",
        "P 3M", "P3 M", "P3m", "P3.5M", "hello", "Every 3 months", "P99999999999999999999M",
        "P1001M", "P🧑W", "P３M", " P3M", "P3M ",
    ] {
        #expect(Rhythm(text) == nil)
    }
}

@Test func aRhythmCodesAsOneDurationString() throws {
    let rhythm = Rhythm(count: 3, unit: .months)
    let data = try JSONEncoder().encode(rhythm)
    #expect(String(decoding: data, as: UTF8.self) == "\"P3M\"")
    #expect(try JSONDecoder().decode(Rhythm.self, from: data) == rhythm)
    #expect(try JSONDecoder().decode(Rhythm.self, from: Data("\"P2W\"".utf8)) == Rhythm(count: 2, unit: .weeks))
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(Rhythm.self, from: Data("\"soon\"".utf8))
    }
}

@Test func aPersonRecordWithAnOddRhythmStillOpens() throws {
    let id = UUID()
    func decoded(_ rhythmField: String) throws -> Person {
        let json = "{\"id\": \"\(id.uuidString)\", \"name\": \"Amina\"\(rhythmField)}"
        return try JSONDecoder().decode(Person.self, from: Data(json.utf8))
    }
    #expect(try decoded(", \"rhythm\": \"P3M\"").rhythm == Rhythm(count: 3, unit: .months))
    #expect(try decoded(", \"rhythm\": \"soon\"").rhythm == nil)
    #expect(try decoded(", \"rhythm\": \"P0M\"").rhythm == nil)
    #expect(try decoded(", \"rhythm\": 42").rhythm == nil)
    #expect(try decoded(", \"rhythm\": null").rhythm == nil)
    #expect(try decoded("").rhythm == nil)
}

@Test func aBadRhythmNeverMakesARecordUnreadable() throws {
    let folder = temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder.url) }
    _ = try folder.load()
    let id = UUID()
    let record = """
        {"id": "\(id.uuidString)", "name": "Amina", "rhythm": "not a rhythm",
        "created": "2026-09-21T14:13:20.000Z", "modified": "2026-09-21T14:13:20.000Z"}
        """
    try Data(record.utf8).write(to: folder.url.appendingPathComponent("People/\(id.uuidString).json"))
    let result = try folder.load()
    #expect(result.unreadable.isEmpty)
    #expect(result.people.first?.name == "Amina")
    #expect(result.people.first?.rhythm == nil)
}

@Test func gettingInTouchPlansTheNextFollowUpByTheRhythm() {
    let id = UUID()
    var library = Library(people: [person(id, rhythm: Rhythm(count: 3, unit: .months))])
    library.gotInTouch(id, today: day("2027-01-31"), now: later)
    #expect(library.person(id)?.followUp == day("2027-04-30"))
    #expect(library.person(id)?.history.first?.text == "Got in touch.")

    let otherID = UUID()
    var other = Library(people: [person(otherID, rhythm: Rhythm(count: 2, unit: .weeks))])
    other.gotInTouch(otherID, today: day("2027-01-31"), now: later)
    #expect(other.person(otherID)?.followUp == day("2027-02-14"))
}

@Test func aNoteWithoutADateFollowsTheRhythmRules() {
    let today = day("2027-02-10")
    let dueID = UUID()
    let lateID = UUID()
    let futureID = UUID()
    let freshID = UUID()
    let plainID = UUID()
    let datedID = UUID()
    let threeMonths = Rhythm(count: 3, unit: .months)
    var library = Library(people: [
        person(dueID, followUp: today, rhythm: threeMonths),
        person(lateID, followUp: day("2027-01-01"), rhythm: Rhythm(count: 2, unit: .weeks)),
        person(futureID, followUp: day("2027-03-01"), rhythm: threeMonths),
        person(freshID, rhythm: threeMonths),
        person(plainID),
        person(datedID, rhythm: threeMonths),
    ])
    library.log("Called", for: dueID, today: today, followUp: nil, kind: .call, now: later)
    library.log("Called", for: lateID, today: today, followUp: nil, kind: .call, now: later)
    library.log("Called", for: futureID, today: today, followUp: nil, kind: .call, now: later)
    library.log("Called", for: freshID, today: today, followUp: nil, kind: .call, now: later)
    library.log("Called", for: plainID, today: today, followUp: nil, kind: .call, now: later)
    library.log("Called", for: datedID, today: today, followUp: day("2027-04-01"), kind: .call, now: later)
    // Due today or with a passed day comes round again by the rhythm.
    #expect(library.person(dueID)?.followUp == day("2027-05-10"))
    #expect(library.person(lateID)?.followUp == day("2027-02-24"))
    // A follow-up in the future stays.
    #expect(library.person(futureID)?.followUp == day("2027-03-01"))
    // A rhythm with no follow-up plans one; without either nothing is planned.
    #expect(library.person(freshID)?.followUp == day("2027-05-10"))
    #expect(library.person(plainID)?.followUp == nil)
    // A date wins and leaves the rhythm as it is.
    #expect(library.person(datedID)?.followUp == day("2027-04-01"))
    #expect(library.person(datedID)?.rhythm == threeMonths)
}

@Test func aDateInTheNoteWinsAndLeavesTheRhythm() {
    let id = UUID()
    let threeMonths = Rhythm(count: 3, unit: .months)
    var library = Library(people: [person(id, rhythm: threeMonths)])
    library.log(note: "Lunch, follow up in 2 weeks", for: id, today: day("2027-02-10"), now: later)
    #expect(library.person(id)?.followUp == day("2027-02-24"))
    #expect(library.person(id)?.rhythm == threeMonths)
}

@Test func anIntroductionFollowsTheRhythmOfEachOfThem() {
    let today = day("2026-12-30")
    let amina = person(rhythm: Rhythm("P1M"))
    let jonas = person(name: "Jonas Lindqvist", followUp: today, rhythm: Rhythm("P3M"))
    var library = Library(people: [amina, jonas])
    library.log(note: "Introduced her to Jonas. Follow up in 2 weeks", for: amina.id, today: today,
                introduced: [jonas.id], now: now(on: today))
    // The date in the note is meant for the page where it was written.
    #expect(library.person(amina.id)?.followUp == day("2027-01-13"))
    #expect(library.person(jonas.id)?.followUp == day("2027-03-30"))
}

@Test func settingARhythmPlansAFollowUpOnlyWhereThereIsNone() {
    let today = day("2027-03-10")
    let threeMonths = Rhythm(count: 3, unit: .months)
    let withHistoryID = UUID()
    let passedID = UUID()
    let noHistoryID = UUID()
    let followedUpID = UUID()
    let history = [Interaction(day: day("2027-01-15"), text: "Lunch", kind: .meal, created: created)]
    let oldHistory = [Interaction(day: day("2026-10-01"), text: "Call", kind: .call, created: created)]
    var library = Library(people: [
        person(withHistoryID, history: history),
        person(passedID, history: oldHistory),
        person(noHistoryID),
        person(followedUpID, followUp: day("2027-05-01")),
    ])
    library.setRhythm(threeMonths, for: withHistoryID, now: now(on: today))
    library.setRhythm(threeMonths, for: passedID, now: now(on: today))
    library.setRhythm(threeMonths, for: noHistoryID, now: now(on: today))
    library.setRhythm(threeMonths, for: followedUpID, now: now(on: today))
    // The last contact plus the rhythm.
    #expect(library.person(withHistoryID)?.followUp == day("2027-04-15"))
    // That day has passed, so today.
    #expect(library.person(passedID)?.followUp == today)
    // No history: today plus the rhythm.
    #expect(library.person(noHistoryID)?.followUp == day("2027-06-10"))
    // An existing follow-up stays.
    #expect(library.person(followedUpID)?.followUp == day("2027-05-01"))
    #expect(library.person(followedUpID)?.rhythm == threeMonths)
}

@Test func removingTheRhythmLeavesTheFollowUp() {
    let id = UUID()
    let threeMonths = Rhythm(count: 3, unit: .months)
    var library = Library(people: [person(id, followUp: day("2027-05-01"), rhythm: threeMonths)])
    library.setRhythm(nil, for: id, now: now(on: day("2027-03-10")))
    #expect(library.person(id)?.rhythm == nil)
    #expect(library.person(id)?.followUp == day("2027-05-01"))
}

@Test func settingTheSameRhythmAgainOrForAnUnknownPersonChangesNothing() {
    let id = UUID()
    let threeMonths = Rhythm(count: 3, unit: .months)
    let deleted = person(name: "", deleted: created)
    var library = Library(people: [person(id, rhythm: threeMonths), deleted])
    _ = library.takeChanges()
    library.setRhythm(threeMonths, for: id, now: now(on: day("2027-03-10")))
    library.setRhythm(threeMonths, for: UUID(), now: now(on: day("2027-03-10")))
    library.setRhythm(threeMonths, for: deleted.id, now: now(on: day("2027-03-10")))
    #expect(library.takeChanges().isEmpty)
    #expect(library.person(id)?.modified == created)
}

@Test func deletingAPersonClearsTheRhythmWithTheOtherDetails() {
    let id = UUID()
    let original = person(id, followUp: day("2027-01-01"), rhythm: Rhythm(count: 6, unit: .weeks))
    var library = Library(people: [original])
    library.deletePerson(id, now: later)
    #expect(library.allPeople.first?.rhythm == nil)
    #expect(library.allPeople.first?.followUp == nil)
    // A record deleted before this change still holding a rhythm is scrubbed on load.
    let stored = person(id, rhythm: Rhythm(count: 6, unit: .weeks), deleted: later)
    var scrubbed = Library(people: [stored])
    #expect(scrubbed.allPeople.first?.rhythm == nil)
    #expect(scrubbed.takeChanges().people.count == 1)
}

@Test func undoingARhythmChangeBringsBackTheOldState() {
    let id = UUID()
    let today = day("2027-03-10")
    let before = Library(people: [person(id)])
    var library = before
    library.setRhythm(Rhythm(count: 3, unit: .months), for: id, now: now(on: today))
    let after = library
    _ = library.takeChanges()
    library.change(to: before, now: later)
    #expect(library.person(id)?.rhythm == nil)
    #expect(library.person(id)?.followUp == nil)
    library.change(to: after, now: later)
    #expect(library.person(id)?.rhythm == Rhythm(count: 3, unit: .months))
    #expect(library.person(id)?.followUp == day("2027-06-10"))
}

@Test func importNeverTouchesARhythm() {
    let id = UUID()
    let threeMonths = Rhythm(count: 3, unit: .months)
    let existing = Person(
        id: id, name: "Amina Okello", emails: ["amina@example.com"], followUp: day("2027-04-30"),
        rhythm: threeMonths, created: created, modified: created
    )
    let plan = ImportPlan(candidates: [
        ImportCandidate(name: "Amina Okello", role: "Director", emails: ["amina@example.com"]),
        ImportCandidate(name: "Jonas Lindqvist", emails: ["jonas@example.com"]),
    ], existing: [existing])
    var library = Library(people: [existing])
    _ = library.apply(plan, decisions: [:], now: later)
    #expect(library.person(id)?.role == "Director")
    #expect(library.person(id)?.rhythm == threeMonths)
    #expect(library.person(id)?.followUp == day("2027-04-30"))
    #expect(library.people.first { $0.name == "Jonas Lindqvist" }?.rhythm == nil)
}

@Test func aRhythmSurvivesARoundTripThroughLibraryBackupAndCsv() throws {
    let folder = temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder.url) }
    _ = try folder.load()
    let amina = Person(
        id: UUID(), name: "Amina Okello", followUp: day("2027-04-30"),
        rhythm: Rhythm(count: 3, unit: .months), created: created, modified: created
    )
    let jonas = Person(id: UUID(), name: "Jonas Lindqvist", created: created, modified: created)
    try folder.save(amina)
    try folder.save(jonas)

    let loaded = try folder.load()
    #expect(loaded.unreadable.isEmpty)
    #expect(loaded.people.first { $0.id == amina.id }?.rhythm == amina.rhythm)
    let record = String(
        decoding: try Data(contentsOf: folder.url.appendingPathComponent("People/\(amina.id).json")),
        as: UTF8.self
    )
    #expect(record.contains("\"rhythm\" : \"P3M\""))

    let backup = Backup(created: later, people: loaded.people, groups: [])
    let backupText = String(decoding: try backup.data(), as: UTF8.self)
    #expect(backupText.contains("\"version\":5"))
    let restored = try Backup(data: backup.data())
    #expect(restored.people.first { $0.id == amina.id }?.rhythm == amina.rhythm)

    let lines = CSVExport.people(loaded.people, groups: [])
        .dropFirst(1).components(separatedBy: "\r\n")
    let header = lines[0].components(separatedBy: ",")
    #expect(header[11] == "Rhythm")
    let aminaLine = try #require(lines.first { $0.hasPrefix("Amina Okello,") })
    let aminaFields = aminaLine.components(separatedBy: ",")
    #expect(aminaFields[9] == "2027-04-30")
    #expect(aminaFields[11] == "Every 3 months")
    let jonasLine = try #require(lines.first { $0.hasPrefix("Jonas Lindqvist,") })
    #expect(jonasLine.components(separatedBy: ",")[11] == "")
}

@Test func spreadOutAndADragMoveOnlyTheFollowUpAndLeaveTheRhythm() {
    let id = UUID()
    let threeMonths = Rhythm(count: 3, unit: .months)
    var library = Library(people: [person(id, followUp: day("2027-01-01"), rhythm: threeMonths)])
    _ = library.takeChanges()
    // The spread of people whose days passed, as "Spread out" does it.
    library.setFollowUps([id: day("2027-01-20")], now: later)
    #expect(library.person(id)?.followUp == day("2027-01-20"))
    #expect(library.person(id)?.rhythm == threeMonths)
    // A drag onto a day in the week, as the week strip does it.
    library.setFollowUp(day("2027-01-25"), for: id, now: later)
    #expect(library.person(id)?.followUp == day("2027-01-25"))
    #expect(library.person(id)?.rhythm == threeMonths)
}

@Test func aBirthdayDoesNotChangeTheRhythm() throws {
    let id = UUID()
    let threeMonths = Rhythm(count: 3, unit: .months)
    var library = Library(people: [
        Person(
            id: id, name: "Amina Okello", birthday: Birthday(day: 3, month: 11, year: 2025),
            followUp: day("2027-04-30"), rhythm: threeMonths, created: created, modified: created
        ),
    ])
    _ = library.takeChanges()
    // The birthday arrives on the Today screen; nothing about the person changes but the day.
    _ = DayPlan(people: library.people, today: day("2026-11-03"))
    #expect(library.person(id)?.rhythm == threeMonths)
    #expect(library.person(id)?.followUp == day("2027-04-30"))
    // A family member without a page of their own is not a person and has no rhythm.
    let withFamily = Person(
        id: UUID(), name: "Jonas Lindqvist", rhythm: threeMonths,
        family: [FamilyMember(relation: .child, name: "Leo")], created: created, modified: created
    )
    #expect(FamilyIndex(people: [withFamily]).entries(for: withFamily.id).first?.person == nil)
    #expect(withFamily.rhythm == threeMonths)
}

@Test func theNoticeAfterGotInTouchNamesTheDayTheRhythmPlanned() {
    let followUp = day("2027-04-30")
    #expect(Change.gotInTouch.notice(today: day("2027-01-31"), followUp: followUp)
        == "Saved. Next follow-up 30 Apr")
}

@Test func aRhythmAndDontSuggestTakeEachOthersPlace() {
    let start = Date(timeIntervalSince1970: 1_790_000_000)
    let person = Person(name: "Daniel Mensah", isQuiet: true, created: start)
    var library = Library(people: [person])
    library.setRhythm(Rhythm(count: 6, unit: .weeks), for: person.id, now: start)
    #expect(library.person(person.id)?.isQuiet == false)
    #expect(library.person(person.id)?.followUp != nil)
    library.setQuiet(true, for: person.id, now: start)
    #expect(library.person(person.id)?.rhythm == nil)
    #expect(library.person(person.id)?.followUp == nil)
    library.gotInTouch(person.id, today: CalendarDay(start), now: start)
    #expect(library.person(person.id)?.followUp == nil)
}
