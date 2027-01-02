import Foundation
import Testing
@testable import AlliesCore

private let fixed = Date(timeIntervalSince1970: 1_790_000_000)
private let later = fixed.addingTimeInterval(60)
private let today = CalendarDay("2027-01-10")!

private func entry(
    _ text: String, on day: CalendarDay, noReply: Bool = false, created: Date = fixed
) -> Interaction {
    Interaction(day: day, text: text, kind: .note, created: created, noReply: noReply)
}

private func makePerson(_ name: String, history: [Interaction] = [], followUp: CalendarDay? = nil) -> Person {
    Person(name: name, followUp: followUp, history: history, created: fixed, modified: fixed)
}

@Test func noReplyDefaultsFalseAndIsWrittenOnlyWhenTrue() throws {
    let ordinary = entry("Coffee", on: today)
    #expect(!ordinary.noReply)
    let ordinaryData = try JSONEncoder().encode(ordinary)
    #expect(!String(decoding: ordinaryData, as: UTF8.self).contains("noReply"))

    let marked = entry("No reply", on: today, noReply: true)
    let markedData = try JSONEncoder().encode(marked)
    #expect(String(decoding: markedData, as: UTF8.self).contains("noReply"))
    #expect(try JSONDecoder().decode(Interaction.self, from: markedData) == marked)

    let id = UUID()
    let missing = Data("""
        {"id":"\(id.uuidString)","day":"2027-01-10","text":"Coffee","kind":"note"}
        """.utf8)
    let unreadable = Data("""
        {"id":"\(id.uuidString)","day":"2027-01-10","text":"Coffee","kind":"note","noReply":"yes"}
        """.utf8)
    #expect(try JSONDecoder().decode(Interaction.self, from: missing).noReply == false)
    #expect(try JSONDecoder().decode(Interaction.self, from: unreadable).noReply == false)
}

@Test func noReplySinceIsTheOldestDayInTheNewestUnbrokenRun() {
    let person = makePerson("Amina", history: [
        entry("Old marked", on: CalendarDay("2026-11-01")!, noReply: true),
        entry("Answered", on: CalendarDay("2026-12-01")!),
        entry("Marked", on: CalendarDay("2026-12-05")!, noReply: true),
        entry("Newest marked", on: CalendarDay("2026-12-10")!, noReply: true),
    ])
    #expect(person.noReplySince == CalendarDay("2026-12-05"))

    var cleared = person
    cleared.record(entry("Newest marked", on: CalendarDay("2026-12-10")!, created: later))
    #expect(cleared.noReplySince == nil)

    let one = makePerson("One", history: [
        entry("Old marked", on: CalendarDay("2026-11-01")!, noReply: true),
        entry("Answered", on: CalendarDay("2026-12-01")!),
        entry("Newest marked", on: CalendarDay("2026-12-10")!, noReply: true),
    ])
    #expect(one.noReplySince == CalendarDay("2026-12-10"))
    #expect(makePerson("Empty").noReplySince == nil)
}

@Test func settingNoReplyChangesOnlyTheChosenPersonsEntry() {
    let amina = makePerson("Amina")
    let jonas = makePerson("Jonas")
    var library = Library(people: [amina, jonas])
    library.log("Met over coffee", for: amina.id, today: today, followUp: nil,
                kind: .meal, now: fixed, introduced: [jonas.id])
    let interaction = library.person(amina.id)!.history[0].id

    library.setNoReply(true, interaction: interaction, for: amina.id, now: later)
    #expect(library.person(amina.id)?.history[0].noReply == true)
    #expect(library.person(jonas.id)?.history[0].noReply == false)

    library.setNoReply(true, interaction: interaction, for: jonas.id, now: later)
    library.setNoReply(false, interaction: interaction, for: amina.id, now: later)
    #expect(library.person(amina.id)?.history[0].noReply == false)
    #expect(library.person(jonas.id)?.history[0].noReply == true)

    let before = library
    library.setNoReply(true, interaction: interaction, for: jonas.id, now: later)
    library.setNoReply(true, interaction: UUID(), for: amina.id, now: later)
    library.setNoReply(true, interaction: interaction, for: UUID(), now: later)
    #expect(library == before)
}

@Test func savingAndChangingTypeKeepEachHistorysOwnMark() {
    let amina = makePerson("Amina")
    let jonas = makePerson("Jonas")
    var library = Library(people: [amina, jonas])
    library.log("Met over coffee", for: amina.id, today: today, followUp: nil,
                kind: .meal, now: fixed, introduced: [jonas.id])
    let stored = library.person(amina.id)!.history[0]
    library.setNoReply(true, interaction: stored.id, for: amina.id, now: later)

    var edited = stored
    edited.text = "Still no answer"
    edited.noReply = false
    library.save(edited, for: amina.id, now: later)
    #expect(library.person(amina.id)?.history[0].noReply == true)
    #expect(library.person(jonas.id)?.history[0].noReply == false)

    library.setNoReply(true, interaction: stored.id, for: jonas.id, now: later)
    library.setKind(.call, interaction: stored.id, for: amina.id, now: later)
    #expect(library.person(amina.id)?.history[0].noReply == true)
    #expect(library.person(jonas.id)?.history[0].noReply == true)
    #expect(library.person(amina.id)?.history[0].kind == .call)
    #expect(library.person(jonas.id)?.history[0].kind == .call)
}

