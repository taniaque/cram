#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif
import Foundation
import Testing
@testable import AlliesCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private func temporaryFolder() -> LibraryFolder {
    LibraryFolder(url: FileManager.default.temporaryDirectory.appendingPathComponent("AlliesTests-\(UUID())"))
}

private func remove(_ folder: LibraryFolder) {
    try? FileManager.default.removeItem(at: folder.url)
}

extension LibraryFolder {
    func save(_ person: Person) throws {
        try save(Library.Changes(people: [person], groups: []))
    }

    func save(_ group: PersonGroup) throws {
        try save(Library.Changes(people: [], groups: [group]))
    }
}

@Test func missingFolderIsCreatedWithTheCurrentVersion() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    #expect(!FileManager.default.fileExists(atPath: folder.url.path))
    let result = try folder.load()
    #expect(result.people.isEmpty)
    #expect(result.groups.isEmpty)
    #expect(result.unreadable.isEmpty)
    #expect(FileManager.default.fileExists(atPath: folder.url.path))
    let data = try Data(contentsOf: folder.url.appendingPathComponent("library.json"))
    let metadata = try JSONSerialization.jsonObject(with: data) as? [String: Int]
    #expect(metadata == ["version": 5])
}

@Test func savingIntoAVersionOneFolderRaisesItFirst() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    let metadata = folder.url.appendingPathComponent("library.json")
    try Data(#"{"version": 1}"#.utf8).write(to: metadata)
    try folder.save(Person(name: "Daniel Mensah", isQuiet: true, created: Date(timeIntervalSince1970: 1_790_000_000)))
    #expect(try JSONSerialization.jsonObject(with: Data(contentsOf: metadata)) as? [String: Int] == ["version": 5])
}

@Test func everyFieldSurvivesARoundTripIncludingDeletedRecords() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    let groupID = UUID()
    let group = PersonGroup(
        id: groupID, name: "Friends", colour: .violet, order: 2,
        modified: Date(timeIntervalSince1970: 1_790_000_000.123),
        deleted: Date(timeIntervalSince1970: 1_790_000_100.456)
    )
    let person = Person(
        id: UUID(), name: "Amina Okello\r\n🧑🏽‍💻", role: "Director", organisation: "Baobab",
        emails: ["amina@example.com", "amina@work.example"], phones: ["+44 20 7946 0000"],
        linkedIn: "amina-okello", groupID: groupID, tags: ["energy", "climate"],
        followUp: day("2027-02-28"), caresAbout: "Trees", promised: "An introduction",
        history: [
            Interaction(
                id: UUID(), day: day("2026-12-06"), text: "Lunch\r\nWas good",
                kind: .meal, kindIsChosen: true, created: Date(timeIntervalSince1970: 1_790_000_000.123)
            ),
            Interaction(
                id: UUID(), day: day("2026-11-29"), text: "Call",
                kind: .call, created: Date(timeIntervalSince1970: 1_789_000_000.789)
            )
        ],
        created: Date(timeIntervalSince1970: 1_780_000_000.001),
        modified: Date(timeIntervalSince1970: 1_790_000_000.123),
        deleted: Date(timeIntervalSince1970: 1_790_000_100.456)
    )
    try folder.save(group)
    try folder.save(person)
    let result = try folder.load()
    #expect(result.people == [person])
    #expect(result.groups == [group])
    #expect(result.unreadable.isEmpty)
    #expect(FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("People/\(person.id).json").path))

    let data = try Data(contentsOf: folder.url.appendingPathComponent("People/\(person.id).json"))
    let text = String(decoding: data, as: UTF8.self)
    #expect(text.contains("\"modified\" : \"2026-09-21T"))
    #expect(text.contains(".123Z\""))
    #expect(text.contains("\"followUp\" : \"2027-02-28\""))
    #expect(text.contains("\"groupID\" : \"\(groupID.uuidString)\""))
    #expect(text.range(of: #""name"\s*:\s*".*""#, options: .regularExpression) != nil)

    try folder.save(Person(
        name: "Jonas", created: Date(timeIntervalSince1970: 1_780_000_000.111),
        modified: Date(timeIntervalSince1970: 1_790_000_111.222)
    ))
    let replaced = try folder.load()
    #expect(replaced.people.count == 2)
    #expect(replaced.people.contains(person))
}

