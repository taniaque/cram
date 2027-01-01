import Foundation

/// Everything the app knows, in one file that can be restored later. Deleted records are kept.
public struct Backup: Equatable, Sendable {
    public var created: Date
    public var people: [Person]
    public var groups: [PersonGroup]

    public init(created: Date, people: [Person], groups: [PersonGroup]) {
        self.created = created
        self.people = people
        self.groups = groups
    }

    /// JSON with sorted keys, dates in ISO 8601 exact to the millisecond.
    public func data() throws -> Data {
        return try RecordCoding.compactEncoder.encode(Contents(created: created, people: people, groups: groups))
    }

    public init(data: Data) throws {
        do {
            let contents = try RecordCoding.decoder.decode(Contents.self, from: data)
            self.init(created: contents.created, people: contents.people, groups: contents.groups)
        } catch let error as BackupError {
            throw error
        } catch {
            // A file that names our format but cannot be read is cut off or changed, not another kind of file.
            let isOurs = data.range(of: Data(Contents.format.utf8)) != nil
            throw isOurs ? BackupError.damaged : BackupError.notABackup
        }
    }

    public static func fileName(for day: CalendarDay) -> String {
        "Allies backup \(day).alliesbackup"
    }

    /// For the same id the later `modified` wins; on a tie what is there now stays. A deleted
    /// record comes back when the backup has it alive, and a live record is never deleted.
    /// A person that refers to a group that is in neither place loses the reference.
    public func merged(withPeople currentPeople: [Person], groups currentGroups: [PersonGroup]) -> (people: [Person], groups: [PersonGroup]) {
        merged(withPeople: currentPeople, groups: currentGroups, now: created)
    }

    func merged(
        withPeople currentPeople: [Person], groups currentGroups: [PersonGroup], now: Date
    ) -> (people: [Person], groups: [PersonGroup]) {
        let peopleByID = Self.merging(
            people, with: currentPeople, id: \.id, modified: \.modified, deleted: \.deleted, now: now
        )
        let groupsByID = Self.merging(
            groups, with: currentGroups, id: \.id, modified: \.modified, deleted: \.deleted, now: now
        )
        let groupIDs = Set(groupsByID.filter { $0.deleted == nil }.map(\.id))
        let mergedPeople = peopleByID.map { person -> Person in
            var person = person
            if let groupID = person.groupID, !groupIDs.contains(groupID) { person.groupID = nil }
            return person
        }.sorted { Text.compare($0.name, $1.name) == .orderedAscending }
        let mergedGroups = groupsByID.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
        return (mergedPeople, mergedGroups)
    }

    private static func merging<T, ID: Hashable>(
        _ incoming: [T], with current: [T], id: KeyPath<T, ID>,
        modified: WritableKeyPath<T, Date>, deleted: KeyPath<T, Date?>, now: Date
    ) -> [T] {
        var result: [ID: T] = [:]
        for value in current { result[value[keyPath: id]] = value }
        for value in incoming {
            let key = value[keyPath: id]
            guard let existing = result[key] else {
                result[key] = value
                continue
            }
            switch (existing[keyPath: deleted], value[keyPath: deleted]) {
            case (nil, nil):
                if value[keyPath: modified] > existing[keyPath: modified] { result[key] = value }
            case (.some, nil):
                var restored = value
                restored[keyPath: modified] = now
                result[key] = restored
            case (_, .some):
                break
            }
        }
        return Array(result.values)
    }

    /// The backup format this Allies writes. An older backup still restores; a newer one is refused.
    private static let formatVersion = 5

    private struct Contents: Codable {
        static let format = "allies-backup"
        var format = Self.format
        var version = Backup.formatVersion
        var created: Date
        var people: [Person]
        var groups: [PersonGroup]

        init(created: Date, people: [Person], groups: [PersonGroup]) {
            self.created = created
            self.people = people
            self.groups = groups
        }

        /// The version comes before the records, which a newer Allies may write in another way.
        /// Version 1 still opens; a newer one is refused.
        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            guard (try? container.decode(String.self, forKey: .format)) == Self.format else { throw BackupError.notABackup }
            let version = try container.decode(Int.self, forKey: .version)
            guard version <= Backup.formatVersion else { throw BackupError.newerVersion(version) }
            self.version = version
            created = try container.decode(Date.self, forKey: .created)
            people = try container.decode([Person].self, forKey: .people)
            groups = try container.decode([PersonGroup].self, forKey: .groups)
        }
    }
}

public enum BackupError: LocalizedError, Equatable, Sendable {
    case notABackup, newerVersion(Int), damaged

    public var errorDescription: String? {
        switch self {
        case .notABackup: "This file is not an Allies backup."
        case .newerVersion: "This backup comes from a newer version of Allies. Update Allies, then try again."
        case .damaged: "This backup is damaged and could not be read."
        }
    }
}
