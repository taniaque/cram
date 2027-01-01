import Foundation
import Testing
@testable import AlliesCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let created = Date(timeIntervalSince1970: 1_700_000_000)

@Test func newPeopleAreNeverCountedAsUpdated() {
    let plan = ImportPlan(candidates: [ImportCandidate(name: "Mei Tanaka")], existing: [])
    let library = Library()
    let summary = library.summary(plan, decisions: [:], group: UUID(), now: now)
    #expect(summary.added == 1)
    #expect(summary.updated == 0)
    #expect(library.people.isEmpty)
}

@Test func useTheFileAndOtherChangesCountThePersonOnce() throws {
    let original = Person(
        name: "Amina Okello", role: "Director", organisation: "Baobab",
        emails: ["amina@example.com"], created: created, modified: created
    )
    let plan = ImportPlan(candidates: [
        ImportCandidate(
            name: "Amina Okello", role: "Investment director", organisation: "Baobab",
            emails: ["amina@example.com"], phones: ["+44 20 7946 0958"]
        )
    ], existing: [original])
    let library = Library(people: [original])
    let summary = library.summary(plan, decisions: [0: .merge(original.id, useFileDetails: true)], now: now)
    #expect(summary.added == 0)
    #expect(summary.updated == 1)
    #expect(library.person(original.id) == original)
    var imported = library
    _ = imported.apply(plan, decisions: [0: .merge(original.id, useFileDetails: true)], now: now)
    let saved = try #require(imported.person(original.id))
    #expect(saved.role == "Investment director")
    #expect(saved.phones == ["+44 20 7946 0958"])
}

@Test func combiningWithoutChangesCountsAsNothing() {
    let original = Person(
        name: "Amina Okello", organisation: "Baobab", emails: ["amina@example.com"],
        created: created, modified: created
    )
    let plan = ImportPlan(candidates: [
        ImportCandidate(name: "Amina Okello", organisation: "Baobab", emails: ["AMINA@example.com"])
    ], existing: [original])
    let summary = Library(people: [original]).summary(plan, decisions: [0: .merge(original.id)], now: now)
    #expect(summary.added == 0)
    #expect(summary.updated == 0)
}

@Test func theGroupOnlyChangesNewPeople() {
    let originalGroup = UUID()
    let importGroup = UUID()
    let original = Person(
        name: "Amina Okello", emails: ["amina@example.com"], phones: ["+44 20 7946 0958"],
        groupID: originalGroup, created: created, modified: created
    )
    let plan = ImportPlan(candidates: [
        ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"], phones: ["+44 20 7946 0958"]),
        ImportCandidate(name: "Mei Tanaka")
    ], existing: [original])
    var library = Library(people: [original])
    let first = library.summary(plan, decisions: [:], group: importGroup, now: now)
    #expect(first.added == 1)
    #expect(first.updated == 0)
    let second = library.summary(plan, decisions: [:], group: UUID(), now: now)
    #expect(second == first)
    _ = library.apply(plan, decisions: [:], group: importGroup, now: now)
    #expect(library.person(original.id)?.groupID == originalGroup)
    #expect(library.people.first { $0.name == "Mei Tanaka" }?.groupID == importGroup)
}
