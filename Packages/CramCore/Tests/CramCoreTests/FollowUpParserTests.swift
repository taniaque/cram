import Foundation
import Testing
@testable import CramCore

private let today = CalendarDay("2026-12-30")!

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

@Test func relativeDates() {
    let cases: [(String, String)] = [
        ("tomorrow", "2026-12-31"), ("in 2 weeks", "2027-01-13"),
        ("in a week", "2027-01-06"), ("in an day", "2026-12-31"),
        ("in two months", "2027-02-28"), ("in 10 days", "2027-01-09"),
        ("in a year", "2027-12-30"), ("next week", "2027-01-06"),
        ("next month", "2027-01-30"), ("next year", "2027-12-30"),
        ("in 999 days", "2029-09-24")
    ]
    for (text, expected) in cases {
        #expect(FollowUpParser.parse(text, today: today)?.day == day(expected))
    }
    #expect(FollowUpParser.parse("IN ONE MONTH", today: day("2027-01-31"))?.day == day("2027-02-28"))
    #expect(FollowUpParser.parse("in 0 days", today: today) == nil)
    #expect(FollowUpParser.parse("in 1000 days", today: today) == nil)
    #expect(FollowUpParser.parse("in 999999999999999999999999999999 years", today: today) == nil)
}

@Test func everySpelledNumberAndSingularUnitWorks() {
    let numbers = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
    for (index, number) in numbers.enumerated() {
        #expect(FollowUpParser.parse("in \(number) days", today: today)?.day == today.adding(days: index + 1))
    }
    #expect(FollowUpParser.parse("in 1 day", today: today)?.day == today.adding(days: 1))
    #expect(FollowUpParser.parse("in a month", today: today)?.day == day("2027-01-30"))
    #expect(FollowUpParser.parse("in thirteen days", today: today) == nil)
    #expect(FollowUpParser.parse("Coffee ☕️ tomorrow!", today: today)?.day == day("2026-12-31"))
}

@Test func weekdayDatesAreAlwaysAfterToday() {
    for text in ["on Friday", "next Friday", "this Friday", "ON FRIDAY"] {
        #expect(FollowUpParser.parse("Remind me " + text, today: today)?.day == day("2027-01-01"))
    }
    #expect(FollowUpParser.parse("next Friday", today: today)?.day == day("2027-01-01"))
    #expect(FollowUpParser.parse("remind me on Wednesday", today: today)?.day == day("2027-01-06"))
    #expect(FollowUpParser.parse("next Sunday", today: today)?.day == day("2027-01-03"))
}

@Test func absoluteDates() {
    let cases: [(String, String)] = [
        ("on 14 March", "2027-03-14"), ("on March 14", "2027-03-14"),
        ("on 14 March 2027", "2027-03-14"), ("14 March 2027", "2027-03-14"),
        ("on March 14, 2027", "2027-03-14"),
        ("on 14th of March", "2027-03-14"), ("on 2027-03-14", "2027-03-14"),
        ("on 14 MAR 2027", "2027-03-14"), ("on Sept 14 2027", "2027-09-14")
    ]
    for (text, expected) in cases {
        #expect(FollowUpParser.parse("Remind me " + text, today: today)?.day == day(expected))
    }
    #expect(FollowUpParser.parse("remind me on 29 February", today: day("2027-03-01"))?.day == day("2028-02-29"))
    #expect(FollowUpParser.parse("remind me on 30 December", today: today)?.day == day("2027-12-30"))
    #expect(FollowUpParser.parse("remind me on 31 February 2027", today: today) == nil)
    #expect(FollowUpParser.parse("remind me on 14 March 2019", today: today) == nil)
}

