import Foundation

extension Library {
    /// Restores a backup. Records the library does not have, or has in an older version, are
    /// put with their own modified date, so a restore does not look like a new edit.
    public mutating func restore(_ backup: Backup) {
        let merged = backup.merged(withPeople: allPeople, groups: allGroups)
        let people = Dictionary(uniqueKeysWithValues: allPeople.map { ($0.id, $0) })
        let groups = Dictionary(uniqueKeysWithValues: allGroups.map { ($0.id, $0) })
        for person in merged.people where people[person.id] != person {
            put(person, now: person.modified)
        }
        for group in merged.groups where groups[group.id] != group {
            put(group, now: group.modified)
        }
    }
}
