import Foundation
import Testing
@testable import AlliesCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private func backupFixture() -> Backup {
    let group = PersonGroup(
        id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
        name: "Family", colour: .teal, order: 0,
        modified: Date(timeIntervalSince1970: 1_790_000_000))
    let person = Person(
        id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
        name: "Amina Okello", role: "Investment director", organisation: "Baobab Growth Fund",
        emails: ["amina@example.com"], groupID: group.id, tags: ["energy"],
        followUp: day("2027-01-13"),
        history: [Interaction(day: day("2026-12-06"), text: "Call.", kind: .call, created: Date(timeIntervalSince1970: 1_789_500_000.125))],
        created: Date(timeIntervalSince1970: 1_789_000_000.25),
        modified: Date(timeIntervalSince1970: 1_790_000_000.5))
    let deleted = Person(
        id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
        name: "Old Olga", created: Date(timeIntervalSince1970: 1_780_000_000),
        deleted: Date(timeIntervalSince1970: 1_790_000_000))
    return Backup(
        created: Date(timeIntervalSince1970: 1_790_000_000.25),
        people: [person, deleted], groups: [group])
}

@Test func backupSurvivesSavingAndLoading() throws {
    let backup = backupFixture()
    let restored = try Backup(data: backup.data())
    #expect(restored == backup)
}

