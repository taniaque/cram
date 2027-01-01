import Foundation
import Testing
@testable import AlliesCore

private let fixed = Date(timeIntervalSince1970: 1_790_000_000)
private let later = fixed.addingTimeInterval(60)
private let today = CalendarDay("2027-01-10")!

@Test func quietDefaultsToFalseAndSurvivesCodingButMissingOrUnreadableReadsAsFalse() throws {
    #expect(!Person(name: "Daniel Mensah").isQuiet)
    let quiet = Person(name: "Daniel Mensah", isQuiet: true, created: fixed)
    let data = try JSONEncoder().encode(quiet)
    #expect(try JSONDecoder().decode(Person.self, from: data).isQuiet)
    #expect(String(decoding: data, as: UTF8.self).contains("\"quiet\":true"))

    let id = "AAAAAAAA-0000-0000-0000-000000000001"
    let missing = """
    {"id":"\(id)","name":"Daniel Mensah","created":800000000,"modified":800000000}
    """
    #expect(try JSONDecoder().decode(Person.self, from: Data(missing.utf8)).isQuiet == false)
    let unreadable = """
    {"id":"\(id)","name":"Daniel Mensah","quiet":"yes","created":800000000,"modified":800000000}
    """
    #expect(try JSONDecoder().decode(Person.self, from: Data(unreadable.utf8)).isQuiet == false)
}

@Test func settingQuietClearsTheFollowUpAndHistoryStaysAndOnlyAFalseChangeTakesTheMarkAway() {
    let history = [Interaction(day: today.adding(days: -1), text: "Coffee", kind: .meal, created: fixed)]
    let person = Person(name: "Daniel Mensah", followUp: today.adding(days: 2), history: history, created: fixed)
    var library = Library(people: [person])
    library.setQuiet(true, for: person.id, now: later)
    #expect(library.person(person.id)?.followUp == nil)
    #expect(library.person(person.id)?.isQuiet == true)
    #expect(library.person(person.id)?.history == history)
    #expect(library.takeChanges().people.count == 1)

    library.setQuiet(true, for: person.id, now: later.addingTimeInterval(10))
    #expect(library.person(person.id)?.modified == later)
    #expect(library.takeChanges().isEmpty)
    library.setFollowUp(today.adding(days: 5), for: person.id, now: later)
    _ = library.takeChanges()
    library.setQuiet(false, for: person.id, now: later)
    #expect(library.person(person.id)?.isQuiet == false)
    #expect(library.person(person.id)?.followUp == today.adding(days: 5))
    #expect(library.takeChanges().people.count == 1)
    library.setQuiet(false, for: person.id, now: later)
    #expect(library.takeChanges().isEmpty)

    library.setQuiet(true, for: UUID(), now: later)
    library.deletePerson(person.id, now: later)
    #expect(library.takeChanges().people.count == 1)
    library.setQuiet(true, for: person.id, now: later)
    #expect(library.takeChanges().isEmpty)
}

@Test func quietNotesAndGotInTouchLeaveNoDueFollowUpButKeepALaterOne() {
    for followUp in [nil, today.adding(days: -1), today] as [CalendarDay?] {
        let person = Person(name: "Daniel Mensah", followUp: followUp, isQuiet: true, created: fixed)
        var library = Library(people: [person])
        library.log("Lunch", for: person.id, today: today, followUp: nil, kind: .meal, now: later)
        #expect(library.person(person.id)?.followUp == nil)
        #expect(library.person(person.id)?.history.count == 1)
        library.gotInTouch(person.id, today: today, now: later)
        #expect(library.person(person.id)?.followUp == nil)
        #expect(library.person(person.id)?.history.count == 2)
    }
    let laterDay = today.adding(days: 3)
    let person = Person(name: "Daniel Mensah", followUp: laterDay, isQuiet: true, created: fixed)
    var library = Library(people: [person])
    library.log("Lunch", for: person.id, today: today, followUp: nil, kind: .meal, now: later)
    #expect(library.person(person.id)?.followUp == laterDay)
    library.gotInTouch(person.id, today: today, now: later)
    #expect(library.person(person.id)?.followUp == laterDay)

    var ordinary = Library(people: [Person(name: "Amina Okello", followUp: today, created: fixed)])
    ordinary.log("Lunch", for: ordinary.people[0].id, today: today, followUp: nil, kind: .meal, now: later)
    #expect(ordinary.people[0].followUp == today.adding(months: 1))
}

@Test func anIntroductionDoesNotRestartADueFollowUpOnItsOtherPages() {
    let owner = Person(name: "Daniel Mensah", followUp: today, created: fixed)
    let quiet = Person(name: "Amina Okello", followUp: today, isQuiet: true, created: fixed)
    let ordinary = Person(name: "Jonas Lindqvist", followUp: today, created: fixed)
    var library = Library(people: [owner, quiet, ordinary])
    library.log("Introduced them over lunch", for: owner.id, today: today, followUp: nil,
                kind: .meal, now: later, introduced: [quiet.id, ordinary.id])
    #expect(library.person(quiet.id)?.followUp == nil)
    #expect(library.person(ordinary.id)?.followUp == today.adding(months: 1))
    #expect(library.person(quiet.id)?.history.count == 1)
    #expect(library.person(ordinary.id)?.history.count == 1)
}

@Test func aDeletedRecordIsScrubbedOfQuiet() throws {
    let person = Person(name: "Daniel Mensah", isQuiet: true, created: fixed, modified: later, deleted: later)
    let library = Library(people: [person])
    #expect(library.allPeople == [Person(id: person.id, name: "", created: fixed, modified: later, deleted: later)])
    #expect(try JSONDecoder().decode(Person.self, from: JSONEncoder().encode(library.allPeople[0])).isQuiet == false)
}

@Test func aFollowUpTheOwnerSetsCountsForAQuietPersonAsForAnybody() throws {
    let birthday = try #require(Birthday(day: 11, month: 1, year: 1990))
    let due = Person(name: "Daniel Mensah", birthday: birthday, followUp: today, isQuiet: true, created: fixed)
    let coming = Person(name: "Amina Okello", followUp: today.adding(days: 2), isQuiet: true, created: fixed)
    let plan = DayPlan(people: [due, coming], today: today)
    #expect(plan.waiting.map(\.person.id) == [due.id])
    #expect(plan.week[2].people.map(\.id) == [coming.id])
    #expect(plan.birthdays.isEmpty)
    let list = PeopleList(people: [due, coming], groups: [], today: today)
    #expect(list.sections(.everyone).map(\.id) == [.today, .nextTwoWeeks])
    #expect(list.count(.today) == 1 && list.count(.upcoming) == 1)
    let reminders = ReminderPlanner.plan([due, coming], today: today, currentHour: 0)
    #expect(reminders.map(\.id) == ["followup-2027-01-10", "followup-2027-01-12"])
}
