import Foundation

public struct LibraryFolder: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func load() throws -> LoadResult {
        let files = FileManager.default
        if !files.fileExists(atPath: url.path) {
            try files.createDirectory(at: url, withIntermediateDirectories: true)
        }

        let metadataURL = url.appendingPathComponent("library.json")
        var unreadable: [String] = []
        var version = 1
        if files.fileExists(atPath: metadataURL.path) {
            if let data = try? Data(contentsOf: metadataURL) {
                do {
                    version = try JSONDecoder().decode(Metadata.self, from: data).version
                } catch {
                    unreadable.append(metadataURL.lastPathComponent)
                    try? quarantine(metadataURL)
                }
            } else {
                unreadable.append(metadataURL.lastPathComponent)
            }
            if version > 1 { throw LibraryError.newerVersion(version) }
        } else {
            try write(Metadata(version: 1), to: metadataURL)
        }

        try makeDirectory("People")
        try makeDirectory("Groups")
        var people: [UUID: Person] = [:]
        var groups: [UUID: PersonGroup] = [:]

        for name in try contents(of: "People").sorted() {
            guard isRecord(name) else { continue }
            let file = url.appendingPathComponent("People").appendingPathComponent(name)
            let data: Data
            do {
                data = try Data(contentsOf: file)
            } catch {
                unreadable.append(name)
                continue
            }
            do {
                let person = try JSONDecoder().decode(PersonRecord.self, from: data).person()
                people[person.id] = person
            } catch {
                unreadable.append(name)
                try? quarantine(file)
            }
        }

        for name in try contents(of: "Groups").sorted() {
            guard isRecord(name) else { continue }
            let file = url.appendingPathComponent("Groups").appendingPathComponent(name)
            let data: Data
            do {
                data = try Data(contentsOf: file)
            } catch {
                unreadable.append(name)
                continue
            }
            do {
                let group = try JSONDecoder().decode(GroupRecord.self, from: data).group()
                groups[group.id] = group
            } catch {
                unreadable.append(name)
                try? quarantine(file)
            }
        }

