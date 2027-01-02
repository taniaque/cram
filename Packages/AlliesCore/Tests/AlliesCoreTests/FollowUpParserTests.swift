import Foundation
import Testing
@testable import AlliesCore

private let today = CalendarDay("2026-12-30")!
private let monday = CalendarDay("2027-03-01")!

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

@Test func refusalsSetNoDateOnlyBesideTheCue() {
    for text in [
        "Please do not follow up in 2 weeks", "Don't remind me in 3 days",
        "Don’t remind me in 3 days", "No need to ping in 2 weeks",
        "Follow up not in 2 weeks", "never chase again in 2 weeks",
        "No follow-up tomorrow", "no follow up next week", "no need to follow up in May"
    ] {
        #expect(FollowUpParser.parse(text, today: monday) == nil)
    }
    #expect(FollowUpParser.parse("Not happy with the draft. Follow up in 2 weeks", today: monday)?.day == day("2027-03-15"))
    #expect(FollowUpParser.parse("She does not like calls, follow up in 2 weeks", today: monday)?.day == day("2027-03-15"))
    #expect(FollowUpParser.parse("Do not follow up in 2 weeks. Ping Amina tomorrow", today: monday)?.day == day("2027-03-02"))
}

@Test func aRefusalBeforeNeedHaveWantOrPlanToSetsNoDate() {
    for text in [
        "I don't need to follow up in 2 weeks", "I don’t need to follow up in 2 weeks",
        "I do not want to call back in 2 weeks", "No need to ping in 2 weeks",
        "We don't have to catch up in 2 weeks", "I never plan to call back in 2 weeks"
    ] {
        #expect(FollowUpParser.parse(text, today: today) == nil, "\(text)")
    }
    #expect(FollowUpParser.parse("I need to follow up in 2 weeks", today: today)?.day == day("2027-01-13"))
    #expect(FollowUpParser.parse("I want to call her in 2 weeks", today: today)?.day == day("2027-01-13"))
}

@Test func anOpeningDateBeforeTheCueCountsWhenNoDateFollows() {
    let cases: [(String, String)] = [
        ("In 2 weeks, follow up with Amina", "2027-03-15"),
        ("Tomorrow, ping Amina", "2027-03-02"),
        ("On 14 March, remind me to call", "2027-03-14"),
        ("Friday, check back", "2027-03-05")
    ]
    for (text, expected) in cases {
        #expect(FollowUpParser.parse(text, today: monday)?.day == day(expected))
    }
    #expect(FollowUpParser.parse("Tomorrow, follow up on 14 March", today: monday)?.day == day("2027-03-14"))
    #expect(FollowUpParser.parse("Met on Friday, catch up went well", today: monday) == nil)
    #expect(FollowUpParser.parse("Friday, catch up went well", today: monday) == nil)
    #expect(FollowUpParser.parse("We met on Friday, catch up went well", today: monday) == nil)
}

@Test func whitespaceInsideCuesAndDatesIsInterchangeable() {
    #expect(FollowUpParser.parse("Follow  up in 2 weeks", today: monday)?.day == day("2027-03-15"))
    #expect(FollowUpParser.parse("follow up in 2\u{00A0}weeks", today: monday)?.day == day("2027-03-15"))
    #expect(FollowUpParser.parse("Remind\tme on 14\u{00A0}March", today: monday)?.day == day("2027-03-14"))
}

@Test func abbreviatedMonthsDoNotEndTheSentence() {
    let cases: [(String, String)] = [
        ("Follow up on Mar. 14", "2027-03-14"),
        ("Follow up on Sept. 3", "2027-09-03"),
        ("Follow up on 14 Mar.", "2027-03-14")
    ]
    for (text, expected) in cases {
        #expect(FollowUpParser.parse(text, today: monday)?.day == day(expected))
    }
}

@Test func aCoupleNeedsNoOf() {
    #expect(FollowUpParser.parse("Follow up in a couple weeks", today: monday)?.day == day("2027-03-15"))
    #expect(FollowUpParser.parse("Follow up in a couple of weeks", today: monday)?.day == day("2027-03-15"))
}

