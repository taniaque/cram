import Foundation

extension Library {
    /// Restores a backup using the records' own dates. A deleted record that returns is stamped
    /// with `now`, so the restore is newer than the deletion on another device.
    public mutating func restore(_ backup: Backup) {
        restore(backup, now: backup.created)
    }

    public mutating func restore(_ backup: Backup, now: Date) {
        let merged = backup.merged(withPeople: allPeople, groups: allGroups, now: now)
        let people = Dictionary(uniqueKeysWithValues: allPeople.map { ($0.id, $0) })
        let groups = Dictionary(uniqueKeysWithValues: allGroups.map { ($0.id, $0) })
        for group in merged.groups where groups[group.id] != group {
            putRestored(group)
        }
        for person in merged.people where people[person.id] != person {
            putRestored(person)
        }
    }
}
