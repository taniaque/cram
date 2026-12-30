import Foundation
import Testing
@testable import CramCore

private let today = CalendarDay("2027-01-10")!
private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

@Test func agoUsesDaysThenWholeWeeks() {
    #expect(DueText.ago(today.adding(days: 1), today: today) == "Today")
    #expect(DueText.ago(today.adding(days: 100), today: today) == "Today")
    #expect(DueText.ago(today.adding(days: -1), today: today) == "Yesterday")
    for days in 2...13 {
        #expect(DueText.ago(today.adding(days: -days), today: today) == "\(days) days ago")
    }
    for (days, weeks) in [(14, 2), (20, 2), (21, 3), (55, 7), (59, 8)] {
        #expect(DueText.ago(today.adding(days: -days), today: today) == "\(weeks) weeks ago")
    }
}

@Test func agoUsesCalendarMonthsFromSixtyDaysAndNeverSaysOneMonth() {
    for (text, words) in [
        ("2026-11-11", "2 months ago"), // exactly sixty days, and not yet two whole months
        ("2026-11-10", "2 months ago"),
        ("2026-10-11", "2 months ago"),
        ("2026-10-10", "3 months ago"),
        ("2026-03-11", "9 months ago"),
        ("2026-02-10", "11 months ago"),
        ("2026-01-20", "11 months ago"),
        ("2026-01-11", "11 months ago"),
        ("2026-01-10", "A year ago"),
    ] {
        #expect(DueText.ago(CalendarDay(text)!, today: today) == words)
    }
}

@Test func agoHandlesLeapDaysAndTheEndOfAMonth() {
    let leapToday = day("2028-02-29")
    #expect(DueText.ago(day("2028-02-28"), today: leapToday) == "Yesterday")
    #expect(DueText.ago(day("2028-02-15"), today: leapToday) == "2 weeks ago")
    #expect(DueText.ago(day("2027-12-31"), today: leapToday) == "2 months ago")
    #expect(DueText.ago(day("2028-01-31"), today: leapToday) == "4 weeks ago")
    #expect(DueText.ago(day("2027-02-28"), today: leapToday) == "A year ago")
    #expect(DueText.ago(day("2026-02-28"), today: leapToday) == "2 years ago")
    let march = day("2027-03-01")
    #expect(DueText.ago(day("2026-12-31"), today: march) == "2 months ago")
    #expect(DueText.ago(day("2027-03-01"), today: march) == "Today")
}

@Test func agoCountsWholeYearsAfterTwelveCalendarMonths() {
    #expect(DueText.ago(day("2026-01-10"), today: today) == "A year ago")
    #expect(DueText.ago(day("2026-01-09"), today: today) == "A year ago")
    #expect(DueText.ago(day("2025-01-11"), today: today) == "A year ago")
    #expect(DueText.ago(day("2025-01-10"), today: today) == "2 years ago")
    #expect(DueText.ago(day("2024-01-11"), today: today) == "2 years ago")
    #expect(DueText.ago(day("2024-01-10"), today: today) == "3 years ago")
}

@Test func shortTextUsesTheSpecifiedUnits() {
    #expect(DueText.short(today.adding(days: -1), today: today) == "1 day late")
    #expect(DueText.short(today.adding(days: -3), today: today) == "3 days late")
    #expect(DueText.short(today.adding(days: -14), today: today) == "2 weeks late")
    #expect(DueText.short(today.adding(days: -60), today: today) == "2 months late")
    #expect(DueText.short(today, today: today) == "Today")
    #expect(DueText.short(today.adding(days: 1), today: today) == "Tomorrow")
    #expect(DueText.short(today.adding(days: 9), today: today) == "9 days")
    #expect(DueText.short(today.adding(days: 14), today: today) == "2 weeks")
    #expect(DueText.short(today.adding(days: 59), today: today) == "8 weeks")
    #expect(DueText.short(today.adding(days: 60), today: today) == "2 months")
    #expect(DueText.short(today.adding(days: 89), today: today) == "3 months")
    #expect(DueText.short(today.adding(days: 344), today: today) == "11 months")
    #expect(DueText.short(today.adding(days: 345), today: today) == "1 year")
    #expect(DueText.short(today.adding(days: 364), today: today) == "1 year")
    #expect(DueText.short(today.adding(days: -345), today: today) == "1 year late")
    #expect(DueText.short(today.adding(days: -364), today: today) == "1 year late")
    #expect(DueText.short(today.adding(days: 365), today: today) == "1 year")
    #expect(DueText.short(today.adding(days: 548), today: today) == "2 years")
}

@Test func longTextNamesTheWeekdayAndFullMonth() {
    let british = Locale(identifier: "en_GB")
    #expect(DueText.long(nil, today: today, locale: british) == "No follow-up set")
    #expect(DueText.long(today.adding(days: -3), today: today, locale: british) == "Follow-up is 3 days late")
    #expect(DueText.long(today, today: today, locale: british) == "Follow up today")
    #expect(DueText.long(today.adding(days: 1), today: today, locale: british) == "Follow up tomorrow")
    #expect(DueText.long(today.adding(days: 3), today: today, locale: british) == "Follow up on Wednesday 13 January")
    #expect(DueText.long(CalendarDay("2028-01-13")!, today: today, locale: british) == "Follow up on Thursday 13 January 2028")
}

@Test func dateUsesTheYearOnlyBeyondThreeHundredDays() {
    let british = Locale(identifier: "en_GB")
    let newYear = CalendarDay("2026-12-30")!
    #expect(DueText.date(CalendarDay("2027-01-13")!, today: newYear, locale: british) == "13 Jan")
    #expect(DueText.date(CalendarDay("2027-01-13")!, today: today, locale: british) == "13 Jan")
    #expect(DueText.date(CalendarDay("2027-03-14")!, today: today, locale: british) == "14 Mar")
    #expect(DueText.date(today.adding(days: 300), today: today, locale: british) == "6 Nov")
    #expect(DueText.date(today.adding(days: 301), today: today, locale: british) == "7 Nov 2027")
    #expect(DueText.date(today.adding(days: -300), today: today, locale: british) == "16 Mar")
    #expect(DueText.date(today.adding(days: -301), today: today, locale: british) == "15 Mar 2026")
    #expect(DueText.date(CalendarDay("2027-01-13")!, today: newYear, locale: Locale(identifier: "en_US")) == "Jan 13")
    #expect(DueText.date(CalendarDay("2028-01-13")!, today: today, locale: british) == "13 Jan 2028")
}
