import Foundation
import Testing
@testable import AlliesCore

private let today = CalendarDay("2027-01-10")!
private let created = Date(timeIntervalSince1970: 0)

@Test func historyHeadingsAppearOnlyBeforeEarlierYears() {
    let current = entry("2027-01-09", "Lunch")
    let earlier = entry("2026-12-20", "Call")
    let oldest = entry("2025-05-01", "Email")
    let sections = HistoryGrouping.sections([current, earlier, oldest], today: today)
    #expect(sections.map(\.year) == [nil, 2026, 2025])
    #expect(sections.map(\.entries) == [[current], [earlier], [oldest]])
}

@Test func historyKeepsEntriesInTheirOriginalOrderWithinEachYear() {
    let first = entry("2027-01-09", "First")
    let second = entry("2027-01-08", "Second")
    let third = entry("2027-01-07", "Third")
    let sections = HistoryGrouping.sections([first, second, third], today: today)
    #expect(sections.count == 1)
    #expect(sections.first?.year == nil)
    #expect(sections.first?.entries == [first, second, third])
}

@Test func historyWithOnlyCurrentYearHasNoHeading() {
    let only = entry("2027-01-10", "Today")
    #expect(HistoryGrouping.sections([only], today: today).map(\.year) == [nil])
}

@Test func emptyHistoryHasNoSections() {
    #expect(HistoryGrouping.sections([], today: today).isEmpty)
}

@Test func savingAnEntryOnADifferentDayMovesItIntoDateOrder() {
    var person = Person(name: "Mina", history: [
        entry("2027-01-09", "Lunch"), entry("2026-12-20", "Call"), entry("2025-05-01", "Email")
    ])
    var lunch = person.history[1]
    lunch.day = CalendarDay("2026-06-02")!
    person.record(lunch)
    #expect(person.history.map(\.text) == ["Lunch", "Call", "Email"])
    let sections = HistoryGrouping.sections(person.history, today: today)
    #expect(sections.map(\.year) == [nil, 2026, 2025])
    #expect(sections.flatMap(\.entries).map(\.text) == ["Lunch", "Call", "Email"])
}

private func entry(_ day: String, _ text: String) -> Interaction {
    Interaction(day: CalendarDay(day)!, text: text, kind: .note, created: created)
}
