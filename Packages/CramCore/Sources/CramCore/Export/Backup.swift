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
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var box = encoder.singleValueContainer()
            try box.encode(Backup.iso8601.string(from: date))
        }
        return try encoder.encode(Contents(format: "cram-backup", version: 1, created: created, people: people, groups: groups))
    }

    public init(data: Data) throws {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let format = object["format"] as? String, format == "cram-backup"
        else { throw BackupError.notABackup }
        guard let version = object["version"] as? Int else { throw BackupError.damaged }
        guard version <= 1 else { throw BackupError.newerVersion(version) }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let box = try decoder.singleValueContainer()
            let text = try box.decode(String.self)
            guard let date = Backup.parseISO8601(text) else {
                throw DecodingError.dataCorruptedError(in: box, debugDescription: "Not an ISO 8601 date: \(text)")
            }
            return date
        }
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
        var peopleByID: [Person.ID: Person] = [:]
        for person in currentPeople { peopleByID[person.id] = person }
        for person in people {
            if let existing = peopleByID[person.id] {
                if person.modified > existing.modified { peopleByID[person.id] = person }
            } else {
                peopleByID[person.id] = person
            }
        }
        var groupsByID: [PersonGroup.ID: PersonGroup] = [:]
        for group in currentGroups { groupsByID[group.id] = group }
        for group in groups {
            if let existing = groupsByID[group.id] {
                if group.modified > existing.modified { groupsByID[group.id] = group }
            } else {
                groupsByID[group.id] = group
            }
        }
        let groupIDs = Set(groupsByID.values.filter { $0.deleted == nil }.map(\.id))
        let mergedPeople = peopleByID.values.map { person -> Person in
            var person = person
            if let groupID = person.groupID, !groupIDs.contains(groupID) { person.groupID = nil }
            return person
        }.sorted { Backup.nameFirst($0.name, $1.name) }
        let mergedGroups = groupsByID.values.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
        return (mergedPeople, mergedGroups)
    }

    private struct Contents: Codable {
        var format: String
        var version: Int
        var created: Date
        var people: [Person]
        var groups: [PersonGroup]
    }

    private static var iso8601: ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }

    private static func parseISO8601(_ text: String) -> Date? {
        if let date = iso8601.date(from: text) { return date }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }

    private static func nameFirst(_ a: String, _ b: String) -> Bool {
        let foldedA = a.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let foldedB = b.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return foldedA != foldedB ? foldedA < foldedB : a < b
    }
}

public enum BackupError: Error, Equatable {
    case notABackup, newerVersion(Int), damaged
}
