import Foundation
import Testing
@testable import AlliesCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

/// A fixed moment, so tests never touch the real clock.
private func utc(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

private func person(_ name: String, followUp: CalendarDay? = nil) -> Person {
    Person(name: name, followUp: followUp)
}

struct Moment: Sendable {
    let zone: String
    let year: Int
    let month: Int
    let day: Int
    let hour: Int
    let minute: Int
    let expected: String
}

private func moment(_ zone: String, _ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int, _ expected: String) -> Moment {
    Moment(zone: zone, year: y, month: m, day: d, hour: h, minute: min, expected: expected)
}

@Test(arguments: [
    moment("Pacific/Auckland", 2027, 1, 15, 10, 59, "2027-01-15"),
    moment("Pacific/Auckland", 2027, 1, 15, 11, 1, "2027-01-16"),
    moment("Pacific/Kiritimati", 2027, 1, 15, 9, 59, "2027-01-15"),
    moment("Pacific/Kiritimati", 2027, 1, 15, 10, 1, "2027-01-16"),
    moment("Pacific/Honolulu", 2027, 1, 16, 9, 59, "2027-01-15"),
    moment("Pacific/Honolulu", 2027, 1, 16, 10, 1, "2027-01-16"),
    moment("Asia/Kathmandu", 2027, 1, 15, 18, 14, "2027-01-15"),
    moment("Asia/Kathmandu", 2027, 1, 15, 18, 16, "2027-01-16"),
    moment("Europe/London", 2027, 1, 15, 23, 59, "2027-01-15"),
    moment("Europe/London", 2027, 1, 16, 0, 1, "2027-01-16"),
    moment("America/Sao_Paulo", 2027, 1, 16, 2, 59, "2027-01-15"),
    moment("America/Sao_Paulo", 2027, 1, 16, 3, 1, "2027-01-16"),
])
func theMinuteAroundMidnightLandsOnTheRightDay(_ m: Moment) {
    let timeZone = TimeZone(identifier: m.zone)!
    let date = utc(m.year, m.month, m.day, m.hour, m.minute)
    #expect(CalendarDay(date, in: timeZone) == day(m.expected))
}

@Test(arguments: [
    // London springs forward on 28 March 2027 at 01:00 UTC.
    moment("Europe/London", 2027, 3, 28, 0, 59, "2027-03-28"),
    moment("Europe/London", 2027, 3, 28, 1, 0, "2027-03-28"),
    // London falls back on 31 October 2027 at 01:00 UTC.
    moment("Europe/London", 2027, 10, 31, 0, 59, "2027-10-31"),
    moment("Europe/London", 2027, 10, 31, 1, 0, "2027-10-31"),
    // Auckland ends daylight saving on 4 April 2027 at 03:00 NZDT.
    moment("Pacific/Auckland", 2027, 4, 3, 13, 59, "2027-04-04"),
    moment("Pacific/Auckland", 2027, 4, 3, 14, 1, "2027-04-04"),
    // Auckland starts daylight saving on 26 September 2027 at 02:00 NZST.
    moment("Pacific/Auckland", 2027, 9, 25, 13, 59, "2027-09-26"),
    moment("Pacific/Auckland", 2027, 9, 25, 14, 1, "2027-09-26"),
])
func daylightSavingChangesKeepTheRightDay(_ m: Moment) {
    let timeZone = TimeZone(identifier: m.zone)!
    let date = utc(m.year, m.month, m.day, m.hour, m.minute)
    #expect(CalendarDay(date, in: timeZone) == day(m.expected))
}

@Test(arguments: [
    // In Santiago the clocks jump from 00:00 to 01:00 on 5 September 2027, so that midnight does not exist.
    moment("America/Santiago", 2027, 9, 5, 3, 59, "2027-09-04"),
    moment("America/Santiago", 2027, 9, 5, 4, 0, "2027-09-05"),
    moment("America/Santiago", 2027, 9, 5, 4, 1, "2027-09-05"),
    // In Havana the clocks jump from 00:00 to 01:00 on 14 March 2027.
    moment("America/Havana", 2027, 3, 14, 4, 59, "2027-03-13"),
    moment("America/Havana", 2027, 3, 14, 5, 0, "2027-03-14"),
    moment("America/Havana", 2027, 3, 14, 5, 1, "2027-03-14"),
])
func aMidnightThatDoesNotExistStillGivesOneDay(_ m: Moment) {
    let timeZone = TimeZone(identifier: m.zone)!
    let date = utc(m.year, m.month, m.day, m.hour, m.minute)
    #expect(CalendarDay(date, in: timeZone) == day(m.expected))
}

@Test func leapDaysAndTheTurnOfTheYear() {
    #expect(CalendarDay(year: 2028, month: 2, day: 29) != nil)
    #expect(CalendarDay(year: 2000, month: 2, day: 29) != nil)
    #expect(CalendarDay(year: 2027, month: 2, day: 29) == nil)
    #expect(CalendarDay(year: 2100, month: 2, day: 29) == nil)
    #expect(day("2028-02-28").adding(days: 1) == day("2028-02-29"))
    #expect(day("2028-02-29").adding(days: 1) == day("2028-03-01"))
    #expect(day("2027-02-28").adding(days: 1) == day("2027-03-01"))
    #expect(day("2026-12-31").adding(days: 1) == day("2027-01-01"))
    #expect(day("2027-12-31").adding(days: 1) == day("2028-01-01"))
    #expect(day("2028-12-31").adding(days: 1) == day("2029-01-01"))
    #expect(day("2026-12-31").days(until: day("2027-01-01")) == 1)
    #expect(day("2027-01-01").days(until: day("2026-12-31")) == -1)
}

@Test func addingMonthsClampsToTheEndOfShortMonths() {
    #expect(day("2027-01-29").adding(months: 1) == day("2027-02-28"))
    #expect(day("2027-01-30").adding(months: 1) == day("2027-02-28"))
    #expect(day("2027-01-31").adding(months: 1) == day("2027-02-28"))
    #expect(day("2028-01-29").adding(months: 1) == day("2028-02-29"))
    #expect(day("2028-01-30").adding(months: 1) == day("2028-02-29"))
    #expect(day("2028-01-31").adding(months: 1) == day("2028-02-29"))
    #expect(day("2027-03-31").adding(months: 1) == day("2027-04-30"))
    #expect(day("2027-05-31").adding(months: 1) == day("2027-06-30"))
    #expect(day("2027-08-31").adding(months: 1) == day("2027-09-30"))
    #expect(day("2027-10-31").adding(months: 1) == day("2027-11-30"))
    #expect(day("2027-12-31").adding(months: 1) == day("2028-01-31"))
    #expect(day("2027-01-31").adding(months: 12) == day("2028-01-31"))
}

@Test func addingMonthsManyTimesInARowStaysValid() {
    for start in ["2027-01-29", "2027-01-30", "2027-01-31", "2028-01-29", "2028-01-30", "2028-01-31"] {
        var current = day(start)
        for _ in 0..<48 {
            let next = current.adding(months: 1)
            #expect(next > current)
            #expect(next.month >= 1 && next.month <= 12)
            #expect(next.day >= 1 && next.day <= 31)
            current = next
        }
    }
}

@Test func theDayFollowsTheOwnerFromBerlinToNewYork() {
    let berlin = TimeZone(identifier: "Europe/Berlin")!
    let newYork = TimeZone(identifier: "America/New_York")!
    // 23:30 UTC on 15 January is 00:30 on 16 January in Berlin but still 18:30 on 15 January in New York.
    let landing = utc(2027, 1, 15, 23, 30)
    let berlinDay = CalendarDay(landing, in: berlin)
    let newYorkDay = CalendarDay(landing, in: newYork)
    #expect(berlinDay == day("2027-01-16"))
    #expect(newYorkDay == day("2027-01-15"))

    let people = [
        person("Amina Okello", followUp: day("2027-01-16")),
        person("Bruno Costa", followUp: day("2027-01-15")),
        person("Mei Chen", followUp: day("2027-01-14")),
    ]

    // In Berlin, "today" still means 16 January: Amina is today, Bruno and Mei have passed days.
    let inBerlin = PeopleList(people: people, groups: [], today: berlinDay)
    #expect(inBerlin.count(.today) == 3)
    #expect(inBerlin.count(.upcoming) == 0)
    let berlinSections = inBerlin.sections(.today)
    #expect(berlinSections.map(\.id) == [.waiting, .today])
    #expect(berlinSections.first { $0.id == .waiting }?.people.map(\.name) == ["Mei Chen", "Bruno Costa"])
    #expect(berlinSections.first { $0.id == .today }?.people.map(\.name) == ["Amina Okello"])

    // In New York it is still 15 January: Bruno is today, Mei's day has passed, Amina is upcoming.
    let inNewYork = PeopleList(people: people, groups: [], today: newYorkDay)
    #expect(inNewYork.count(.today) == 2)
    #expect(inNewYork.count(.upcoming) == 1)
    let yorkSections = inNewYork.sections(.today)
    #expect(yorkSections.first { $0.id == .waiting }?.people.map(\.name) == ["Mei Chen"])
    #expect(yorkSections.first { $0.id == .today }?.people.map(\.name) == ["Bruno Costa"])
    let yorkUpcoming = inNewYork.sections(.upcoming).flatMap(\.people).map(\.name)
    #expect(yorkUpcoming == ["Amina Okello"])

    let berlinReminders = ReminderPlanner.plan(people, today: berlinDay, currentHour: 8)
    #expect(berlinReminders.map(\.day) == [day("2027-01-16")])
    #expect(berlinReminders[0].body.contains("2 others are still waiting."))

    let yorkReminders = ReminderPlanner.plan(people, today: newYorkDay, currentHour: 8)
    #expect(yorkReminders.map(\.day) == [day("2027-01-15"), day("2027-01-16")])
    #expect(yorkReminders[0].body.contains("1 other is still waiting."))
}

/// Twelve people over the week of Monday 1 March 2027, two of them with days already passed.
private func weekPeople() -> [Person] {
    [
        person("Lena Braun", followUp: day("2027-02-26")),
        person("Omar Haddad", followUp: day("2027-02-27")),
        person("Amina Okello", followUp: day("2027-03-01")),
        person("Jonas Lindqvist", followUp: day("2027-03-01")),
        person("Mei Chen", followUp: day("2027-03-02")),
        person("Sofia Rossi", followUp: day("2027-03-03")),
        person("Pieter de Vries", followUp: day("2027-03-03")),
        person("Yuki Tanaka", followUp: day("2027-03-04")),
        person("Ana Duarte", followUp: day("2027-03-05")),
        person("Ben Novak", followUp: day("2027-03-05")),
        person("Cleo Martin", followUp: day("2027-03-06")),
        person("Dov Katz", followUp: day("2027-03-07")),
    ]
}

@Test func aWeekInTheLifePlannedMorningAndEvening() {
    let people = weekPeople()
    let weekStart = day("2027-03-01")
    var announced: [Person.ID: Set<CalendarDay>] = [:]

    for offset in 0..<7 {
        let today = weekStart.adding(days: offset)
        for currentHour in [8, 21] {
            let reminders = ReminderPlanner.plan(people, today: today, currentHour: currentHour)
            #expect(reminders.count <= 60)
            // One reminder per day, earliest first.
            #expect(reminders.map(\.day) == reminders.map(\.day).sorted())
            #expect(Set(reminders.map(\.day)).count == reminders.count)
            for reminder in reminders {
                // Nobody is listed twice in the same reminder.
                #expect(Set(reminder.people).count == reminder.people.count)
                for id in reminder.people {
                    announced[id, default: []].insert(reminder.day)
                }
            }
            if currentHour < 9 {
                // In the morning, today's people are announced today.
                let dueToday = people.filter { $0.followUp == today }.map(\.id).sorted { $0.uuidString < $1.uuidString }
                let planned = reminders.first { $0.day == today }?.people.sorted { $0.uuidString < $1.uuidString }
                #expect(planned == dueToday)
            } else {
                // In the evening, today is past: nobody is announced again for today.
                #expect(reminders.allSatisfy { $0.day > today })
            }
        }
        // A smaller limit is respected.
        #expect(ReminderPlanner.plan(people, today: today, currentHour: 8, limit: 3).count <= 3)
    }

    // Nobody is forgotten and nobody is announced for more than one day:
    // each person due during the week is announced exactly on their own day.
    for entry in people {
        guard let due = entry.followUp, due >= weekStart else { continue }
        #expect(announced[entry.id] == [due])
    }
    // The two whose days had passed are never announced again.
    #expect(announced[people[0].id] == nil)
    #expect(announced[people[1].id] == nil)
}

@Test func theLateCountIsRightDuringTheWeek() {
    let people = weekPeople()
    let firstMorning = ReminderPlanner.plan(people, today: day("2027-03-01"), currentHour: 8)
    #expect(firstMorning[0].day == day("2027-03-01"))
    #expect(firstMorning[0].body == "Amina Okello, Jonas Lindqvist 2 others are still waiting.")

    let wednesdayMorning = ReminderPlanner.plan(people, today: day("2027-03-03"), currentHour: 8)
    #expect(wednesdayMorning[0].day == day("2027-03-03"))
    #expect(wednesdayMorning[0].body.hasSuffix("5 others are still waiting."))

    let firstEvening = ReminderPlanner.plan(people, today: day("2027-03-01"), currentHour: 21)
    #expect(firstEvening[0].day == day("2027-03-02"))
    #expect(firstEvening[0].body == "4 others are still waiting.")
}

@Test func fiveHundredPeopleOnOneDayMakeOneReadableReminder() {
    let people = (1...500).map { person("Name\($0) Surname", followUp: day("2027-03-03")) }
    let reminders = ReminderPlanner.plan(people, today: day("2027-03-01"), currentHour: 8)
    #expect(reminders.count == 1)
    let reminder = reminders[0]
    #expect(reminder.day == day("2027-03-03"))
    #expect(reminder.people.count == 500)
    #expect(reminder.title == "Follow up with Name1, Name2 and 498 others")
    #expect(reminder.body == "Name1 Surname, Name2 Surname, Name3 Surname, Name4 Surname, Name5 Surname and 495 more")
    // Short enough to read on a lock screen.
    #expect(reminder.title.count < 100)
    #expect(reminder.body.count < 200)
    #expect(!reminder.title.contains("\n"))
    #expect(!reminder.body.contains("\n"))
}

/// The number of days a short due text stands for, so the range test can check it never jumps backwards.
/// Only days from today on carry a number any more; a passed day shows a date instead.
private func amountIn(_ text: String) -> Int {
    if text == "Today" { return 0 }
    if text == "Tomorrow" { return 1 }
    let words = text.split(separator: " ")
    let value = Int(words[0]) ?? 0
    let multiplier: Int
    switch words[1] {
    case "day", "days": multiplier = 1
    case "week", "weeks": multiplier = 7
    case "month", "months": multiplier = 30
    default: multiplier = 365
    }
    return value * multiplier
}

@Test func shortTextOverAWideRangeNeverJumpsBackwardsAndIsNeverEmpty() {
    let today = day("2027-06-15")
    var previous = Int.min
    for offset in 0...800 {
        let text = DueText.short(today.adding(days: offset), today: today)
        #expect(!text.isEmpty)
        let value = amountIn(text)
        #expect(value >= previous)
        previous = value
    }
    // A day that has passed still says something, as a date.
    for offset in -400..<0 {
        #expect(!DueText.short(today.adding(days: offset), today: today).isEmpty)
    }
}