@Test func aWeekdayAndDateMakeOneFullDate() {
    let cases = [
        ("follow up on Friday, 12 March", "2027-03-12", "on Friday, 12 March"),
        ("follow up on Thursday 11 March 2027", "2027-03-11", "on Thursday 11 March 2027")
    ]
    for (text, expected, range) in cases {
        let match = FollowUpParser.parse(text, today: monday)
        #expect(match?.day == day(expected))
        #expect(match.map { String(text[$0.range]) } == Optional(range))
    }
}

@Test func numericDatesRequireOnePossibleReading() {
    let cases: [(String, String)] = [
        ("14/03/2027", "2027-03-14"), ("14.03.2027", "2027-03-14"),
        ("2027.03.14", "2027-03-14"), ("03/14/2027", "2027-03-14")
    ]
    for (date, expected) in cases {
        #expect(FollowUpParser.parse("Follow up on \(date)", today: monday)?.day == day(expected))
    }
    #expect(FollowUpParser.parse("Follow up on 03/04/2027", today: monday) == nil)
    #expect(FollowUpParser.parse("Follow up on 31/02/2027", today: monday) == nil)
}

@Test func endMarkersWorkAfterACue() {
    #expect(FollowUpParser.parse("Follow up EOM", today: monday)?.day == day("2027-03-31"))
    #expect(FollowUpParser.parse("Follow up EOW", today: monday)?.day == day("2027-03-05"))
    #expect(FollowUpParser.parse("Follow up EOY", today: monday)?.day == day("2027-12-31"))
    #expect(FollowUpParser.parse("Follow up end of next April", today: monday)?.day == day("2027-04-30"))
    #expect(FollowUpParser.parse("Follow up end of April", today: monday)?.day == day("2027-04-30"))
}

@Test func followingUpWithSomeoneKeepsItsExistingMeaning() {
    let text = "Following up with Amina in 2 weeks"
    let match = FollowUpParser.parse(text, today: monday)
    #expect(match?.day == day("2027-03-15"))
    #expect(match.map { text[$0.range] } == "in 2 weeks")
}

@Test func hyphenatedCuesAndShortUnitsDoNotMakeFalseMatches() {
    #expect(FollowUpParser.parse("Ping-pong with Amina tomorrow, then lunch", today: monday) == nil)
    #expect(FollowUpParser.parse("Follow up in 6m tranches with Amina", today: monday) == nil)
    #expect(FollowUpParser.parse("Follow up in 6m with Amina", today: monday)?.day == day("2027-09-01"))
    #expect(FollowUpParser.parse("Follow up in 6m. Amina is away", today: monday)?.day == day("2027-09-01"))
    #expect(FollowUpParser.parse("Follow up in 6m, then call", today: monday)?.day == day("2027-09-01"))
    #expect(FollowUpParser.parse("Follow up in 6m about the plan", today: monday)?.day == day("2027-09-01"))
    #expect(FollowUpParser.parse("Follow up in 6m on the plan", today: monday)?.day == day("2027-09-01"))
    #expect(FollowUpParser.parse("Follow up in 6m to discuss", today: monday)?.day == day("2027-09-01"))
}

@Test func shortUnitsWorkInTheMiddleOfASentence() {
    let today = CalendarDay("2027-03-01")!
    for (text, day) in [
        ("Follow up in 2w and send the deck", "2027-03-15"), ("Ping in 3d if she is silent", "2027-03-04"),
        ("Follow up in 2w time", "2027-03-15"), ("Follow up in 6m please", "2027-09-01")
    ] {
        #expect(FollowUpParser.parse(text, today: today)?.day == CalendarDay(day), "\(text)")
    }
}

@Test func aDateEndsWithItsLine() {
    let today = CalendarDay("2027-03-01")!
    #expect(FollowUpParser.parse("Follow up 14 March\n2000 euros are due", today: today)?.day == CalendarDay("2027-03-14"))
    #expect(FollowUpParser.parse("Follow up in 2\nweeks were lost", today: today) == nil)
}

@Test func aWeekdayWithADateInFigures() {
    let today = CalendarDay("2027-03-01")!
    #expect(FollowUpParser.parse("Follow up on Sunday 14/03/2027", today: today)?.day == CalendarDay("2027-03-14"))
}

