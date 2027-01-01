import Foundation
import Testing
@testable import AlliesCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private func person(
    _ name: String, role: String = "", organisation: String = "", promised: String = "",
    followUp: CalendarDay? = nil, deleted: Date? = nil
) -> Person {
    Person(
        name: name, role: role, organisation: organisation,
        followUp: followUp, promised: promised, deleted: deleted
    )
}

@Test func oneReminderPerDayNotPerPerson() {
    let people = [
        person("Amina Okello", followUp: day("2027-01-13")),
        person("Jonas Lindqvist", followUp: day("2027-01-13")),
        person("Mei Chen", followUp: day("2027-01-15")),
    ]
    let reminders = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8)
    #expect(reminders.count == 2)
    #expect(reminders[0].day == day("2027-01-13"))
    #expect(reminders[0].people.count == 2)
    #expect(reminders[0].id == "followup-2027-01-13")
    #expect(reminders[0].hour == 9)
    #expect(reminders[1].day == day("2027-01-15"))
}

@Test func todayOnlyCountsBeforeTheHour() {
    let people = [person("Amina Okello", followUp: day("2027-01-13"))]
    let early = ReminderPlanner.plan(people, today: day("2027-01-13"), currentHour: 8, hour: 9)
    #expect(early.count == 1)
    let atNine = ReminderPlanner.plan(people, today: day("2027-01-13"), currentHour: 9, hour: 9)
    #expect(atNine.isEmpty)
    let evening = ReminderPlanner.plan(people, today: day("2027-01-13"), currentHour: 21, hour: 9)
    #expect(evening.isEmpty)
}

@Test func chosenHourControlsTheReminderAndTheCutoff() {
    let people = [person("Amina Okello", followUp: day("2027-01-13"))]
    let planned = ReminderPlanner.plan(people, today: day("2027-01-13"), currentHour: 8, hour: 17)
    #expect(planned.map(\.hour) == [17])
    #expect(ReminderPlanner.plan(people, today: day("2027-01-13"), currentHour: 17, hour: 17).isEmpty)
}

@Test func earliestFirstAndLimitApplies() {
    var people: [Person] = []
    for offset in 0..<5 {
        people.append(person("Person \(offset)", followUp: day("2027-01-13").adding(days: offset)))
    }
    let reminders = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8, limit: 3)
    #expect(reminders.map(\.day) == [
        day("2027-01-13"), day("2027-01-14"), day("2027-01-15"),
    ])
}

@Test func deletedPeopleAndPeopleWithoutFollowUpAreIgnored() {
    let people = [
        person("Deleted Dan", followUp: day("2027-01-13"), deleted: Date(timeIntervalSince1970: 1_790_000_000)),
        person("No Followup Nia"),
    ]
    #expect(ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8).isEmpty)
}

@Test func soloTitleAndBody() {
    let people = [person(
        "Amina Okello", role: "Investment director", organisation: "Baobab Growth Fund",
        promised: "The repayment figures", followUp: day("2027-01-13"))]
    let reminder = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8)[0]
    #expect(reminder.title == "Follow up with Amina Okello")
    #expect(reminder.body == "Investment director, Baobab Growth Fund.")
    #expect(reminder.people == [people[0].id])
}

@Test func soloBodyLeavesOutEmptyParts() {
    let bare = ReminderPlanner.plan(
        [person("Mei Chen", followUp: day("2027-01-13"))], today: day("2027-01-12"), currentHour: 8)[0]
    #expect(bare.body == "")
    let promisedOnly = ReminderPlanner.plan(
        [person("Mei Chen", promised: "Tea", followUp: day("2027-01-13"))],
        today: day("2027-01-12"), currentHour: 8)[0]
    #expect(promisedOnly.body == "")
    let orgOnly = ReminderPlanner.plan(
        [person("Mei Chen", organisation: "Paper Mill", followUp: day("2027-01-13"))],
        today: day("2027-01-12"), currentHour: 8)[0]
    #expect(orgOnly.body == "Paper Mill.")
}

@Test func aReminderNeverHoldsTextFromANote() {
    let mei = Person(
        name: "Mei Chen", role: "Designer", organisation: "Paper Mill",
        followUp: day("2027-01-13"), caresAbout: "Her daughter's school",
        promised: "Tea on Tuesday",
        history: [Interaction(day: day("2026-12-06"), text: "Lunch and a long story", kind: .meal)],
        created: Date(timeIntervalSince1970: 1_790_000_000)
    )
    let reminder = ReminderPlanner.plan([mei], today: day("2027-01-12"), currentHour: 8)[0]
    #expect(reminder.title == "Follow up with Mei Chen")
    #expect(reminder.body == "Designer, Paper Mill.")
    for secret in ["You promised", "Tea on Tuesday", "Her daughter's school", "Lunch and a long story"] {
        #expect(!reminder.title.contains(secret))
        #expect(!reminder.body.contains(secret))
    }
}

@Test func severalPeopleShareOnlyNamesInTheBody() {
    let people = [
        person("Mei Chen", promised: "Tea", followUp: day("2027-01-13")),
        person("Jonas Lindqvist", promised: "A call", followUp: day("2027-01-13")),
    ]
    let reminder = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8)[0]
    #expect(reminder.body == "Jonas Lindqvist, Mei Chen")
    #expect(!reminder.body.contains("promised"))
    #expect(!reminder.body.contains("Tea"))
    #expect(!reminder.body.contains("A call"))
}

