import Foundation

/// The number of people an import would add or really change.
public struct ImportSummary: Equatable, Sendable {
    public let added: Int
    public let updated: Int
}

extension Library {
    /// What an import would add and change, without touching the library.
    public func summary(
        _ plan: ImportPlan, decisions: [Int: ImportPlan.Decision],
        group: PersonGroup.ID? = nil, now: Date
    ) -> ImportSummary {
        let before = people
        let beforeByID = Dictionary(before.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let beforeIDs = Set(beforeByID.keys)
        var imported = self
        _ = imported.apply(plan, decisions: decisions, group: group, now: now)
        return ImportSummary(
            added: imported.people.filter { !beforeIDs.contains($0.id) }.count,
            updated: imported.people.filter { person in
                guard let original = beforeByID[person.id] else { return false }
                return original != person
            }.count
        )
    }

    /// Applies an import as one change, so one undo takes it back. New people join `group`;
    /// people already in the library keep theirs. Returns how many people are new.
    public mutating func apply(
        _ plan: ImportPlan, decisions: [Int: ImportPlan.Decision],
        group: PersonGroup.ID? = nil, now: Date
    ) -> Int {
        let existing = people
        let existingIDs = Set(existing.map(\.id))
        var imported = 0
        for var person in plan.apply(decisions, existing: existing, now: now)
        where self.person(person.id) != person {
            if !existingIDs.contains(person.id) {
                person.groupID = group
                imported += 1
            }
            put(person, now: now)
        }
        return imported
    }
}