@Test func savingABatchPreparesTheFolderAndWritesEveryRecord() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    let people = (0..<20).map { index in
        Person(name: "Person \(index)", created: Date(timeIntervalSince1970: 1_790_000_000))
    }
    let group = PersonGroup(name: "Friends", colour: .teal, modified: Date(timeIntervalSince1970: 1_790_000_000))
    try folder.save(Library.Changes(people: people, groups: [group]))
    let loaded = try folder.load()
    #expect(Set(loaded.people) == Set(people))
    #expect(loaded.groups == [group])
    #expect(loaded.unreadable.isEmpty)
}

@Test func damagedFilesAreMovedAndLoadingContinues() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    let valid = Person(name: "Amina", created: Date(timeIntervalSince1970: 1_790_000_000))
    try folder.save(valid)
    let damaged = folder.url.appendingPathComponent("People/damaged.json")
    try Data("{ not json".utf8).write(to: damaged)

    let result = try folder.load()
    #expect(result.people == [valid])
    #expect(result.unreadable == ["damaged.json"])
    #expect(!FileManager.default.fileExists(atPath: damaged.path))
    let moved = folder.url.appendingPathComponent("Unreadable/damaged.json")
    #expect(try String(contentsOf: moved, encoding: .utf8) == "{ not json")
}

@Test func twoDamagedFilesWithTheSameNameOnDifferentRunsAreBothKept() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    let damaged = folder.url.appendingPathComponent("Groups/damaged.json")
    try Data("first".utf8).write(to: damaged)
    #expect(try folder.load().unreadable == ["damaged.json"])
    try Data("second".utf8).write(to: damaged)
    #expect(try folder.load().unreadable == ["damaged.json"])
    #expect(try String(contentsOf: folder.url.appendingPathComponent("Unreadable/damaged.json"), encoding: .utf8) == "first")
    #expect(try String(contentsOf: folder.url.appendingPathComponent("Unreadable/damaged-1.json"), encoding: .utf8) == "second")
    #expect(try folder.load().unreadable.isEmpty)
}

@Test func decodingDamageIncludesInvalidDatesAndInvalidFollowUpDates() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    let valid = Person(name: "Amina", created: Date(timeIntervalSince1970: 1_790_000_000))
    try folder.save(valid)
    let file = folder.url.appendingPathComponent("People/\(valid.id).json")
    var object = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
    object["created"] = "not a date"
    try JSONSerialization.data(withJSONObject: object).write(to: file)
    #expect(try folder.load().unreadable == ["\(valid.id).json"])

    try folder.save(valid)
    object = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
    object["followUp"] = "2027-02-30"
    try JSONSerialization.data(withJSONObject: object).write(to: file)
    #expect(try folder.load().unreadable == ["\(valid.id).json"])
    let invalid = try JSONSerialization.jsonObject(
        with: Data(contentsOf: folder.url.appendingPathComponent("Unreadable/\(valid.id)-1.json"))
    ) as? [String: Any]
    #expect(invalid?["followUp"] as? String == "2027-02-30")
}

@Test func versionOneOpensAndIsRaisedToTheCurrentVersion() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    let id = UUID()
    let record = """
        {"id": "\(id.uuidString)", "name": "Amina Okello", "followUp": "2027-01-13",
        "created": "2026-09-21T14:13:20.000Z", "modified": "2026-09-21T14:13:20.000Z"}
        """
    try Data(record.utf8).write(to: folder.url.appendingPathComponent("People/\(id.uuidString).json"))
    try Data(#"{"version": 1}"#.utf8).write(to: folder.url.appendingPathComponent("library.json"))

    let result = try folder.load()
    #expect(result.unreadable.isEmpty)
    #expect(result.people.first?.name == "Amina Okello")
    #expect(result.people.first?.followUp == day("2027-01-13"))
    #expect(result.people.first?.rhythm == nil)
    #expect(result.people.first?.isQuiet == false)
    #expect(result.people.first?.isPrivate == false)
    let data = try Data(contentsOf: folder.url.appendingPathComponent("library.json"))
    let metadata = try JSONSerialization.jsonObject(with: data) as? [String: Int]
    #expect(metadata == ["version": 5])

    // And it saves on from there.
    try folder.save(Person(name: "Jonas", created: Date(timeIntervalSince1970: 1_790_000_000)))
    #expect(try folder.load().people.count == 2)
}