@Test func backupIsReadableJsonWithSortedKeysAndMillisecondDates() throws {
    let text = String(data: try backupFixture().data(), encoding: .utf8)!
    #expect(text.contains("\"format\":\"allies-backup\""))
    #expect(text.contains("\"version\":5"))
    #expect(text.contains(".250Z"))
    #expect(text.contains(".500Z"))
    let keys = ["created", "format", "groups", "people", "version"]
    var previous: String.Index?
    for key in keys {
        let range = text.range(of: "\"\(key)\"")!
        if let previous { #expect(range.lowerBound > previous) }
        previous = range.lowerBound
    }
}

@Test func backupReadsDatesWithoutFractionalSeconds() throws {
    let data = Data("""
        {"format":"allies-backup","version":1,"created":"2026-12-21T10:00:00Z","people":[{"id":"22222222-2222-2222-2222-222222222222","name":"Amina Okello","created":"2026-12-20T09:00:00Z","modified":"2026-12-21T10:00:00Z","history":[{"id":"77777777-7777-7777-7777-777777777777","day":"2026-12-19","text":"Call","kind":"call","created":"2026-12-19T12:00:00Z"}]}],"groups":[]}
        """.utf8)
    let backup = try Backup(data: data)
    #expect(backup.created == Date(timeIntervalSince1970: 1_797_847_200))
    #expect(backup.people[0].created == Date(timeIntervalSince1970: 1_797_757_200))
    #expect(backup.people[0].history[0].created == Date(timeIntervalSince1970: 1_797_681_600))
}

@Test func fileNameUsesTheDay() {
    #expect(Backup.fileName(for: day("2026-12-30")) == "Allies backup 2026-12-30.alliesbackup")
}

@Test func notABackupWhenNotJsonOrAnotherFormat() {
    #expect(throws: BackupError.notABackup) { try Backup(data: Data("not json".utf8)) }
    let other = Data("{\"format\": \"other\", \"version\": 1}".utf8)
    #expect(throws: BackupError.notABackup) { try Backup(data: other) }
    #expect(throws: BackupError.notABackup) { try Backup(data: Data("[1, 2]".utf8)) }
}

@Test func versionOneBackupStillRestores() throws {
    let id = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    let data = Data("""
        {"format":"allies-backup","version":1,"created":"2026-12-21T10:00:00Z","people":[{"id":"\(id.uuidString)","name":"Amina Okello","created":"2026-12-20T09:00:00Z","modified":"2026-12-21T10:00:00Z"}],"groups":[]}
        """.utf8)
    let backup = try Backup(data: data)
    #expect(backup.people.first?.name == "Amina Okello")
    #expect(backup.people.first?.rhythm == nil)
    #expect(backup.people.first?.isQuiet == false)
    var library = Library()
    library.restore(backup, now: backup.created)
    #expect(library.person(id)?.name == "Amina Okello")
}

@Test func aBackupThatWasCutOffIsDamaged() throws {
    let data = try Backup(created: Date(timeIntervalSince1970: 1_800_000_000), people: [Person(name: "Amina Okello")], groups: []).data()
    #expect(throws: BackupError.damaged) { try Backup(data: data.dropLast(40)) }
}

@Test func newerVersionWhenVersionIsHigher() {
    let data = Data("{\"format\": \"allies-backup\", \"version\": 6}".utf8)
    #expect(throws: BackupError.newerVersion(6)) { try Backup(data: data) }
}

@Test func damagedWhenTheRestCannotBeDecoded() {
    let missingVersion = Data("{\"format\": \"allies-backup\"}".utf8)
    #expect(throws: BackupError.damaged) { try Backup(data: missingVersion) }
    let badPeople = Data("{\"format\": \"allies-backup\", \"version\": 1, \"created\": \"2026-12-21T10:00:00.000Z\", \"people\": [{\"name\": 3}], \"groups\": []}".utf8)
    #expect(throws: BackupError.damaged) { try Backup(data: badPeople) }
    let badDate = Data("{\"format\": \"allies-backup\", \"version\": 1, \"created\": \"soon\", \"people\": [], \"groups\": []}".utf8)
    #expect(throws: BackupError.damaged) { try Backup(data: badDate) }
}

@Test func mergePrefersTheLaterModifiedAndKeepsCurrentOnTie() {
    let backup = backupFixture()
    let id = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    let newerInBackup = Person(id: id, name: "Backup Name", created: Date(timeIntervalSince1970: 1), modified: Date(timeIntervalSince1970: 2_000_000_000))
    let olderCurrent = Person(id: id, name: "Current Name", created: Date(timeIntervalSince1970: 1), modified: Date(timeIntervalSince1970: 1))
    let tieCurrent = Person(id: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!, name: "Tie Current", created: Date(timeIntervalSince1970: 1), modified: Date(timeIntervalSince1970: 5))
    let tieBackup = Person(id: tieCurrent.id, name: "Tie Backup", created: Date(timeIntervalSince1970: 1), modified: Date(timeIntervalSince1970: 5))
    let merged = Backup(created: backup.created, people: [newerInBackup, tieBackup], groups: [])
        .merged(withPeople: [olderCurrent, tieCurrent], groups: [], now: backup.created)
    let byName = Dictionary(uniqueKeysWithValues: merged.people.map { ($0.id, $0.name) })
    #expect(byName[id] == "Backup Name")
    #expect(byName[tieCurrent.id] == "Tie Current")
    #expect(merged.people.count == 2)
}

@Test func mergeDropsGroupReferenceWhenTheGroupIsNowhere() {
    let groupID = UUID(uuidString: "55555555-5555-5555-5555-555555555555")!
    let person = Person(name: "Amina Okello", groupID: groupID, created: Date(timeIntervalSince1970: 1))
    let backup = Backup(created: Date(timeIntervalSince1970: 2), people: [person], groups: [])
    let merged = backup.merged(withPeople: [], groups: [], now: backup.created)
    #expect(merged.people[0].groupID == nil)
    let kept = backup.merged(withPeople: [], groups: [PersonGroup(id: groupID, name: "Family", colour: .teal, modified: Date(timeIntervalSince1970: 1))], now: backup.created)
    #expect(kept.people[0].groupID == groupID)
    #expect(kept.groups.count == 1)
}

@Test func mergeDropsReferenceToAGroupThatExistsOnlyAsDeleted() throws {
    let groupID = UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
    let person = Person(name: "Amina Okello", groupID: groupID, created: Date(timeIntervalSince1970: 1))
    let group = PersonGroup(id: groupID, name: "Old circle", colour: .teal,
                            modified: Date(timeIntervalSince1970: 2), deleted: Date(timeIntervalSince1970: 2))
    let backup = Backup(created: Date(timeIntervalSince1970: 2), people: [person], groups: [group])
    let decoded = try Backup(data: backup.data())
    let fromBackup = decoded.merged(withPeople: [], groups: [], now: decoded.created)
    #expect(fromBackup.groups.count == 1)
    #expect(fromBackup.people[0].groupID == nil)
    let fromCurrentBackup = Backup(created: Date(timeIntervalSince1970: 2), people: [], groups: [])
    let fromCurrent = fromCurrentBackup.merged(withPeople: [person], groups: [group], now: fromCurrentBackup.created)
    #expect(fromCurrent.people[0].groupID == nil)
}

@Test func mergeKeepsDeletedRecords() {
    let backup = backupFixture()
    let merged = backup.merged(withPeople: [], groups: [], now: backup.created)
    #expect(merged.people.contains { $0.name == "Old Olga" && $0.deleted != nil })
}
