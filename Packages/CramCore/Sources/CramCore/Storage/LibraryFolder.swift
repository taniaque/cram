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
        let metadataURL = url.appendingPathComponent("library.json")
        var unreadable: [String] = []
        var version = 1
        if files.fileExists(atPath: metadataURL.path) {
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
                let person = try decoder.decode(Person.self, from: data)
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
                let group = try decoder.decode(PersonGroup.self, from: data)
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
        try write(person, to: personURL(person.id))
    }

    public func save(_ group: PersonGroup) throws {
        try prepare()
        try write(group, to: groupURL(group.id))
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
            let version = try RecordCoding.decoder.decode(
                Metadata.self, from: Data(contentsOf: metadataURL)
            ).version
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

    private struct Metadata: Codable {
        var version: Int
    }
}

public enum LibraryError: Error, Equatable {
    case newerVersion(Int)
}
