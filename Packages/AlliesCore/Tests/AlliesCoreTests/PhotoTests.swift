import Foundation
import Testing
@testable import AlliesCore

private let fixed = Date(timeIntervalSince1970: 1_800_000_000)
private let oldPhoto = Data("older picture".utf8)
private let newPhoto = Data("newer picture".utf8)

@Test func aPhotoSurvivesSavingAndLoadingTheFolder() throws {
    let folder = LibraryFolder(url: FileManager.default.temporaryDirectory.appendingPathComponent("AlliesPhotoTests-\(UUID())"))
    defer { try? FileManager.default.removeItem(at: folder.url) }
    let person = Person(name: "Amina Okello", photo: oldPhoto, created: fixed, modified: fixed)
    try folder.save(person)
    let result = try folder.load()
    #expect(result.people.first?.photo == oldPhoto)
    #expect(result.unreadable.isEmpty)
}

@Test func aDamagedPhotoInTheJSONReadsAsNilAndThePersonStays() throws {
    let folder = LibraryFolder(url: FileManager.default.temporaryDirectory.appendingPathComponent("AlliesPhotoTests-\(UUID())"))
    defer { try? FileManager.default.removeItem(at: folder.url) }
    _ = try folder.load()
    let json = """
    {"id":"AAAAAAAA-0000-0000-0000-000000000001","name":"Amina Okello","photo":"not a picture",
     "history":[],"created":"2026-12-01T09:00:00.000Z","modified":"2026-12-01T09:00:00.000Z"}
    """
    try Data(json.utf8).write(to: folder.url.appendingPathComponent("People/damaged-photo.json"))
    let result = try folder.load()
    #expect(result.people.first?.name == "Amina Okello")
    #expect(result.people.first?.photo == nil)
    #expect(result.unreadable.isEmpty)
}

@Test func aMissingPhotoInAnOldRecordReadsAsNil() throws {
    let json = """
    {"id":"AAAAAAAA-0000-0000-0000-000000000001","name":"Amina Okello",
     "history":[],"created":"2026-12-01T09:00:00.000Z","modified":"2026-12-01T09:00:00.000Z"}
    """
    #expect(try RecordCoding.decoder.decode(Person.self, from: Data(json.utf8)).photo == nil)
}

@Test func aBackupKeepsThePhotoAndARestoreBringsItBackAtVersionFive() throws {
    let person = Person(name: "Amina Okello", photo: oldPhoto, created: fixed, modified: fixed)
    let backup = Backup(created: fixed, people: [person], groups: [])
    let data = try backup.data()
    #expect(String(decoding: data, as: UTF8.self).contains("\"version\":5"))
    let restored = try Backup(data: data)
    #expect(restored.people.first?.photo == oldPhoto)
    var library = Library()
    library.restore(restored, now: restored.created)
    #expect(library.person(person.id)?.photo == oldPhoto)
}

@Test func aDeletedPersonsRecordHoldsNoPhotoAnyMore() throws {
    let person = Person(name: "Amina Okello", photo: oldPhoto, created: fixed, modified: fixed)
    var library = Library(people: [person])
    library.deletePerson(person.id, now: fixed)
    #expect(library.allPeople.first?.photo == nil)
    #expect(library.allPeople.first?.deleted == fixed)
}

@Test func anImportGivesANewPersonThePhoto() {
    let candidate = ImportCandidate(name: "Amina Okello", photo: oldPhoto)
    let plan = ImportPlan(candidates: [candidate], existing: [])
    let people = plan.apply([:], existing: [], now: fixed)
    #expect(people.first?.photo == oldPhoto)
}

@Test func anImportGivesAPersonWhoIsHereAPhoto() {
    let person = Person(name: "Amina Okello", emails: ["amina@example.com"], created: fixed, modified: fixed)
    let candidate = ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"], photo: oldPhoto)
    let plan = ImportPlan(candidates: [candidate], existing: [person])
    guard case .same(let id) = plan.items[0].outcome else { Issue.record("Expected a match"); return }
    #expect(id == person.id)
    let people = plan.apply([:], existing: [person], now: fixed)
    #expect(people.first?.photo == oldPhoto)
    #expect(people.first?.modified == fixed)
}

@Test func anImportKeepsThePhotoTheOwnerChose() {
    let person = Person(name: "Amina Okello", emails: ["amina@example.com"], photo: oldPhoto, created: fixed, modified: fixed)
    let candidate = ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"], photo: newPhoto)
    let plan = ImportPlan(candidates: [candidate], existing: [person])
    #expect(plan.items[0].outcome == .unchanged(person.id))
    #expect(plan.apply([:], existing: [person], now: fixed).isEmpty)
    #expect(plan.apply([0: .merge(person.id)], existing: [person], now: fixed).isEmpty)
}

@Test func aContactWithoutAPhotoKeepsTheOneAlreadyHere() {
    let person = Person(name: "Amina Okello", emails: ["amina@example.com"], photo: oldPhoto, created: fixed, modified: fixed)
    let candidate = ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"])
    let plan = ImportPlan(candidates: [candidate], existing: [person])
    #expect(plan.items[0].outcome == .unchanged(person.id))
    #expect(plan.apply([:], existing: [person], now: fixed).isEmpty)
}

@Test func aPersonWithTheVerySamePhotoIsUnchanged() {
    let person = Person(name: "Amina Okello", emails: ["amina@example.com"], photo: oldPhoto, created: fixed, modified: fixed)
    let candidate = ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"], photo: oldPhoto)
    let plan = ImportPlan(candidates: [candidate], existing: [person])
    #expect(plan.items[0].outcome == .unchanged(person.id))
    #expect(plan.apply([:], existing: [person], now: fixed).isEmpty)
}

@Test func undoOfAnImportTakesThePhotoBack() {
    let before = Library(people: [Person(name: "Amina Okello", emails: ["amina@example.com"], created: fixed, modified: fixed)])
    var library = before
    let candidate = ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"], photo: oldPhoto)
    _ = library.apply(ImportPlan(candidates: [candidate], existing: before.people), decisions: [:], now: fixed)
    #expect(library.people.first?.photo == oldPhoto)
    library.change(to: before, now: fixed)
    #expect(library.people.first?.photo == nil)
    #expect(library == before)
}

@Test func aLibraryOfFiveThousandPhotosStaysQuickWithOneFollowUpChange() throws {
    let photos = (0..<5_000).map { Data(repeating: UInt8($0 % 256), count: 15_000) }
    let people = photos.indices.map { index in
        Person(
            name: "Person \(index)", photo: photos[index],
            followUp: CalendarDay(year: 2027, month: 1, day: 1), created: fixed, modified: fixed
        )
    }
    let original = Library(people: people)
    var changed = original
    _ = changed.takeChanges()
    let day = CalendarDay(year: 2027, month: 2, day: 1)!
    let clock = ContinuousClock()
    let start = clock.now
    changed.setFollowUp(day, for: people[2_500].id, now: fixed)
    let changes = changed.takeChanges()
    let unchanged = changed == original
    let elapsed = start.duration(to: clock.now)
    #expect(changes.people.count == 1)
    #expect(changes.people.first?.photo == photos[2_500])
    #expect(!unchanged)
    #expect(elapsed < .seconds(1))
}

@Test func theCSVExportHasNoPhotoColumn() {
    let person = Person(name: "Amina Okello", emails: ["amina@example.com"], photo: oldPhoto)
    let csv = CSVExport.people([person], groups: [])
    #expect(!csv.lowercased().contains("photo"))
    #expect(csv.contains("Name,Role,Organisation,Emails,Phones,LinkedIn,Birthday,Group,"))
}
