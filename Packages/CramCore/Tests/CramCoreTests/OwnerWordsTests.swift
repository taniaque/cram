import Foundation
import Testing
@testable import CramCore

// Wednesday 30 December 2026, a fixed "today" for every sentence.
private let today = CalendarDay(year: 2026, month: 12, day: 30)!

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

@Test func busySentencesSetTheFollowUpDayTheOwnerExpects() {
    let cases: [(String, String?)] = [
        // Days.
        ("follow up tomorrow", "2026-12-31"),
        ("Follow up in 2 days", "2027-01-01"),
        ("remind me in 3 days", "2027-01-02"),
        ("ping in ten days", "2027-01-09"),
        ("call back in 12 days", "2027-01-11"),
        ("in 30 days", "2027-01-29"),
        // Weeks.
        ("check in in a week", "2027-01-06"),
        ("ping in 2 weeks", "2027-01-13"),
        ("follow up in three weeks", "2027-01-20"),
        ("in 12 weeks", "2027-03-24"),
        ("next week", "2027-01-06"),
        ("get back to her in 52 weeks", "2027-12-29"),
        // Months.
        ("in a month", "2027-01-30"),
        ("follow up in 2 months", "2027-02-28"),
        ("remind me in three months", "2027-03-30"),
        ("in 6 months", "2027-06-30"),
        ("next month", "2027-01-30"),
        // Years.
        ("in a year", "2027-12-30"),
        ("talk again in two years", "2028-12-30"),
        ("next year", "2027-12-30"),
        // Weekdays.
        ("follow up on Monday", "2027-01-04"),
        ("remind me on Tuesday", "2027-01-05"),
        ("check in on Wednesday", "2027-01-06"),
        ("ping this Thursday", "2026-12-31"),
        ("follow up on Friday", "2027-01-01"),
        ("remind me on Saturday", "2027-01-02"),
        ("check back on Sunday", "2027-01-03"),
        // Dates in words, including the end of a month and of a year, and a leap day.
        ("remind me on 14 March", "2027-03-14"),
        ("follow up on March 14", "2027-03-14"),
        ("ping on 14th of March", "2027-03-14"),
        ("remind me on 1 January", "2027-01-01"),
        ("follow up on 31 January", "2027-01-31"),
        ("ping on January 31, 2027", "2027-01-31"),
        ("remind me on 31 December", "2026-12-31"),
        ("follow up on 31 December 2027", "2027-12-31"),
        ("check back on 29 February", "2028-02-29"),
        ("remind me on 29 February 2028", "2028-02-29"),
        ("follow up on 28 February", "2027-02-28"),
        ("ping on 30 April", "2027-04-30"),
        ("remind me on 31 April", nil),
        // Dates in figures.
        ("follow up on 2027-01-14", "2027-01-14"),
        ("remind me 2027-03-01", "2027-03-01"),
        ("ping on 2026-12-31", "2026-12-31"),
        ("remind me on 2026-12-30", nil),
        ("follow up on 2020-05-05", nil),
        // Capitals.
        ("FOLLOW UP TOMORROW", "2026-12-31"),
        ("Remind me IN 2 WEEKS", "2027-01-13"),
        ("remind me ON SUNDAY", "2027-01-03"),
        ("TOMORROW", "2026-12-31"),
        ("PING NEXT MONTH", "2027-01-30"),
        // Missing spaces.
        ("followup in 2 weeks", "2027-01-13"),
        ("follow-up tomorrow", "2026-12-31"),
        ("ping  in   2   weeks", "2027-01-13"),
        ("remind me\tin 3 days", "2027-01-02"),
        ("checkin tomorrow", "2026-12-31"),
        // Sentences as a busy person would type them.
        ("Coffee with Amina, follow up in 2 weeks", "2027-01-13"),
        ("Send the contract. Remind me in 3 days", "2027-01-02"),
        ("Lunch on Thursday, ping next week", "2027-01-06"),
        ("Dinner on 2 March. Follow up next month", "2027-01-30"),
        ("Remind me: next meeting on 14 March", "2027-03-14"),
        ("Met at the conference, catch up in 2 weeks", "2027-01-13"),
        ("Speak again on 5 June", "2027-06-05"),
        // These must not set a date.
        ("met in 2019", nil),
        ("20 people came to the talk", nil),
        ("she has 2 kids", nil),
        ("the 3 month pilot went well", nil),
        ("call was 2 weeks ago", nil),
        ("He was born on 3 May 1990", nil),
        ("just a note", nil),
        ("See you at 7pm", nil),
    ]
    for (text, expected) in cases {
        let match = FollowUpParser.parse(text, today: today)
        if let expected {
            #expect(match?.day == day(expected), "\"\(text)\"")
        } else {
            #expect(match == nil, "\"\(text)\"")
        }
    }
}

@Test func contactTypeIsWhatTheOwnerWouldSay() {
    let cases: [(String, InteractionKind)] = [
        // Calls.
        ("Called Amina about the board seat", .call),
        ("Quick phone call with Jonas", .call),
        ("Video call at 3pm", .call),
        ("He rang twice, no answer", .call),
        ("Zoom interview with the team", .call),
        ("Spoke to her assistant", .call),
        ("Phoned the office", .call),
        ("A call about the invoice", .call),
        // Meals.
        ("Lunch at Nobu with Mei", .meal),
        ("Coffee with Jonas", .meal),
        ("Drinks on Friday", .meal),
        ("Breakfast at the hotel", .meal),
        ("Dinner in May", .meal),
        ("Beer with the team", .meal),
        ("Brunch on Sunday", .meal),
        ("Tea and cake at hers", .meal),
        ("Had a drink", .meal),
        // Emails.
        ("Emailed the contract", .email),
        ("Wrote to him about the deck", .email),
        ("Mail her the figures", .email),
        ("Sent an e-mail", .email),
        ("Mailed the cheque", .email),
        ("Email back and forth all week", .email),
        // Meetings.
        ("Met at the conference", .meeting),
        ("Workshop in Berlin", .meeting),
        ("Walk in the park", .meeting),
        ("Met up with Mei", .meeting),
        ("Visited the new office", .meeting),
        ("A meeting about hiring", .meeting),
        ("We met over the summer", .meeting),
        // Unclear ones stay a note.
        ("Discussed the roadmap", .note),
        ("He mentioned his daughter", .note),
        ("Sent the deck", .note),
        ("A quick hello", .note),
        ("Caught up over the holidays", .note),
        ("Talked about the weather", .note),
        ("Offsite with the team", .note),
        ("", .note),
        ("🎉🎉", .note),
        ("مرحبا بالعالم", .note),
        ("🍜 with Fatima", .note),
        ("recall", .note),
        // The earliest word decides.
        ("Call, then lunch", .call),
        ("Lunch, then called", .meal),
        ("Met for coffee, then emailed", .meeting),
        ("Email about the dinner plans", .email),
        ("Dinner and a call", .meal),
        ("Workshop, then a quick call", .meeting),
        // Follow-up wording does not set the type.
        ("Called. Remind me tomorrow", .call),
        ("Lunch. Follow up in 2 weeks", .meal),
        ("Sent notes. Ping in 3 days", .note),
        ("Met. Check back next month", .meeting),
    ]
    for (text, expected) in cases {
        #expect(KindDetector.detect(text) == expected, "\"\(text)\"")
    }
}
