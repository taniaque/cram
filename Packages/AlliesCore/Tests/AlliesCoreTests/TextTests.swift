import Foundation
import Testing
@testable import AlliesCore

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
    let backup = Backup(created: Date(timeIntervalSince1970: 1), people: people, groups: [])
    let merged = backup.merged(withPeople: [], groups: [], now: backup.created)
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

/// The quick ways must give what the full ones give, on Linux and on a Mac.
@Test func theQuickOrderIsTheFullOrder() {
    var random = SeededNumbers(seed: 7)
    let letters = "aAbBzZ eEéÉßøØ-'’.2 10ł".map(String.init) + ["e\u{301}", "🙂", "م"]
    let words = (0..<700).map { _ in
        (0..<Int.random(in: 0...5, using: &random)).map { _ in letters.randomElement(using: &random)! }.joined()
    }
    var quick = 0
    for left in words {
        for right in words.prefix(300) {
            guard let answer = Text.quickly(left, right) else { continue }
            quick += 1
            if answer != Text.slowly(left, right) {
                Issue.record("\(left.debugDescription) and \(right.debugDescription)")
                return
            }
        }
    }
    #expect(quick > 20_000)
}

@Test func plainLettersFoldAsTheyDoInFull() {
    let plain = String(decoding: (0x20..<0x7F).map { UInt8($0) }, as: UTF8.self)
    #expect(Text.folded(plain) == plain.folding(
        options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en")
    ).lowercased())
}

private struct SeededNumbers: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state ^ (state >> 31)
    }
}
