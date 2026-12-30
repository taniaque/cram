import Foundation
import Testing
@testable import CramCore

private let today = CalendarDay("2027-01-10")!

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