@Test func twoPeopleUseFirstNamesInTitle() {
    let people = [
        person("Mei Chen", followUp: day("2027-01-13")),
        person("Jonas Lindqvist", followUp: day("2027-01-13")),
    ]
    let reminder = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8)[0]
    #expect(reminder.title == "Follow up with Jonas and Mei")
    #expect(reminder.body == "Jonas Lindqvist, Mei Chen")
}

@Test func threeOrMorePeopleCountTheOthers() {
    let people = [
        person("Jonas Lindqvist", followUp: day("2027-01-13")),
        person("Mei Chen", followUp: day("2027-01-13")),
        person("Amina Okello", followUp: day("2027-01-13")),
        person("Pieter de Vries", followUp: day("2027-01-13")),
        person("Sofia Rossi", followUp: day("2027-01-13")),
    ]
    let reminder = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8)[0]
    #expect(reminder.title == "Follow up with Amina, Jonas and 3 others")
    #expect(reminder.body == "Amina Okello, Jonas Lindqvist, Mei Chen, Pieter de Vries, Sofia Rossi")
    let twoOthers = people.dropLast()
    let reminder4 = ReminderPlanner.plan(Array(twoOthers), today: day("2027-01-12"), currentHour: 8)[0]
    #expect(reminder4.title == "Follow up with Amina, Jonas and 2 others")
}

@Test func severalBodiesStopAtFiveNames() {
    var people: [Person] = []
    for name in ["Ana", "Ben", "Cleo", "Dov", "Esme", "Fynn", "Gita"] {
        people.append(person("\(name) Zulu", followUp: day("2027-01-13")))
    }
    let reminder = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8)[0]
    #expect(reminder.body == "Ana Zulu, Ben Zulu, Cleo Zulu, Dov Zulu, Esme Zulu and 2 more")
}

@Test func latePeopleAreSeparatedFromAShortenedListOfNames() {
    var people: [Person] = []
    for name in ["Ana", "Ben", "Cleo", "Dov", "Esme", "Fynn", "Gita"] {
        people.append(person("\(name) Zulu", followUp: day("2027-01-13")))
    }
    people.append(person("Late Lina", followUp: day("2027-01-10")))
    people.append(person("Late Omar", followUp: day("2027-01-11")))
    let reminder = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8)[0]
    #expect(reminder.body == "Ana Zulu, Ben Zulu, Cleo Zulu, Dov Zulu, Esme Zulu and 2 more. 2 others are still waiting.")
}

@Test func latePeopleAreMentionedOnTheEarliestReminderOnly() {
    let people = [
        person("Late Lina", followUp: day("2027-01-10")),
        person("Late Omar", followUp: day("2027-01-11")),
        person("Soon Amina", organisation: "Acme", followUp: day("2027-01-14")),
        person("Sooner Mei", role: "Designer", followUp: day("2027-01-13")),
    ]
    let reminders = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8)
    #expect(reminders.count == 2)
    #expect(reminders[0].body == "Designer. 2 others are still waiting.")
    #expect(reminders[1].body == "Acme.")
    let onePassed = ReminderPlanner.plan(
        [person("Late Lina", followUp: day("2027-01-10")), person("Soon Amina", organisation: "Acme", followUp: day("2027-01-14"))],
        today: day("2027-01-12"), currentHour: 8)
    #expect(onePassed[0].body == "Acme. 1 other is still waiting.")
}

@Test func peopleAreOrderedByNameIgnoringCaseAndAccents() {
    let people = [
        person("Zoe Zhang", followUp: day("2027-01-13")),
        person("émile Bernard", followUp: day("2027-01-13")),
        person("Amara Diallo", followUp: day("2027-01-13")),
    ]
    let reminder = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8)[0]
    #expect(reminder.body == "Amara Diallo, émile Bernard, Zoe Zhang")
}

@Test func todayPassedCountsAsLateInTomorrowsReminder() {
    let people = [
        person("Today Tia", followUp: day("2027-01-13")),
        person("Tomorrow Theo", followUp: day("2027-01-14")),
    ]
    let reminders = ReminderPlanner.plan(people, today: day("2027-01-13"), currentHour: 12)
    #expect(reminders.count == 1)
    #expect(reminders[0].body == "1 other is still waiting.")
    #expect(reminders[0].people == [people[1].id])
}

@Test func todayStillWaitingDoesNotCountAsLateInTomorrowsReminder() {
    let people = [
        person("Today Tia", followUp: day("2027-01-13")),
        person("Tomorrow Theo", followUp: day("2027-01-14")),
    ]
    let reminders = ReminderPlanner.plan(people, today: day("2027-01-13"), currentHour: 8)
    #expect(reminders[0].day == day("2027-01-13"))
    #expect(reminders[0].body.isEmpty)
    #expect(reminders[1].body.isEmpty)
}

@Test func negativeLimitReturnsNoReminders() {
    let people = [person("Amina Okello", followUp: day("2027-01-13"))]
    #expect(ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8, limit: -1).isEmpty)
}

@Test func oddInputDoesNotCrash() {
    let people = [
        person("", followUp: day("2027-01-13")),
        person("🙂🙃", followUp: day("2027-01-13")),
        person(String(repeating: "و", count: 500), followUp: day("2027-01-13")),
    ]
    let reminders = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8, limit: 0)
    #expect(reminders.isEmpty)
    let all = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8)
    #expect(all.count == 1)
}