@Test func everyFormOfNoIsARefusalButAnOrdinaryNotIsNot() {
    let today = CalendarDay("2027-03-01")!
    for text in ["Won't follow up in 2 weeks", "She said we can’t chase in 2 weeks", "Cannot call back in 2 weeks"] {
        #expect(FollowUpParser.parse(text, today: today) == nil, "\(text)")
    }
    for text in ["If not, follow up in 2 weeks", "Do not forget to follow up in 2 weeks", "Not sure yet, ping in 2 weeks"] {
        #expect(FollowUpParser.parse(text, today: today)?.day == CalendarDay("2027-03-15"), "\(text)")
    }
}

@Test func anEarlierCueKeepsItsDateWhenALaterCueHasNone() {
    let text = "Coffee. Follow up in 2 weeks. Will call again."
    let match = FollowUpParser.parse(text, today: today)
    #expect(match?.day == day("2027-01-13"))
    #expect(match.map { text[$0.range] } == "in 2 weeks")
    #expect(FollowUpParser.parse("In 2 weeks, follow up with Amina. Will call again.", today: today)?.day == day("2027-01-13"))
    #expect(FollowUpParser.parse("Follow up in 2 weeks. Ping tomorrow. Will call again.", today: today)?.day == day("2026-12-31"))
    #expect(FollowUpParser.parse("Follow up in 2 weeks. It was good to see her again.", today: today)?.day == day("2027-01-13"))
    #expect(FollowUpParser.parse("Follow up in 2 weeks. No, don't call back.", today: today) == nil)
    #expect(FollowUpParser.withoutFollowUp("Follow up soon. Will call again.") == " soon. Will call .")
}

@Test func thePhraseStaysTheSameWhileOtherWordsChange() {
    let today = CalendarDay("2027-03-01")!
    let first = FollowUpParser.parse("Coffee. Follow up in 2 weeks", today: today)
    let longer = FollowUpParser.parse("Coffee with Mei. Follow up in 2 weeks please", today: today)
    let other = FollowUpParser.parse("Coffee. Follow up in 3 weeks", today: today)
    #expect(first?.phrase.contains("in 2 weeks") == true)
    #expect(first?.phrase == longer?.phrase)
    #expect(first?.phrase != other?.phrase)
}

@Test func aCatchUpThatWasIsNoPlan() {
    for text in [
        "Had a catch up on Monday.", "Had a catch up on Monday. Great to see her again.",
        "We had our long overdue catch up on Friday", "Had a quick check in on 4 January. Lovely to talk again!"
    ] {
        #expect(FollowUpParser.parse(text, today: today) == nil, "\(text)")
    }
    for (text, expected) in [
        ("Follow up in 2 weeks. Had a catch up on Monday.", "2027-01-13"),
        ("Had a catch up on Monday. Follow up in 2 weeks", "2027-01-13"),
        ("Had a coffee, catch up on Monday", "2027-01-04"), ("Had lunch. Catch up on Monday", "2027-01-04"),
        ("Had a call follow up in 2 weeks", "2027-01-13"), ("Had a coffee catch up next week", "2027-01-06")
    ] {
        #expect(FollowUpParser.parse(text, today: today)?.day == day(expected), "\(text)")
    }
}

@Test func tellingWhatDidNotHappenTakesNoDateBack() {
    for text in [
        "Follow up in 2 weeks. She didn't get back to me.", "Follow up in 2 weeks. He didn’t call back on Monday.",
        "Follow up in 2 weeks. They have not got time to talk again.", "Follow up in 2 weeks. She has not called back.",
        "Follow up in 2 weeks. She did not get back in 3 days.", "Follow up in 2 weeks. He hasn't had time to check in."
    ] {
        #expect(FollowUpParser.parse(text, today: today)?.day == day("2027-01-13"), "\(text)")
    }
    for text in [
        "She didn't get back on Monday.", "She did not get back in 2 weeks", "He hasn't checked, didn't check back in 3 days",
        "Follow up in 2 weeks. No need to chase.", "Follow up in 2 weeks. Do not call back.",
        "Follow up in 2 weeks. Please don’t ping on Monday.", "Follow up in 2 weeks. I won't chase."
    ] {
        #expect(FollowUpParser.parse(text, today: today) == nil, "\(text)")
    }
}