@Test func aLoggedNoReplyNoteMarksOnlyItsOwnPageAndTheNextNoteEndsIt() {
    let amina = makePerson("Amina")
    let jonas = makePerson("Jonas")
    var library = Library(people: [amina, jonas])
    library.log(note: "No reply from Amina", for: amina.id, today: today,
                introduced: [jonas.id], now: fixed)
    let marked = library.person(amina.id)!.history[0]
    #expect(marked.noReply)
    #expect(library.person(amina.id)?.noReplySince == today)
    #expect(library.person(jonas.id)?.history[0].noReply == false)

    var edited = marked
    edited.text = "They replied"
    library.save(edited, for: amina.id, now: later)
    #expect(library.person(amina.id)?.history[0].noReply == true)

    library.log(note: "Lunch", for: amina.id, today: today.adding(days: 1), now: later)
    #expect(library.person(amina.id)?.history.first?.noReply == false)
    #expect(library.person(amina.id)?.noReplySince == nil)
    #expect(library.person(amina.id)?.history.first(where: { $0.id == marked.id })?.noReply == true)
}

@Test func noReplyFilterAndCountUseOnlyTheNewestRun() {
    let marked = makePerson("Marked", history: [entry("No reply", on: today, noReply: true)])
    let oldOnly = makePerson("Old only", history: [
        entry("Newest", on: today), entry("Old", on: today.adding(days: -1), noReply: true),
    ])
    var deleted = makePerson("Deleted", history: [entry("No reply", on: today, noReply: true)])
    deleted.deleted = later
    let list = PeopleList(people: [marked, oldOnly, deleted, makePerson("Plain")], groups: [], today: today)
    #expect(PeopleFilter.noReply.matches(marked, today: today))
    #expect(!PeopleFilter.noReply.matches(oldOnly, today: today))
    #expect(list.count(.noReply) == 1)
    #expect(list.sections(.noReply).flatMap(\.people).map(\.name) == ["Marked"])
}

@Test func waitingSaysNoReplyAndAnOwnerFollowUpStillCounts() {
    let due = makePerson("Due", history: [
        entry("No reply", on: today.adding(days: -21), noReply: true),
    ], followUp: today)
    let future = makePerson("Future", history: [
        entry("No reply", on: today.adding(days: -21), noReply: true),
    ], followUp: today.adding(days: 3))
    let plan = DayPlan(people: [due, future], today: today)
    #expect(plan.waiting.map(\.person.name) == ["Due"])
    #expect(plan.waiting[0].last?.ago == "3 weeks ago, no reply")
    #expect(plan.week[0].people.map(\.name) == ["Due"])
    #expect(plan.week[3].people.map(\.name) == ["Future"])
}

@Test func worthAHelloLeavesOutNoReplyMemoriesAndSilences() {
    let plan = DayPlan(people: [
        makePerson("Marked memory", history: [entry("No reply", on: CalendarDay("2026-01-10")!, noReply: true)]),
        makePerson("Marked silence", history: [entry("No reply", on: CalendarDay("2026-08-01")!, noReply: true)]),
        makePerson("Memory", history: [entry("Coffee", on: CalendarDay("2026-01-10")!)]),
        makePerson("Silence", history: [entry("Hello", on: CalendarDay("2026-08-01")!)]),
    ], today: today)
    #expect(Set(plan.hellos.map(\.person.name)) == ["Memory", "Silence"])
}

@Test func noReplyDetectorReadsTheOwnersNotes() {
    let notes: [(String, Bool)] = [
        ("no reply", true),
        ("NO RESPONSE", true),
        ("No answer yet", true),
        ("Unanswered", true),
        ("She never replied", true),
        ("He never responded", true),
        ("She never answered", true),
        ("He never got back", true),
        ("She never wrote back", true),
        ("I never heard back", true),
        ("Not replied", true),
        ("didn’t respond", true),
        ("did not answer", true),
        ("hasn't replied", true),
        ("has not responded", true),
        ("haven’t answered", true),
        ("not got back", true),
        ("didn't hear back", true),
        ("hasn't heard back", true),
        ("Email\r\nNo reply", true),
        ("Emailed twice, still never heard back from her", true),
        ("Never got a reply", true),
        ("I didn’t get an answer", true),
        ("We haven't had any response", true),
        ("Sent the deck on Monday. She hasn’t yet replied", true),
        ("I wrote again and she didn't answer", true),
        ("I didn't reply yet", false),
        ("I just haven't replied", false),
        ("Didn't answer my question about fees", false),
        ("There was no answer to that", false),
        ("I haven’t answered", false),
        ("we did not respond", false),
        ("We never replied", false),
        ("I have not replied", false),
        ("We haven't got back", false),
        ("No reply needed", false),
        ("No response necessary", false),
        ("No answer required", false),
        ("No reply expected", false),
        ("No reply to that", false),
        ("There was no answer to that", false),
        ("No reply to that email", true),
        ("No reply to that message", true),
        ("No reply to that, sadly", false),
        ("No answer to that questionnaire", true),
        ("No reply to that last email is needed", false),
        ("No response to that one either", true),
        ("Emailed twice, no reply to that yet", true),
        ("No reply to that is needed", false),
        ("No reply to that needed", false),
        ("No answer to that question", false),
        ("no reply to that message is necessary", false),
        ("no replies", false),
        ("not a reply", false),
        ("She replied", false),
        ("never will reply", false),
        ("", false),
        ("🍜 مرحبا", false),
    ]
    for (text, expected) in notes {
        #expect(NoReplyDetector.detect(text) == expected, "“\(text)”")
    }
}
