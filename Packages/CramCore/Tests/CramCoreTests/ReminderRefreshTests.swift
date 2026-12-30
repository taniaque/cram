import Foundation
import Testing
@testable import CramCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

/// A fixed moment in UTC, so tests never touch the real clock.
private func utc(_ text: String, _ hour: Int = 0) -> Date {
    let day = CalendarDay(text)!
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hour))!
}

@Test func remindersArePlannedAnewAfterAChangeADayOrAClockCheck() {
    #expect(ReminderRefresh.needed(libraryChanged: true, dayChanged: false, timePassed: false))
    #expect(ReminderRefresh.needed(libraryChanged: false, dayChanged: true, timePassed: false))
    // A look at the clock replans even when nothing has changed: the hour may have passed
    // the reminder hour, so today's reminder can appear or disappear.
    #expect(ReminderRefresh.needed(libraryChanged: false, dayChanged: false, timePassed: true))
    #expect(ReminderRefresh.needed(libraryChanged: true, dayChanged: true, timePassed: true))
    #expect(!ReminderRefresh.needed(libraryChanged: false, dayChanged: false, timePassed: false))
}

@Test func theNextCheckWaitsForMidnightAndNeverLiesInThePast() {
    let zone = TimeZone(identifier: "UTC")!
    let today = day("2027-03-01")
    // An hour before midnight.
    #expect(ReminderRefresh.secondsUntilNextCheck(today: today, from: utc("2027-03-01", 23), in: zone) == 3600)
    // At the start of the day, a whole day away.
    #expect(ReminderRefresh.secondsUntilNextCheck(today: today, from: utc("2027-03-01", 0), in: zone) == 86400)
    // Exactly at the next midnight, or past it when the clock has jumped: one second, never zero or less.
    #expect(ReminderRefresh.secondsUntilNextCheck(today: today, from: utc("2027-03-02", 0), in: zone) == 1)
    #expect(ReminderRefresh.secondsUntilNextCheck(today: today, from: utc("2027-03-02", 6), in: zone) == 1)
}

@Test func theNextCheckFollowsTheOwnerAroundTheWorld() {
    let berlin = TimeZone(identifier: "Europe/Berlin")!
    // Noon UTC on 1 March is 13:00 in Berlin; Berlin's next midnight is 23:00 UTC.
    #expect(ReminderRefresh.secondsUntilNextCheck(today: day("2027-03-01"), from: utc("2027-03-01", 12), in: berlin) == 39600)
}
