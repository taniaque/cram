import Foundation
import Testing
@testable import AlliesCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private func person(_ name: String, followUp: CalendarDay? = nil) -> Person {
    Person(name: name, followUp: followUp)
}

@Test func aReminderIDNamesItsDay() {
    #expect(ReminderPlanner.day(named: "followup-2027-01-13") == day("2027-01-13"))
    // Unpadded figures still parse.
    #expect(ReminderPlanner.day(named: "followup-2027-1-3") == day("2027-01-03"))
    // Anything that is not a reminder id, or not a real day, is refused.
    #expect(ReminderPlanner.day(named: "") == nil)
    #expect(ReminderPlanner.day(named: "followup-") == nil)
    #expect(ReminderPlanner.day(named: "reminder-2027-01-13") == nil)
    #expect(ReminderPlanner.day(named: "Followup-2027-01-13") == nil)
    #expect(ReminderPlanner.day(named: "followup-2027-13-01") == nil)
    #expect(ReminderPlanner.day(named: "followup-2027-02-30") == nil)
    #expect(ReminderPlanner.day(named: "followup-2027-01-13extra") == nil)
}

@Test func everyPlannedReminderIDParsesBackToItsOwnDay() {
    let people = [
        person("Amina Okello", followUp: day("2027-03-01")),
        person("Jonas Lindqvist", followUp: day("2027-03-01")),
        person("Mei Tanaka", followUp: day("2027-03-03")),
    ]
    let reminders = ReminderPlanner.plan(people, today: day("2027-02-27"), currentHour: 8)
    #expect(reminders.map(\.day) == [day("2027-03-01"), day("2027-03-03")])
    for reminder in reminders {
        #expect(ReminderPlanner.day(named: reminder.id) == reminder.day)
        // Opening a planned reminder shows the same first person the reminder names.
        #expect(ReminderPlanner.person(toShowFor: reminder.id, in: people) == reminder.people.first)
    }
}

@Test func openingAReminderShowsTheFirstPersonOfTheDayByName() {
    let amina = person("Amina Okello", followUp: day("2027-03-01"))
    let jonas = person("Jonas Lindqvist", followUp: day("2027-03-01"))
    let mei = person("Mei Tanaka", followUp: day("2027-03-03"))
    let people = [jonas, mei, amina]
    #expect(ReminderPlanner.person(toShowFor: "followup-2027-03-01", in: people) == amina.id)
    #expect(ReminderPlanner.person(toShowFor: "followup-2027-03-03", in: people) == mei.id)
}

@Test func theHourDoesNotHideAnyoneWhenAReminderIsOpened() {
    let amina = person("Amina Okello", followUp: day("2027-03-01"))
    // In the evening the day is past, so no reminder is planned for it...
    #expect(ReminderPlanner.plan([amina], today: day("2027-03-01"), currentHour: 21).isEmpty)
    // ...but opening the reminder still shows her, because the whole day counts.
    #expect(ReminderPlanner.person(toShowFor: "followup-2027-03-01", in: [amina]) == amina.id)
}

@Test func openingAnUnknownReminderShowsNobody() {
    let amina = person("Amina Okello", followUp: day("2027-03-01"))
    // A day with nobody due, a day before her follow-up, and text that is not an id.
    #expect(ReminderPlanner.person(toShowFor: "followup-2027-03-02", in: [amina]) == nil)
    #expect(ReminderPlanner.person(toShowFor: "followup-2027-02-27", in: [amina]) == nil)
    #expect(ReminderPlanner.person(toShowFor: "nonsense", in: [amina]) == nil)
    #expect(ReminderPlanner.person(toShowFor: "followup-2027-03-01", in: []) == nil)
}