        return LoadResult(
            people: people.keys.sorted().compactMap { people[$0] },
            groups: groups.keys.sorted().compactMap { groups[$0] },
            unreadable: unreadable
        )
    }

    public func save(_ person: Person) throws {
        try prepare()
        try write(PersonRecord(person, dates: dateFormatter()), to: personURL(person.id))
    }

    public func save(_ group: PersonGroup) throws {
        try prepare()
        try write(GroupRecord(group, dates: dateFormatter()), to: groupURL(group.id))
    }

    public struct LoadResult: Sendable {
        public var people: [Person]
        public var groups: [PersonGroup]
        public var unreadable: [String]
    }

    private func prepare() throws {
        let files = FileManager.default
        try files.createDirectory(at: url, withIntermediateDirectories: true)
        let metadataURL = url.appendingPathComponent("library.json")
        if files.fileExists(atPath: metadataURL.path) {
            let version = try JSONDecoder().decode(Metadata.self, from: Data(contentsOf: metadataURL)).version
            guard version <= 1 else { throw LibraryError.newerVersion(version) }
        } else {
            try write(Metadata(version: 1), to: metadataURL)
        }
        try makeDirectory("People")
        try makeDirectory("Groups")
    }

    private func makeDirectory(_ name: String) throws {
        try FileManager.default.createDirectory(
            at: url.appendingPathComponent(name), withIntermediateDirectories: true
        )
    }

    private func contents(of directory: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.appendingPathComponent(directory).path)
    }

    private func personURL(_ id: UUID) -> URL {
        url.appendingPathComponent("People").appendingPathComponent("\(id.uuidString).json")
    }

    private func groupURL(_ id: UUID) -> URL {
        url.appendingPathComponent("Groups").appendingPathComponent("\(id.uuidString).json")
    }

    private func isRecord(_ name: String) -> Bool {
        !name.hasPrefix(".") && name.hasSuffix(".json")
    }

    private func dateFormatter() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }

    private func write<T: Encodable>(_ value: T, to file: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(value)
        try data.write(to: file, options: .atomic)
    }

    private func quarantine(_ file: URL) throws {
        let files = FileManager.default
        let folder = url.appendingPathComponent("Unreadable")
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let original = file.lastPathComponent
        let ext = file.pathExtension
        let stem = file.deletingPathExtension().lastPathComponent
        var candidate = folder.appendingPathComponent(original)
        var number = 1
        while files.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(stem)-\(number).\(ext)")
            number += 1
        }
        try files.moveItem(at: file, to: candidate)
    }

    private struct Metadata: Codable {
        var version: Int
    }

    private struct PersonRecord: Codable {
        var id: UUID
        var name: String
        var role: String
        var organisation: String
        var emails: [String]
        var phones: [String]
        var linkedIn: String
        var groupID: UUID?
        var tags: [String]
        var followUp: String?
        var caresAbout: String
        var promised: String
        var history: [InteractionRecord]
        var created: String
        var modified: String
        var deleted: String?

        init(_ person: Person, dates: ISO8601DateFormatter) {
            id = person.id
            name = person.name
            role = person.role
            organisation = person.organisation
            emails = person.emails
            phones = person.phones
            linkedIn = person.linkedIn
            groupID = person.groupID
            tags = person.tags
            followUp = person.followUp?.description
            caresAbout = person.caresAbout
            promised = person.promised
            history = person.history.map { InteractionRecord($0, dates: dates) }
            created = dates.string(from: person.created)
            modified = dates.string(from: person.modified)
            deleted = person.deleted.map(dates.string(from:))
        }

        func person() throws -> Person {
            Person(
                id: id, name: name, role: role, organisation: organisation,
                emails: emails, phones: phones, linkedIn: linkedIn,
                groupID: groupID, tags: tags, followUp: try followUp.map(parseDay),
                caresAbout: caresAbout, promised: promised,
                history: try history.map { try $0.interaction() },
                created: try RecordDate.parse(created),
                modified: try RecordDate.parse(modified),
                deleted: try deleted.map(RecordDate.parse)
            )
        }

        private func parseDay(_ text: String) throws -> CalendarDay {
            guard let day = CalendarDay(text) else {
                throw DecodingError.dataCorrupted(.init(
                    codingPath: [], debugDescription: "Not a date: \(text)"
                ))
            }
            return day
        }
    }

    private struct InteractionRecord: Codable {
        var id: UUID
        var day: String
        var text: String
        var kind: InteractionKind
        var kindIsChosen: Bool
        var created: String

        init(_ interaction: Interaction, dates: ISO8601DateFormatter) {
            id = interaction.id
            day = interaction.day.description
            text = interaction.text
            kind = interaction.kind
            kindIsChosen = interaction.kindIsChosen
            created = dates.string(from: interaction.created)
        }

        func interaction() throws -> Interaction {
            guard let day = CalendarDay(day) else {
                throw DecodingError.dataCorrupted(.init(
                    codingPath: [], debugDescription: "Not a date: \(day)"
                ))
            }
            return Interaction(
                id: id, day: day, text: text, kind: kind,
                kindIsChosen: kindIsChosen, created: try RecordDate.parse(created)
            )
        }
    }

    private struct GroupRecord: Codable {
        var id: UUID
        var name: String
        var colour: GroupColour
        var order: Int
        var modified: String
        var deleted: String?

        init(_ group: PersonGroup, dates: ISO8601DateFormatter) {
            id = group.id
            name = group.name
            colour = group.colour
            order = group.order
            modified = dates.string(from: group.modified)
            deleted = group.deleted.map(dates.string(from:))
        }

        func group() throws -> PersonGroup {
            return PersonGroup(
                id: id, name: name, colour: colour, order: order,
                modified: try RecordDate.parse(modified),
                deleted: try deleted.map(RecordDate.parse)
            )
        }
    }
}

public enum LibraryError: Error, Equatable {
    case newerVersion(Int)
}

// Parsing the writer's fixed UTC millisecond format directly keeps large loads fast.
private enum RecordDate {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    static func parse(_ text: String) throws -> Date {
        let bytes = Array(text.utf8)
        guard bytes.count == 24, bytes[23] == 90,
              bytes[4] == 45, bytes[7] == 45, bytes[13] == 58, bytes[16] == 58, bytes[19] == 46
        else { throw invalid(text) }

        func number(_ range: Range<Int>) -> Int? {
            var value = 0
            for index in range {
                let byte = bytes[index]
                guard (48...57).contains(byte) else { return nil }
                value = value * 10 + Int(byte - 48)
            }
            return value
        }
        guard let year = number(0..<4), let month = number(5..<7), let day = number(8..<10),
              let hour = number(11..<13), let minute = number(14..<16), let second = number(17..<19),
              let milliseconds = number(20..<23)
        else { throw invalid(text) }

        let components = DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute, second: second
        )
        guard let date = calendar.date(from: components) else { throw invalid(text) }
        let parsed = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: date
        )
        guard parsed.year == year, parsed.month == month, parsed.day == day,
              parsed.hour == hour, parsed.minute == minute, parsed.second == second
        else { throw invalid(text) }
        return Date(timeIntervalSince1970: date.timeIntervalSince1970 + Double(milliseconds) / 1_000)
    }

    private static func invalid(_ text: String) -> DecodingError {
        return .dataCorrupted(.init(codingPath: [], debugDescription: "Not a date: \(text)"))
    }
}