@Test func aNewerVersionIsRefused() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    try Data(#"{"version": 6}"#.utf8).write(to: folder.url.appendingPathComponent("library.json"))
    #expect(throws: LibraryError.newerVersion(6)) { try folder.load() }
    #expect(throws: LibraryError.newerVersion(6)) {
        try folder.save(Person(name: "Amina", created: Date(timeIntervalSince1970: 1)))
    }
}

@Test func newerVersionThrowsWithoutChangingAnything() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    let person = Person(name: "Amina", created: Date(timeIntervalSince1970: 1_790_000_000))
    try folder.save(person)
    let damaged = folder.url.appendingPathComponent("People/damaged.json")
    try Data("damaged".utf8).write(to: damaged)
    try Data(#"{"version": 9}"#.utf8).write(to: folder.url.appendingPathComponent("library.json"))
    let before = try FileManager.default.subpathsOfDirectory(atPath: folder.url.path).sorted()
    #expect(throws: LibraryError.newerVersion(9)) { try folder.load() }
    let after = try FileManager.default.subpathsOfDirectory(atPath: folder.url.path).sorted()
    #expect(after == before)
    #expect(FileManager.default.fileExists(atPath: damaged.path))
    #expect(!FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("Unreadable").path))
    #expect(throws: LibraryError.newerVersion(9)) {
        try folder.save(Person(name: "Must not be saved", created: Date(timeIntervalSince1970: 1_790_000_000)))
    }
    #expect(try FileManager.default.subpathsOfDirectory(atPath: folder.url.path).sorted() == before)
}

@Test func damagedMetadataIsKeptAndOtherRecordsStillLoad() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    let person = Person(name: "Amina", created: Date(timeIntervalSince1970: 1_790_000_000))
    try folder.save(person)
    let metadata = folder.url.appendingPathComponent("library.json")
    try Data("not json".utf8).write(to: metadata)
    let result = try folder.load()
    #expect(result.people == [person])
    #expect(result.unreadable == ["library.json"])
    #expect(!FileManager.default.fileExists(atPath: metadata.path))
    #expect(try String(contentsOf: folder.url.appendingPathComponent("Unreadable/library.json"), encoding: .utf8) == "not json")
    let added = Person(name: "Jonas", created: Date(timeIntervalSince1970: 1_790_000_100))
    try folder.save(added)
    let reloaded = try folder.load()
    #expect(Set(reloaded.people) == Set([person, added]))
    #expect(reloaded.unreadable.isEmpty)
}

@Test func missingMetadataIsRecreatedWithoutLosingPeople() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    let person = Person(name: "Amina", created: Date(timeIntervalSince1970: 1_790_000_000))
    try folder.save(person)
    try FileManager.default.removeItem(at: folder.url.appendingPathComponent("library.json"))
    let loaded = try folder.load()
    #expect(loaded.people == [person])
    #expect(loaded.unreadable.isEmpty)
    let added = Person(name: "Jonas", created: Date(timeIntervalSince1970: 1_790_000_100))
    try folder.save(added)
    #expect(Set(try folder.load().people) == Set([person, added]))
}

