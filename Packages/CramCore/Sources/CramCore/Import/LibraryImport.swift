import Foundation

extension Library {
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