@Test func cuesChooseTheFirstDateAfterTheLastCueInTheSentence() {
    #expect(FollowUpParser.parse("Coffee, wants the term sheet. Follow up in 2 weeks", today: today)?.day == day("2027-01-13"))
    #expect(FollowUpParser.parse("Follow up tomorrow, he is away in 2 weeks", today: today)?.day == day("2026-12-31"))
    #expect(FollowUpParser.parse("Ping next week, then check back tomorrow", today: today)?.day == day("2026-12-31"))
    #expect(FollowUpParser.parse("Ping next week. Check back tomorrow", today: today)?.day == day("2026-12-31"))
    #expect(FollowUpParser.parse("Ping next week\r\nCheck back tomorrow", today: today)?.day == day("2026-12-31"))
    #expect(FollowUpParser.parse("Remind me in 2 weeks. He is away tomorrow", today: today)?.day == day("2027-01-13"))
    #expect(FollowUpParser.parse("Follow up; he is away in 2 weeks", today: today)?.day == day("2027-01-13"))
    #expect(FollowUpParser.parse("Follow up on Friday, lunch next month", today: today)?.day == day("2027-01-01"))
    #expect(FollowUpParser.parse("Follow up yesterday, remind me tomorrow", today: today)?.day == day("2026-12-31"))
}

@Test func allCuesWork() {
    for cue in ["follow up", "follow-up", "followup", "remind me", "check in", "check back",
                "catch up", "ping", "call back", "get back", "talk again", "speak again", "again"] {
        #expect(FollowUpParser.parse("\(cue) tomorrow", today: today)?.day == day("2026-12-31"))
    }
}

@Test func uncuedTextMustEndInARelativeDate() {
    for text in ["in 2 weeks", "IN 2 WEEKS", "next month", "Tomorrow", "Coffee tomorrow!!!  ",
                 "Coffee in a week.\r\n"] {
        #expect(FollowUpParser.parse(text, today: today)?.day != nil)
    }
    #expect(FollowUpParser.parse("Back in March 2019", today: today) == nil)
    #expect(FollowUpParser.parse("We met in a week full of meetings", today: today) == nil)
    #expect(FollowUpParser.parse("She closed the round on Friday", today: today) == nil)
    #expect(FollowUpParser.parse("Tomorrow he is away", today: today) == nil)
    #expect(FollowUpParser.parse("on 14 March", today: today) == nil)
    #expect(FollowUpParser.parse("within 2 weeks", today: today) == nil)
    #expect(FollowUpParser.parse("cumin a week", today: today) == nil)
    #expect(FollowUpParser.parse("in 2 weeks later", today: today) == nil)
    #expect(FollowUpParser.parse("tomorrow 🎉", today: today) == nil)
    #expect(FollowUpParser.parse("tomorrow ☕️!", today: today) == nil)
    #expect(FollowUpParser.parse("back in 2 weeks", today: today)?.day == day("2027-01-13"))
}

@Test func matchRangePointsAtTheDateInTheOriginalText() throws {
    let text = "Coffee ☕️. Follow up in 2 weeks!!!"
    let match = try #require(FollowUpParser.parse(text, today: today))
    #expect(text[match.range] == "in 2 weeks")
    #expect(match.day == day("2027-01-13"))
}

@Test func uncuedForeignTextKeepsOriginalIndices() {
    let texts = [
        String(decoding: Array("🎉 Café. Follow up in 2 weeks".utf16), as: UTF16.self),
        String(decoding: Array("🎉 Café in 2 weeks!!!".utf16), as: UTF16.self),
        NSString(string: "🎉 Café in 2 weeks!!!") as String
    ]
    for text in texts {
        let match = FollowUpParser.parse(text, today: today)
        #expect(match?.day == day("2027-01-13"))
        #expect(match.map { text[$0.range] } == "in 2 weeks")
    }
}

@Test func oddTextIsSafe() {
    for text in ["", "   ", "🎉", "مرحبا", String(repeating: "a", count: 20_000) + " in 2 weeks"] {
        _ = FollowUpParser.parse(text, today: today)
    }
    #expect(FollowUpParser.parse("", today: today) == nil)
    #expect(FollowUpParser.parse("🎉", today: today) == nil)
    #expect(FollowUpParser.parse("مرحبا", today: today) == nil)
}

@Test func veryLongNotesStaySafeAndQuick() {
    let long = String(repeating: "Met Amina for coffee and talked about the roadmap. ", count: 1000) + "follow up in 2 weeks"
    #expect(long.count > 50_000 / 2)
    let match = FollowUpParser.parse(long, today: today)
    #expect(match?.day == day("2027-01-13"))
    #expect(match.map { long[$0.range] } == "in 2 weeks")
    let longTrap = String(repeating: "raised in 6m tranches and ", count: 1500) + "sold"
    #expect(FollowUpParser.parse(longTrap, today: today) == nil)
}
