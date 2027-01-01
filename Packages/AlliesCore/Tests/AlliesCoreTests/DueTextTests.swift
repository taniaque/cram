import Foundation
import Testing
@testable import AlliesCore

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
    // A day that has passed shows its date, not a number of days.
    #expect(DueText.short(today.adding(days: -1), today: today) == "9 Jan")
    #expect(DueText.short(today.adding(days: -3), today: today) == "7 Jan")
    #expect(DueText.short(today.adding(days: -14), today: today) == "27 Dec")
    #expect(DueText.short(today.adding(days: -60), today: today) == "11 Nov")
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
    // Far enough back, the date carries its year.
    #expect(DueText.short(today.adding(days: -345), today: today) == "30 Jan 2026")
    #expect(DueText.short(today.adding(days: -364), today: today) == "11 Jan 2026")
    #expect(DueText.short(today.adding(days: 365), today: today) == "1 year")
    #expect(DueText.short(today.adding(days: 548), today: today) == "2 years")
}

@Test func longTextNamesTheWeekdayAndFullMonth() {
    let british = Locale(identifier: "en_GB")
    #expect(DueText.long(nil, today: today, locale: british) == "No follow-up set")
    #expect(DueText.long(today.adding(days: -3), today: today, locale: british) == "Planned for Thursday 7 January")
    #expect(DueText.long(today, today: today, locale: british) == "Follow up today")
    #expect(DueText.long(today.adding(days: 1), today: today, locale: british) == "Follow up tomorrow")
    #expect(DueText.long(today.adding(days: 3), today: today, locale: british) == "Follow up on Wednesday 13 January")
    #expect(DueText.long(CalendarDay("2028-01-13")!, today: today, locale: british) == "Follow up on Thursday 13 January 2028")
    #expect(DueText.long(CalendarDay("2026-12-27")!, today: today, locale: british) == "Planned for Sunday 27 December")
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

private let fixed = Date(timeIntervalSince1970: 1_790_000_000)

private func person(
    _ name: String, followUp: CalendarDay?, history: [Interaction] = []
) -> Person {
    Person(name: name, followUp: followUp, history: history, created: fixed)
}

private func entry(_ text: String, on dayText: String, noReply: Bool = false) -> Interaction {
    Interaction(day: day(dayText), text: text, kind: .note, created: fixed, noReply: noReply)
}

@Test func shortForAPersonAheadAndTodayReadAsForADay() {
    let ahead = person("Amina Okello", followUp: today.adding(days: 9), history: [
        entry("Lunch", on: "2026-12-20"),
    ])
    #expect(DueText.short(for: ahead, today: today) == "9 days")
    let tomorrow = person("Jonas Lindqvist", followUp: today.adding(days: 1))
    #expect(DueText.short(for: tomorrow, today: today) == "Tomorrow")
    let dueToday = person("Mei Chen", followUp: today, history: [entry("Lunch", on: "2026-12-20")])
    #expect(DueText.short(for: dueToday, today: today) == "Today")
}

@Test func shortForAPersonWithAPassedDayAndHistorySaysHowLongAgo() {
    // 21 days before Sunday 10 January is 20 December, three whole weeks.
    let amina = person("Amina Okello", followUp: day("2027-01-05"), history: [
        entry("Newest", on: "2026-12-20"),
        entry("Older", on: "2026-11-01"),
    ])
    #expect(DueText.short(for: amina, today: today) == "3 weeks ago")
    let yesterday = person("Jonas Lindqvist", followUp: day("2027-01-02"), history: [
        entry("Lunch", on: "2027-01-09"),
    ])
    #expect(DueText.short(for: yesterday, today: today) == "Yesterday")
}

@Test func shortForAPersonWithAPassedDayAndNoHistoryShowsTheDate() {
    let mei = person("Mei Chen", followUp: day("2026-12-27"))
    #expect(DueText.short(for: mei, today: today) == "27 Dec")
}

@Test func shortForAPersonWithoutAFollowUpIsNil() {
    #expect(DueText.short(for: person("No Date Nia", followUp: nil), today: today) == nil)
}

@Test func longForAPersonWithoutAFollowUpSaysSo() {
    #expect(DueText.long(for: person("No Date Nia", followUp: nil), today: today) == "No follow-up set")
}

@Test func longForAPersonAheadAndTodayReadAsForADay() {
    let british = Locale(identifier: "en_GB")
    let ahead = person("Amina Okello", followUp: today.adding(days: 3), history: [
        entry("Lunch", on: "2026-12-20"),
    ])
    #expect(DueText.long(for: ahead, today: today, locale: british) == "Follow up on Wednesday 13 January")
    let dueToday = person("Mei Chen", followUp: today)
    #expect(DueText.long(for: dueToday, today: today, locale: british) == "Follow up today")
    let tomorrow = person("Jonas Lindqvist", followUp: today.adding(days: 1))
    #expect(DueText.long(for: tomorrow, today: today, locale: british) == "Follow up tomorrow")
}

@Test func longForAPersonWithAPassedDayAndHistorySaysWhenYouWereLastInTouch() {
    let british = Locale(identifier: "en_GB")
    let amina = person("Amina Okello", followUp: day("2027-01-05"), history: [
        entry("Newest", on: "2026-12-20"),
        entry("Older", on: "2026-11-01"),
    ])
    #expect(DueText.long(for: amina, today: today, locale: british) == "Last in touch 3 weeks ago")
    let yesterday = person("Jonas Lindqvist", followUp: day("2027-01-02"), history: [
        entry("Lunch", on: "2027-01-09"),
    ])
    #expect(DueText.long(for: yesterday, today: today, locale: british) == "Last in touch yesterday")
    let aYear = person("Mei Chen", followUp: day("2027-01-02"), history: [
        entry("Lunch", on: "2026-01-10"),
    ])
    #expect(DueText.long(for: aYear, today: today, locale: british) == "Last in touch a year ago")
}

@Test func longForAPersonWithNoReplyNamesTheDayInFull() {
    let british = Locale(identifier: "en_GB")
    let mei = person("Mei Chen", followUp: day("2027-01-05"), history: [
        entry("Emailed again", on: "2026-12-06", noReply: true),
        entry("First email", on: "2026-11-20", noReply: true),
    ])
    #expect(DueText.long(for: mei, today: today, locale: british) == "No reply since 20 November")
    // Far enough back that DueText.date would show the year, the year comes too.
    let old = person("Jonas Lindqvist", followUp: day("2027-01-05"), history: [
        entry("Emailed", on: "2025-12-06", noReply: true),
    ])
    #expect(DueText.long(for: old, today: today, locale: british) == "No reply since 6 December 2025")
}

@Test func longForAPersonWithAPassedDayAndNoHistoryKeepsThePlannedDay() {
    let british = Locale(identifier: "en_GB")
    let mei = person("Mei Chen", followUp: day("2026-12-27"))
    #expect(DueText.long(for: mei, today: today, locale: british) == "Planned for Sunday 27 December")
}
