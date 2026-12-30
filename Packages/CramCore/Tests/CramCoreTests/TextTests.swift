import Foundation
import Testing
@testable import CramCore

private let today = CalendarDay(year: 2027, month: 1, day: 12)!
private let due = CalendarDay(year: 2027, month: 1, day: 13)!

@Test func textFoldingIgnoresCaseAccentsAndWidth() {
    #expect(Text.folded("ÉLODIE ＡＢ") == "elodie ab")
    #expect(Text.folded("مريم") == "مريم")
}

@Test func textComparisonUsesNaturalNameOrderWithDeterministicTies() {
    let names = ["person 10", "émile 3", "Person 2", "Emile 2", "émile", "Emile"]
    #expect(names.sorted { Text.compare($0, $1) == .orderedAscending } == [
        "Emile", "émile", "Emile 2", "émile 3", "Person 2", "person 10",
    ])
}

@Test func remindersUseTheSharedNameOrder() {
    let people = ["person 10", "émile 3", "Person 2", "Emile 2"].map {
        Person(name: $0, followUp: due, created: Date(timeIntervalSince1970: 1))
    }
    let reminder = ReminderPlanner.plan(
        people, today: today, currentHour: 8
    )[0]
    #expect(reminder.body == "Emile 2, émile 3, Person 2, person 10")
}

@Test func csvExportUsesTheSharedNameOrder() {
    let names = ["person 10", "émile 3", "Person 2", "Emile 2"]
    let people = names.map { Person(name: $0, created: Date(timeIntervalSince1970: 1)) }
    let rows = CSVExport.people(people, groups: []).components(separatedBy: "\r\n").dropFirst().dropLast()
    #expect(rows.map { $0.components(separatedBy: ",")[0] } == [
        "Emile 2", "émile 3", "Person 2", "person 10",
    ])
}

@Test func backupMergeUsesTheSharedNameOrder() {
    let names = ["person 10", "émile 3", "Person 2", "Emile 2"]
    let people = names.map { Person(name: $0, created: Date(timeIntervalSince1970: 1)) }
    let merged = Backup(created: Date(timeIntervalSince1970: 1), people: people, groups: [])
        .merged(withPeople: [], groups: [])
    #expect(merged.people.map(\.name) == ["Emile 2", "émile 3", "Person 2", "person 10"])
}

@Test func peopleListUsesTheSharedNameOrder() {
    let names = ["person 10", "émile 3", "Person 2", "Emile 2"]
    let people = names.map { Person(name: $0, created: Date(timeIntervalSince1970: 1)) }
    let list = PeopleList(people: people, groups: [], today: today)
    #expect(list.sections(.everyone)[0].people.map(\.name) == [
        "Emile 2", "émile 3", "Person 2", "person 10",
    ])
}
