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

@Test func longTextCoversEveryOutcome() {
    let british = Locale(identifier: "en_GB")
    #expect(DueText.long(nil, today: today, locale: british) == "No follow-up set")
    #expect(DueText.long(today.adding(days: -3), today: today, locale: british) == "Follow-up is 3 days late")
    #expect(DueText.long(today, today: today, locale: british) == "Follow up today")
    #expect(DueText.long(today.adding(days: 1), today: today, locale: british) == "Follow up tomorrow")
    #expect(DueText.long(today.adding(days: 3), today: today, locale: british) == "Follow up on 13 Jan")
    #expect(DueText.long(CalendarDay("2028-01-13")!, today: today, locale: british) == "Follow up on 13 Jan 2028")
}

@Test func dateOmitsTheYearOnlyWhenItMatchesToday() {
    let british = Locale(identifier: "en_GB")
    #expect(DueText.date(CalendarDay("2027-01-13")!, today: today, locale: british) == "13 Jan")
    #expect(DueText.date(CalendarDay("2027-03-14")!, today: today, locale: british) == "14 Mar")
    #expect(DueText.date(CalendarDay("2028-01-13")!, today: today, locale: british) == "13 Jan 2028")
    #expect(DueText.date(CalendarDay("2027-01-13")!, today: today, locale: Locale(identifier: "en_US")) == "Jan 13")
}