@Test func decodingNeedsOnlyRequiredFieldsAndDefaultsFutureFields() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    let minimalID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    let modifiedID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    let groupID = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!
    let interactionID = UUID(uuidString: "00000000-0000-0000-0000-000000000004")!
    let minimal: [String: Any] = [
        "id": minimalID.uuidString, "name": "Amina",
        "history": [["id": interactionID.uuidString, "day": "2027-01-31", "text": "Hello", "kind": "future-kind"]]
    ]
    let withModified: [String: Any] = [
        "id": modifiedID.uuidString, "name": "Jonas", "modified": "2026-09-21T14:13:20.123Z"
    ]
    let group: [String: Any] = ["id": groupID.uuidString, "name": "Friends", "colour": "future-colour"]
    let people = folder.url.appendingPathComponent("People")
    let groups = folder.url.appendingPathComponent("Groups")
    try JSONSerialization.data(withJSONObject: minimal).write(to: people.appendingPathComponent("\(minimalID.uuidString).json"))
    try JSONSerialization.data(withJSONObject: withModified).write(to: people.appendingPathComponent("\(modifiedID.uuidString).json"))
    try JSONSerialization.data(withJSONObject: group).write(to: groups.appendingPathComponent("\(groupID.uuidString).json"))

    let result = try folder.load()
    #expect(result.unreadable.isEmpty)
    let decodedMinimal = result.people.first { $0.id == minimalID }
    #expect(decodedMinimal?.created == Date(timeIntervalSince1970: 0))
    #expect(decodedMinimal?.modified == Date(timeIntervalSince1970: 0))
    #expect(decodedMinimal?.history.first?.kind == .note)
    #expect(decodedMinimal?.history.first?.kindIsChosen == false)
    let decodedModified = result.people.first { $0.id == modifiedID }
    #expect(decodedModified?.created == Date(timeIntervalSince1970: 1_790_000_000.123))
    #expect(decodedModified?.modified == Date(timeIntervalSince1970: 1_790_000_000.123))
    let decodedGroup = result.groups.first { $0.id == groupID }
    #expect(decodedGroup?.colour == .slate)
    #expect(decodedGroup?.order == 0)
    #expect(decodedGroup?.modified == Date(timeIntervalSince1970: 0))
}

@Test func loadsFiveThousandPeople() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    let people = folder.url.appendingPathComponent("People")
    for index in 0..<5_000 {
        let id = UUID()
        let object: [String: Any] = [
            "id": id.uuidString, "name": "Person \(index)", "role": "Director",
            "organisation": "Baobab", "emails": [], "phones": [], "linkedIn": "",
            "groupID": NSNull(), "tags": ["energy"], "followUp": NSNull(),
            "caresAbout": "Trees", "promised": "", "history": [],
            "created": "2026-09-21T14:13:20.000Z",
            "modified": "2026-09-21T14:13:20.000Z", "deleted": NSNull()
        ]
        let data = try JSONSerialization.data(withJSONObject: object)
        try data.write(to: people.appendingPathComponent("\(id.uuidString).json"))
    }
    let started = ContinuousClock.now
    let result = try folder.load()
    let elapsed = started.duration(to: .now)
#if !DEBUG
    #expect(elapsed < .seconds(1))
#endif
    #expect(result.people.count == 5_000)
    #expect(result.unreadable.isEmpty)
    #expect(result.people.contains { $0.name == "Person 4999" })
}

@Test func hiddenFilesAndOtherExtensionsAreIgnored() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    for name in [".hidden.json", "notes.txt", "backup.json.bak"] {
        try Data("damaged".utf8).write(to: folder.url.appendingPathComponent("People/\(name)"))
    }
    try Data("damaged".utf8).write(to: folder.url.appendingPathComponent("Groups/.hidden.json"))
    let result = try folder.load()
    #expect(result.unreadable.isEmpty)
    #expect(FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("People/.hidden.json").path))
    #expect(!FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("Unreadable").path))
}

@Test(.enabled(if: geteuid() != 0))
func unreadablePermissionsLeaveTheFileInPlace() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    let valid = Person(name: "Amina", created: Date(timeIntervalSince1970: 1_790_000_000))
    try folder.save(valid)
    let file = folder.url.appendingPathComponent("People/\(valid.id).json")
    try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
    let result = try folder.load()
    #expect(result.people.isEmpty)
    #expect(result.unreadable == ["\(valid.id).json"])
    #expect(FileManager.default.fileExists(atPath: file.path))
    #expect(!FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("Unreadable/\(valid.id).json").path))
}

@Test func savingAfterDeletingKeepsOnlyTheTombstone() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    var library = Library(people: [Person(
        name: "Amina", role: "Director", emails: ["amina@example.com"],
        created: Date(timeIntervalSince1970: 1_790_000_000)
    )])
    let id = library.people[0].id
    library.deletePerson(id, now: Date(timeIntervalSince1970: 1_790_000_100))
    let changes = library.takeChanges()
    for person in changes.people { try folder.save(person) }
    let result = try folder.load()
    #expect(result.people == library.allPeople)
    #expect(result.people.first?.role == "")
    #expect(result.people.first?.emails == [])
    #expect(result.people.first?.deleted != nil)
}
