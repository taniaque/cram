import Foundation
import Testing
@testable import AlliesCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

@Test func calendarDayRejectsDatesThatDoNotExist() {
    #expect(CalendarDay("2027-02-30") == nil)
    #expect(CalendarDay("2027-13-01") == nil)
    #expect(CalendarDay("soon") == nil)
    #expect(CalendarDay("2028-02-29") != nil)
}

@Test func calendarDayArithmetic() {
    #expect(day("2026-12-30").adding(days: 14) == day("2027-01-13"))
    #expect(day("2027-01-31").adding(months: 1) == day("2027-02-28"))
    #expect(day("2026-12-30").days(until: day("2026-12-27")) == -3)
    #expect(day("2026-12-31") < day("2027-01-01"))
}

@Test func todayDependsOnTimeZone() {
    let moment = day("2026-12-30").date(hour: 23, in: TimeZone(identifier: "UTC")!)
    #expect(CalendarDay(moment, in: TimeZone(identifier: "Asia/Tokyo")!) == day("2026-12-31"))
    #expect(CalendarDay(moment, in: TimeZone(identifier: "America/Lima")!) == day("2026-12-30"))
}

@Test func personSurvivesSavingAndLoading() throws {
    let person = Person(
        name: "Amina Okello", role: "Investment director", organisation: "Baobab Growth Fund",
        emails: ["amina@example.com"], tags: ["energy"], followUp: day("2027-01-13"),
        history: [Interaction(day: day("2026-12-06"), text: "Call.", kind: .call)],
        created: Date(timeIntervalSince1970: 1_790_000_000))
    let copy = try JSONDecoder().decode(Person.self, from: JSONEncoder().encode(person))
    #expect(copy == person)
}

@Test func historyStaysNewestFirst() {
    var person = Person(name: "Jonas Lindqvist")
    let old = Interaction(day: day("2026-08-02"), text: "Swapped notes", kind: .note)
    person.record(old)
    person.record(Interaction(day: day("2026-11-29"), text: "Lunch", kind: .meal))
    #expect(person.lastInteraction?.text == "Lunch")
    var edited = old
    edited.day = day("2026-12-01")
    person.record(edited)
    #expect(person.history.count == 2)
    #expect(person.lastInteraction?.id == old.id)
}
