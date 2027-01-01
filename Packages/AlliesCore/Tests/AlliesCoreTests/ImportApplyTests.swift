import Foundation
import Testing
@testable import AlliesCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let created = Date(timeIntervalSince1970: 1_700_000_000)

private func candidate(_ name: String, emails: [String] = [], phones: [String] = []) -> ImportCandidate {
    ImportCandidate(name: name, emails: emails, phones: phones)
}

@Test func newPeopleJoinTheGroupAndAreCounted() {
    let groupID = UUID()
    let plan = ImportPlan(candidates: [candidate("Amina Okello"), candidate("Jonas Lindqvist")], existing: [])
    var library = Library()
    let imported = library.apply(plan, decisions: [:], group: groupID, now: now)
    #expect(imported == 2)
    #expect(library.people.map(\.name).sorted() == ["Amina Okello", "Jonas Lindqvist"])
    #expect(library.people.allSatisfy { $0.groupID == groupID })
    // The whole import is one change, so one undo takes it back.
    #expect(library.takeChanges().people.count == 2)
}

@Test func newPeopleJoinNoGroupWhenNoneIsChosen() {
    let plan = ImportPlan(candidates: [candidate("Mei Tanaka")], existing: [])
    var library = Library()
    let imported = library.apply(plan, decisions: [:], group: nil, now: now)
    #expect(imported == 1)
    #expect(library.people.first?.groupID == nil)
}

@Test func peopleAlreadyThereKeepTheirGroupAndAreNotCounted() {
    let groupID = UUID()
    let original = Person(
        id: UUID(), name: "Amina Okello", emails: ["amina@example.com"],
        groupID: groupID, created: created, modified: created
    )
    // Amina matches by email and brings a new phone; Mei is new.
    let plan = ImportPlan(
        candidates: [
            candidate("Amina Okello", emails: ["amina@example.com"], phones: ["+44 20 7946 0958"]),
            candidate("Mei Tanaka"),
        ],
        existing: [original]
    )
    let importGroupID = UUID()
    var library = Library(people: [original])
    let imported = library.apply(plan, decisions: [:], group: importGroupID, now: now)
    #expect(imported == 1)
    #expect(library.person(original.id)?.phones == ["+44 20 7946 0958"])
    #expect(library.person(original.id)?.groupID == groupID)
    #expect(library.people.first { $0.name == "Mei Tanaka" }?.groupID == importGroupID)
    #expect(library.takeChanges().people.count == 2)
}

@Test func aCandidateWithNothingNewAddsNothing() {
    let original = Person(
        id: UUID(), name: "Amina Okello", emails: ["amina@example.com"], created: created, modified: created
    )
    let plan = ImportPlan(candidates: [candidate("Amina Okello", emails: ["amina@example.com"])], existing: [original])
    var library = Library(people: [original])
    let imported = library.apply(plan, decisions: [:], group: UUID(), now: now)
    #expect(imported == 0)
    #expect(library.person(original.id) == original)
    #expect(library.takeChanges().isEmpty)
}

@Test func aSkippedCandidateIsNotAdded() {
    let plan = ImportPlan(candidates: [candidate("Jonas Lindqvist")], existing: [])
    var library = Library()
    let imported = library.apply(plan, decisions: [0: .skip], group: UUID(), now: now)
    #expect(imported == 0)
    #expect(library.people.isEmpty)
    #expect(library.takeChanges().isEmpty)
}