@Test func aDayThatHasPassedLeavesAnEarlierDateStanding() {
    for text in [
        "Follow up in 2 weeks. The first follow up was on 3 March 2024.",
        "Follow up in 2 weeks. Check in 2026-12-30 went fine."
    ] {
        #expect(FollowUpParser.parse(text, today: today)?.day == day("2027-01-13"), "\(text)")
    }
    #expect(FollowUpParser.parse("Follow up on 3 March 2024", today: today) == nil)
}

@Test func aCueWithoutADateLeavesTheClosingDateStanding() {
    let text = "Great to see her again. Coffee in 2 weeks."
    let match = FollowUpParser.parse(text, today: today)
    #expect(match?.day == day("2027-01-13"))
    #expect(match.map { text[$0.range] } == "in 2 weeks")
    #expect(FollowUpParser.parse("She didn't get back to me. Lunch next week", today: today)?.day == day("2027-01-06"))
    #expect(FollowUpParser.parse("No need to call back. Coffee in 2 weeks", today: today) == nil)
}

@Test func againAfterSomethingThatHappenedIsNoPlan() {
    for text in [
        "Saw her again on Friday", "We met again on Monday.", "Met again on 3 January",
        "Ran into Jonas again on Saturday", "Had lunch again on Thursday", "She called again on Friday",
        "Was in touch again on Friday", "Good to see him again on Monday",
        "Great to see her again on Friday", "It was lovely to talk again on 4 January"
    ] {
        #expect(FollowUpParser.parse(text, today: today) == nil, "\(text)")
    }
}

@Test func againWithAPlanWordKeepsTheDate() {
    let cases = [
        ("Meet again on Monday", "2027-01-04"),
        ("We are meeting again on Friday", "2027-01-01"),
        ("Talk again on 3 February", "2027-02-03"),
        ("Will see her again on Monday", "2027-01-04"),
        ("Wants to meet again on Friday", "2027-01-01"),
        ("Agreed to speak again on Friday", "2027-01-01"),
        ("We said we would meet again on Friday", "2027-01-01"),
        ("Saw her today, call again on Friday", "2027-01-01"),
        ("We met and will talk again on Monday", "2027-01-04"),
        ("Spoke today, speaking again on Friday", "2027-01-01"),
        ("Would be good to see her again on Friday", "2027-01-01"),
        ("Good to see her and want to meet again on Friday", "2027-01-01"),
        ("Great to meet her. Speak again on Friday", "2027-01-01")
    ]
    for (text, expected) in cases {
        #expect(FollowUpParser.parse(text, today: today)?.day == day(expected), "\(text)")
    }
    #expect(FollowUpParser.parse("See her again in 2 weeks", today: today)?.day == day("2027-01-13"))
}

@Test func againWithoutAKnownWordKeepsTheDate() {
    for text in ["Lunch again on Friday", "Coffee again on Friday", "Again on Friday"] {
        #expect(FollowUpParser.parse(text, today: today)?.day == day("2027-01-01"), "\(text)")
    }
    #expect(FollowUpParser.parse("Met today. Again on Friday", today: today)?.day == day("2027-01-01"))
}

@Test func aWeekdayAfterLastOrSinceIsNoDate() {
    for text in [
        "Great to see her again last Monday", "Follow up on the deck from last Friday",
        "Follow up, nothing heard since Monday"
    ] {
        #expect(FollowUpParser.parse(text, today: today) == nil, "\(text)")
    }
    #expect(FollowUpParser.parse("Follow up next Friday, silent since Monday", today: today)?.day == day("2027-01-01"))
}

@Test func whatHasNotHappenedForSoLongIsNoPlan() {
    for text in [
        "We haven't spoken in 2 years", "Have not seen her in a year.", "Hadn’t met in 6 months",
        "She never wrote back in 3 months", "We have not talked in a couple of years!"
    ] {
        #expect(FollowUpParser.parse(text, today: today) == nil, "\(text)")
    }
    #expect(FollowUpParser.parse("We haven't spoken for years. Lunch in 2 weeks", today: today)?.day == day("2027-01-13"))
    #expect(FollowUpParser.parse("She hasn't decided, call her in 2 weeks", today: today)?.day == day("2027-01-13"))
}
