import Foundation
import Testing
@testable import AlliesCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private func person(
    _ name: String, role: String = "", organisation: String = "",
    followUp: CalendarDay? = nil, deleted: Date? = nil
) -> Person {
    Person(
        name: name, role: role, organisation: organisation,
        followUp: followUp, deleted: deleted
    )
}

private func notification(_ reminder: Reminder) -> DeliveredReminder {
    DeliveredReminder(id: reminder.id, title: reminder.title, body: reminder.body)
}

@Test func aDeliveredReminderStaysWhileItsDayStillReadsTheSame() {
    let people = [person("Amina Okello", organisation: "Baobab", followUp: day("2027-01-13"))]
    let reminder = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8)[0]
    #expect(ReminderPlanner.deliveredToRemove(
        [notification(reminder)], people: people, today: day("2027-01-12"), enabled: true
    ).isEmpty)
}

@Test func aDeliveredReminderGoesWhenNobodyIsWaitingOnItsDay() {
    let reminder = ReminderPlanner.plan(
        [person("Amina Okello", followUp: day("2027-01-13"))],
        today: day("2027-01-12"), currentHour: 8
    )[0]
    #expect(ReminderPlanner.deliveredToRemove(
        [notification(reminder)], people: [], today: day("2027-01-12"), enabled: true
    ) == [reminder.id])
}

@Test func gettingInTouchMovingAFollowUpAndDeletingAllMakeItGo() {
    let original = person("Amina Okello", followUp: day("2027-01-13"))
    let reminder = ReminderPlanner.plan(
        [original], today: day("2027-01-12"), currentHour: 8
    )[0]
    for changed in [
        person("Amina Okello"),
        person("Amina Okello", followUp: day("2027-01-20")),
        person("Amina Okello", followUp: day("2027-01-13"), deleted: Date(timeIntervalSince1970: 0)),
    ] {
        #expect(ReminderPlanner.deliveredToRemove(
            [notification(reminder)], people: [changed], today: day("2027-01-12"), enabled: true
        ) == [reminder.id])
    }
}

@Test func changedNamesAndChangedWordsBothMakeADeliveredReminderGo() {
    let amina = person("Amina Okello", role: "Director", followUp: day("2027-01-13"))
    let jonas = person("Jonas Lindqvist", followUp: day("2027-01-13"))
    let both = ReminderPlanner.plan([amina, jonas], today: day("2027-01-12"), currentHour: 8)[0]
    let solo = ReminderPlanner.plan([amina], today: day("2027-01-12"), currentHour: 8)[0]
    #expect(ReminderPlanner.deliveredToRemove(
        [notification(both)], people: [amina], today: day("2027-01-12"), enabled: true
    ) == [both.id])
    let renamed = person("Amina changed", role: "Director", followUp: day("2027-01-13"))
    let changedRole = person("Amina Okello", role: "Adviser", followUp: day("2027-01-13"))
    #expect(ReminderPlanner.deliveredToRemove(
        [notification(solo)], people: [renamed], today: day("2027-01-12"), enabled: true
    ) == [solo.id])
    #expect(ReminderPlanner.deliveredToRemove(
        [notification(solo)], people: [changedRole], today: day("2027-01-12"), enabled: true
    ) == [solo.id])
}

@Test func onlyStaleDeliveredRemindersAreRemovedAndOtherNotificationsAreLeftAlone() {
    let amina = person("Amina Okello", followUp: day("2027-01-13"))
    let mei = person("Mei Chen", followUp: day("2027-01-15"))
    let reminders = ReminderPlanner.plan([amina, mei], today: day("2027-01-12"), currentHour: 8)
    let foreign = DeliveredReminder(id: "another-app", title: "Hello", body: "World")
    #expect(ReminderPlanner.deliveredToRemove(
        [notification(reminders[0]), notification(reminders[1]), foreign],
        people: [mei], today: day("2027-01-12"), enabled: true
    ) == [reminders[0].id])
}

@Test func switchingRemindersOffRemovesEveryAlliesNotificationButNotAnotherApps() {
    let reminder = ReminderPlanner.plan(
        [person("Amina Okello", followUp: day("2027-01-13"))],
        today: day("2027-01-12"), currentHour: 8
    )[0]
    let foreign = DeliveredReminder(id: "another-app", title: "Hello", body: "World")
    #expect(ReminderPlanner.deliveredToRemove(
        [notification(reminder), foreign], people: [], today: day("2027-01-12"), enabled: false
    ) == [reminder.id])
}

@Test func oddDeliveredTextIsHandledWithoutCrashing() {
    let reminder = ReminderPlanner.plan(
        [person("🙂", followUp: day("2027-01-13"))],
        today: day("2027-01-12"), currentHour: 8
    )[0]
    let notifications = [
        DeliveredReminder(id: "", title: "", body: ""),
        DeliveredReminder(id: "followup-2027-02-30", title: "Bad", body: "Bad"),
        DeliveredReminder(id: reminder.id, title: String(repeating: "و", count: 500), body: "\r\n"),
        notification(reminder),
    ]
    #expect(ReminderPlanner.deliveredToRemove(
        notifications, people: [person("🙂", followUp: day("2027-01-13"))],
        today: day("2027-01-12"), enabled: true
    ) == [notifications[2].id])
}

@Test func deliveredRemindersInTheOldAndNewShortenedFormsStay() {
    var people: [Person] = []
    for name in ["Ana", "Ben", "Cleo", "Dov", "Esme", "Fynn", "Gita"] {
        people.append(person("\(name) Zulu", followUp: day("2027-01-13")))
    }
    people.append(person("Late Lina", followUp: day("2027-01-10")))
    people.append(person("Late Omar", followUp: day("2027-01-11")))
    let current = ReminderPlanner.plan(people, today: day("2027-01-12"), currentHour: 8)[0]
    let names = "Ana Zulu, Ben Zulu, Cleo Zulu, Dov Zulu, Esme Zulu and 2 more"
    for body in [current.body, names + " 2 others are still waiting.", names + ". 2 others are still waiting."] {
        let delivered = DeliveredReminder(id: current.id, title: current.title, body: body)
        #expect(ReminderPlanner.deliveredToRemove(
            [delivered], people: people, today: day("2027-01-12"), enabled: true
        ).isEmpty)
    }
}

@Test func aDeliveredReminderThatAlsoCountsLatePeopleStays() {
    let mei = person("Mei Chen", followUp: day("2027-01-04"))
    let jonas = person("Jonas Lindqvist", followUp: day("2027-01-05"))
    for role in ["", "Director"] {
        let amina = person("Amina Okello", role: role, followUp: day("2027-01-13"))
        let reminder = ReminderPlanner.plan([amina, mei, jonas], today: day("2027-01-12"), currentHour: 8)[0]
        #expect(reminder.body.hasSuffix("2 others are still waiting."))
        #expect(ReminderPlanner.deliveredToRemove(
            [notification(reminder)], people: [amina, mei, jonas], today: day("2027-01-13"), enabled: true
        ).isEmpty)
        #expect(ReminderPlanner.deliveredToRemove(
            [notification(reminder)], people: [mei, jonas], today: day("2027-01-13"), enabled: true
        ) == [reminder.id])
    }
}
