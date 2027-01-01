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

        let decoder = RecordCoding.decoder
        var unreadable: [String] = []
        if files.fileExists(atPath: metadataURL.path) {
            var version: Int?
            if let data = try? Data(contentsOf: metadataURL) {
                do {
                    version = try decoder.decode(Metadata.self, from: data).version
                } catch {
                    unreadable.append(metadataURL.lastPathComponent)
                    try? quarantine(metadataURL)
                }
            } else {
                unreadable.append(metadataURL.lastPathComponent)
            }
            if let version {
                if version > Self.formatVersion { throw LibraryError.newerVersion(version) }
                // A library written by an older Allies opens as it is and is stamped with the
                // current version once it is open.
                if version < Self.formatVersion {
                    try write(Metadata(version: Self.formatVersion), to: metadataURL)
                }
            }
        } else {
            try write(Metadata(version: Self.formatVersion), to: metadataURL)
        }

        try makeRecordFolders()
        let people = try readRecords("People", id: \Person.id, decoder: decoder, unreadable: &unreadable)
        let groups = try readRecords("Groups", id: \PersonGroup.id, decoder: decoder, unreadable: &unreadable)
        return LoadResult(
            people: people.keys.sorted().compactMap { people[$0] },
            groups: groups.keys.sorted().compactMap { groups[$0] },
            unreadable: unreadable
        )
    }

    public func save(_ person: Person) throws {
        try prepare()
        try write(person, to: personURL(person.id))
    }

    public func save(_ group: PersonGroup) throws {
        try prepare()
        try write(group, to: groupURL(group.id))
    }

    /// One batch shares the folder preparation and the metadata read; every record is still written atomically.
    public func save(_ changes: Library.Changes) throws {
        try prepare()
        for person in changes.people { try write(person, to: personURL(person.id)) }
        for group in changes.groups { try write(group, to: groupURL(group.id)) }
    }

    public struct LoadResult: Sendable {
        public var people: [Person]
        public var groups: [PersonGroup]
        public var unreadable: [String]
    }

    private func prepare() throws {
        let files = FileManager.default
        try files.createDirectory(at: url, withIntermediateDirectories: true)
        if files.fileExists(atPath: metadataURL.path) {
            let version = try RecordCoding.decoder.decode(
                Metadata.self, from: Data(contentsOf: metadataURL)
            ).version
            guard version <= Self.formatVersion else { throw LibraryError.newerVersion(version) }
            if version < Self.formatVersion { try write(Metadata(version: Self.formatVersion), to: metadataURL) }
        } else {
            try write(Metadata(version: Self.formatVersion), to: metadataURL)
        }
        try makeRecordFolders()
    }

    private var metadataURL: URL { url.appendingPathComponent("library.json") }

    private func makeRecordFolders() throws {
        try makeDirectory("People")
        try makeDirectory("Groups")
    }

    /// The readable records in one folder, by id. A file that cannot be read is listed and left
    /// in place; a file that cannot be decoded is listed and kept aside in Unreadable.
    private func readRecords<T: Decodable>(
        _ directory: String, id: KeyPath<T, UUID>, decoder: JSONDecoder, unreadable: inout [String]
    ) throws -> [UUID: T] {
        var records: [UUID: T] = [:]
        for name in try contents(of: directory).sorted() {
            guard isRecord(name) else { continue }
            let file = url.appendingPathComponent(directory).appendingPathComponent(name)
            let data: Data
            do {
                data = try Data(contentsOf: file)
            } catch {
                unreadable.append(name)
                continue
            }
            do {
                let record = try decoder.decode(T.self, from: data)
                records[record[keyPath: id]] = record
            } catch {
                unreadable.append(name)
                try? quarantine(file)
            }
        }
        return records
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

    private func write<T: Encodable>(_ value: T, to file: URL) throws {
        let data = try RecordCoding.encoder.encode(value)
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

    /// The stored format this Allies writes. An older library opens and is raised to it; a newer
    /// one is refused.
    private static let formatVersion = 5

    private struct Metadata: Codable {
        var version: Int
    }
}

enum LibraryError: LocalizedError, Equatable {
    case newerVersion(Int)

    var errorDescription: String? {
        "This library comes from a newer version of Allies. Update Allies, then try again."
    }
}
