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

    /// Readable JSON with sorted keys, dates in ISO 8601 exact to the millisecond.
    public func data() throws -> Data {
        return try RecordCoding.encoder.encode(Contents(format: "cram-backup", version: Self.formatVersion, created: created, people: people, groups: groups))
    }

    public init(data: Data) throws {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let format = object["format"] as? String, format == "cram-backup"
        else { throw BackupError.notABackup }
        guard let version = object["version"] as? Int else { throw BackupError.damaged }
        guard version <= Self.formatVersion else { throw BackupError.newerVersion(version) }
        let decoder = RecordCoding.decoder
        do {
            let contents = try decoder.decode(Contents.self, from: data)
            self.init(created: contents.created, people: contents.people, groups: contents.groups)
        } catch {
            throw BackupError.damaged
        }
    }

    public static func fileName(for day: CalendarDay) -> String {
        "Cram backup \(day).crambackup"
    }

    /// For the same id the later `modified` wins; on a tie what is there now stays.
    /// A person that refers to a group that is in neither place loses the reference.
    public func merged(withPeople currentPeople: [Person], groups currentGroups: [PersonGroup]) -> (people: [Person], groups: [PersonGroup]) {
        let peopleByID = Self.merging(people, with: currentPeople, id: \.id, modified: \.modified)
        let groupsByID = Self.merging(groups, with: currentGroups, id: \.id, modified: \.modified)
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
        _ incoming: [T], with current: [T], id: KeyPath<T, ID>, modified: KeyPath<T, Date>
    ) -> [T] {
        var result: [ID: T] = [:]
        for value in current { result[value[keyPath: id]] = value }
        for value in incoming {
            let key = value[keyPath: id]
            if let existing = result[key] {
                if value[keyPath: modified] > existing[keyPath: modified] { result[key] = value }
            } else {
                result[key] = value
            }
        }
        return Array(result.values)
    }

    /// The backup format this Cram writes. An older backup still restores; a newer one is refused.
    private static let formatVersion = 2

    private struct Contents: Codable {
        var format: String
        var version: Int
        var created: Date
        var people: [Person]
        var groups: [PersonGroup]
    }
}

enum BackupError: Error, Equatable {
    case notABackup, newerVersion(Int), damaged
}
