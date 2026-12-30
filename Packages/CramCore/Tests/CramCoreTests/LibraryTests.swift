import Foundation
import Testing
@testable import CramCore

private let created = Date(timeIntervalSince1970: 1_790_000_000)
private let later = created.addingTimeInterval(60)

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private func person(
    _ id: UUID = UUID(), name: String = "Amina Okello", modified: Date = created,
    followUp: CalendarDay? = nil, deleted: Date? = nil
) -> Person {
    Person(id: id, name: name, followUp: followUp, created: created, modified: modified, deleted: deleted)
}

private func temporaryFolder() -> LibraryFolder {
    LibraryFolder(url: FileManager.default.temporaryDirectory.appendingPathComponent("CramTests-\(UUID())"))
}

@Test func initialLibraryHasNoPendingChangesAndHidesDeletedRecords() {
    let liveID = UUID()
    let goneID = UUID()
    let groupID = UUID()
    let live = person(liveID)
    let gone = person(goneID, name: "", deleted: later)
    let group = PersonGroup(id: groupID, name: "Friends", colour: .teal, modified: created)
    let deletedGroup = PersonGroup(name: "", colour: .slate, modified: later, deleted: later)
    var library = Library(people: [live, gone], groups: [group, deletedGroup])

    #expect(library.people == [live])
    #expect(library.allPeople.count == 2)
    #expect(library.groups == [group])
    #expect(library.allGroups.count == 2)
    #expect(library.person(liveID) == live)
    #expect(library.person(goneID) == nil)
    #expect(library.person(UUID()) == nil)
    #expect(library.group(groupID) == group)
    #expect(library.group(nil) == nil)
    #expect(library.group(deletedGroup.id) == nil)
    #expect(library.takeChanges().isEmpty)
}

@Test func puttingRecordsTracksChangesAndNeverMovesModifiedBackwards() {
    let id = UUID()
    let groupID = UUID()
    var library = Library()
    let first = person(id, modified: later)
    library.put(first, now: created)
    #expect(library.person(id) == first)
    #expect(library.takeChanges().people == [first])

    library.put(first, now: later.addingTimeInterval(60))
    #expect(library.takeChanges().isEmpty)

    let older = person(id, name: "Amina O.", modified: created)
    library.put(older, now: created.addingTimeInterval(-60))
    #expect(library.person(id)?.modified == later)
    #expect(library.person(id)?.name == "Amina O.")
    #expect(library.takeChanges().people.count == 1)

    var group = PersonGroup(id: groupID, name: "Friends", colour: .coral, modified: later)
    library.put(group, now: created)
    #expect(library.group(groupID) == group)
    #expect(library.takeChanges().groups == [group])
    library.put(group, now: later.addingTimeInterval(1))
    #expect(library.takeChanges().isEmpty)
    group.name = "Family"
    library.put(group, now: created)
    #expect(library.group(groupID)?.modified == later)
    #expect(library.takeChanges().groups.count == 1)
}

@Test func pendingChangesDoNotAffectEqualityAndAreTakenOnlyOnce() {
    let id = UUID()
    let groupID = UUID()
    var library = Library()
    library.put(person(id), now: created)
    library.put(PersonGroup(id: groupID, name: "Work", colour: .blue, modified: created), now: created)
    #expect(!library.takeChanges().isEmpty)
    #expect(library.takeChanges().isEmpty)

    let copy = library
    library.put(person(id, name: "Amina Updated"), now: later)
    #expect(copy != library)
    #expect(copy.person(id)?.name == "Amina Okello")

    var other = Library(people: library.allPeople.reversed(), groups: library.allGroups)
    #expect(other == library)
    #expect(other.takeChanges().isEmpty)
}

@Test func gotInTouchAddsANoteAndMovesFollowUpOneCalendarMonth() {
    let id = UUID()
    var library = Library(people: [person(id, followUp: day("2027-03-15"))])
    let today = day("2027-01-31")
    library.gotInTouch(id, today: today, now: later)
    let updated = library.person(id)!
    #expect(updated.history.count == 1)
    #expect(updated.history[0].text == "Got in touch.")
    #expect(updated.history[0].day == today)
    #expect(updated.history[0].kind == .note)
    #expect(updated.followUp == day("2027-02-28"))
    #expect(updated.modified == later)
    #expect(library.takeChanges().people == [updated])
}

@Test func loggingTrimsTextAndIgnoresBlankInputIncludingWindowsLineEndings() {
    let id = UUID()
    var library = Library(people: [person(id, followUp: day("2027-03-01"))])
    library.log(" \r\n\t ", for: id, today: day("2027-01-01"), followUp: nil, kind: .call, now: later)
    #expect(library.person(id) == person(id, followUp: day("2027-03-01")))
    #expect(library.takeChanges().isEmpty)

    library.log(" \r\n  Lunch at Amina's\r\n ", for: id, today: day("2027-01-02"), followUp: nil, kind: .meal, now: later)
    #expect(library.person(id)?.history.count == 1)
    #expect(library.person(id)?.history[0].text == "Lunch at Amina's")
    #expect(library.person(id)?.history[0].kind == .meal)
    #expect(library.person(id)?.followUp == day("2027-03-01"))
}

@Test func loggingChoosesFollowUpFromExplicitInputAndCurrentDate() {
    let explicitID = UUID()
    let overdueID = UUID()
    let todayID = UUID()
    let futureID = UUID()
    let nilID = UUID()
    let today = day("2027-02-10")
    var library = Library(people: [
        person(explicitID), person(overdueID, followUp: day("2027-02-09")),
        person(todayID, followUp: today), person(futureID, followUp: day("2027-02-11")),
        person(nilID)
    ])
    library.log("Called", for: explicitID, today: today, followUp: day("2027-04-01"), kind: .call, now: later)
    library.log("Called", for: overdueID, today: today, followUp: nil, kind: .call, now: later)
    library.log("Called", for: todayID, today: today, followUp: nil, kind: .call, now: later)
    library.log("Called", for: futureID, today: today, followUp: nil, kind: .call, now: later)
    library.log("Called", for: nilID, today: today, followUp: nil, kind: .call, now: later)
    #expect(library.person(explicitID)?.followUp == day("2027-04-01"))
    #expect(library.person(overdueID)?.followUp == day("2027-03-10"))
    #expect(library.person(todayID)?.followUp == day("2027-03-10"))
    #expect(library.person(futureID)?.followUp == day("2027-02-11"))
    #expect(library.person(nilID)?.followUp == nil)
}

@Test func settingFollowUpCanClearItAndDoesNothingWhenUnchanged() {
    let id = UUID()
    var library = Library(people: [person(id)])
    library.setFollowUp(day("2027-01-10"), for: id, now: later)
    #expect(library.person(id)?.followUp == day("2027-01-10"))
    #expect(library.person(id)?.modified == later)
    _ = library.takeChanges()
    library.setFollowUp(day("2027-01-10"), for: id, now: later.addingTimeInterval(10))
    #expect(library.person(id)?.modified == later)
    #expect(library.takeChanges().isEmpty)
    library.setFollowUp(nil, for: id, now: created)
    #expect(library.person(id)?.followUp == nil)
    #expect(library.person(id)?.modified == later)
}

@Test func deletingAPersonClearsPersonalDetailsAndKeepsATombstone() {
    let id = UUID()
    let original = Person(
        id: id, name: "Amina Okello", role: "Director", organisation: "Baobab",
        emails: ["amina@example.com"], phones: ["+44 20 7946 0000"], linkedIn: "amina",
        groupID: UUID(), tags: ["energy"], followUp: day("2027-01-01"),
        caresAbout: "Trees", promised: "Introduction",
        history: [Interaction(day: day("2026-12-01"), text: "Lunch", kind: .meal, created: created)],
        created: created, modified: later
    )
    var library = Library(people: [original])
    library.deletePerson(id, now: later.addingTimeInterval(10))
    let tombstone = Person(id: id, name: "", created: created, modified: later.addingTimeInterval(10), deleted: later.addingTimeInterval(10))
    #expect(library.allPeople == [tombstone])
    #expect(library.person(id) == nil)
    #expect(library.people.isEmpty)
    #expect(library.takeChanges().people == [tombstone])

    library.deletePerson(id, now: later.addingTimeInterval(20))
    library.gotInTouch(id, today: day("2027-01-01"), now: later)
    library.log("Hello", for: id, today: day("2027-01-01"), followUp: nil, kind: .note, now: later)
    library.setFollowUp(day("2027-01-01"), for: id, now: later)
    #expect(library.allPeople == [tombstone])
    #expect(library.takeChanges().isEmpty)
}

@Test func deletingAGroupLeavesPeopleWithoutAGroup() {
    let groupID = UUID()
    let firstID = UUID()
    let secondID = UUID()
    var first = person(firstID)
    first.groupID = groupID
    var second = person(secondID)
    second.groupID = groupID
    let group = PersonGroup(id: groupID, name: "Friends", colour: .teal, modified: created)
    var library = Library(people: [first, second], groups: [group])
    library.deleteGroup(groupID, now: later)
    #expect(library.group(groupID) == nil)
    #expect(library.allGroups.first?.deleted == later)
    #expect(library.allGroups.first?.name == "")
    #expect(library.allGroups.first?.colour == .slate)
    #expect(library.allGroups.first?.order == 0)
    #expect(library.people.allSatisfy { $0.groupID == nil })
    #expect(library.people.allSatisfy { $0.modified == later })
    let changes = library.takeChanges()
    #expect(changes.people.count == 2)
    #expect(changes.groups.count == 1)
    #expect(library.takeChanges().isEmpty)
}

@Test func aPersonRestoredWhileItsGroupIsDeletedShowsNoGroup() {
    let groupID = UUID()
    let personID = UUID()
    var member = person(personID)
    member.groupID = groupID
    let group = PersonGroup(id: groupID, name: "Friends", colour: .teal, modified: created)
    var library = Library(people: [member], groups: [group])
    library.deleteGroup(groupID, now: later)
    _ = library.takeChanges()

    library.put(member, now: later.addingTimeInterval(10))
    #expect(library.person(personID)?.groupID == groupID)
    #expect(library.group(library.person(personID)?.groupID) == nil)

    library.put(group, now: later.addingTimeInterval(20))
    #expect(library.group(library.person(personID)?.groupID)?.id == group.id)
}

@Test func movingGroupsSetsSidebarOrderAndRecordsOnlyMovedGroups() {
    let ids = [UUID(), UUID(), UUID()]
    let groups = ids.enumerated().map { index, id in
        PersonGroup(id: id, name: "Group \(index)", colour: .blue, order: index, modified: created)
    }
    var library = Library(groups: groups)
    _ = library.takeChanges()
    library.moveGroups([ids[2], ids[0], ids[1]], now: later)
    #expect(library.groups.map(\.id) == [ids[2], ids[0], ids[1]])
    #expect(library.groups.map(\.order) == [0, 1, 2])
    #expect(library.groups.allSatisfy { $0.modified == later })
    #expect(library.takeChanges().groups.count == 3)
    library.moveGroups([ids[2], ids[0], ids[1]], now: later.addingTimeInterval(10))
    #expect(library.takeChanges().isEmpty)
}

@Test func loggedInteractionTypesAreDetectedUnlessExplicitlyChosen() {
    let detectedID = UUID()
    let chosenID = UUID()
    var library = Library(people: [person(detectedID), person(chosenID)])
    let today = day("2027-01-31")
    library.gotInTouch(detectedID, today: today, now: later)
    library.log("Called", for: chosenID, today: today, followUp: nil, kind: .call, now: later, kindIsChosen: true)
    #expect(library.person(detectedID)?.history.first?.kindIsChosen == false)
    #expect(library.person(chosenID)?.history.first?.kindIsChosen == true)
}

@Test func unknownAndDeletedIDsIgnoreEveryOperation() {
    let deleted = person(name: "", deleted: created)
    let groupID = UUID()
    let deletedGroup = PersonGroup(id: groupID, name: "", colour: .slate, modified: created, deleted: created)
    var library = Library(people: [deleted], groups: [deletedGroup])
    let unknown = UUID()
    for id in [unknown, deleted.id] {
        library.gotInTouch(id, today: day("2027-01-01"), now: later)
        library.log("Hello", for: id, today: day("2027-01-01"), followUp: nil, kind: .note, now: later)
        library.setFollowUp(day("2027-01-01"), for: id, now: later)
        library.deletePerson(id, now: later)
    }
    library.deleteGroup(unknown, now: later)
    library.deleteGroup(groupID, now: later)
    library.moveGroups([unknown, groupID], now: later)
    #expect(library == Library(people: [deleted], groups: [deletedGroup]))
    #expect(library.takeChanges().isEmpty)
}

@Test func oddNamesAndVeryLongTextAreKeptVerbatim() {
    let id = UUID()
    let name = String(repeating: "🧑🏽‍💻", count: 1_000) + "\r\nمرحبا"
    let text = String(repeating: "Long note\r\n", count: 500)
    var library = Library(people: [person(id, name: name)])
    library.log(text, for: id, today: day("2027-01-01"), followUp: nil, kind: .note, now: later)
    #expect(library.person(id)?.name == name)
    #expect(library.person(id)?.history.first?.text == text.trimmingCharacters(in: .whitespacesAndNewlines))
    library.deletePerson(id, now: later)
    #expect(library.allPeople.first?.name == "")
    #expect(library.allPeople.first?.history.isEmpty == true)
}

@Test func undoingAnAddSurvivesARestart() {
    let earlier = Date(timeIntervalSince1970: 1_790_000_000), later = earlier.addingTimeInterval(60)
    let friends = PersonGroup(name: "Friends", colour: .coral, modified: earlier)
    let mei = Person(name: "Mei Tanaka", groupID: friends.id, created: earlier)
    let before = Library(people: [mei], groups: [friends])
    var library = before
    let jonas = Person(name: "Jonas Lindqvist", organisation: "Norrsken Advisory", created: earlier)
    library.put(jonas, now: earlier)
    let added = library
    _ = library.takeChanges()

    library.change(to: before, now: later)
    #expect(library.people.map(\.name) == ["Mei Tanaka"])
    let saved = library.takeChanges().people
    #expect(saved.map(\.id) == [jonas.id])
    #expect(saved.first?.deleted == later)

    library.change(to: added, now: later)
    #expect(library.person(jonas.id)?.organisation == "Norrsken Advisory")
    #expect(library.takeChanges().people.map(\.id) == [jonas.id])
}

@Test func undoingADeletedGroupGivesItsPeopleBack() {
    let earlier = Date(timeIntervalSince1970: 1_790_000_000), later = earlier.addingTimeInterval(60)
    let friends = PersonGroup(name: "Friends", colour: .coral, modified: earlier)
    let mei = Person(name: "Mei Tanaka", groupID: friends.id, created: earlier)
    let before = Library(people: [mei], groups: [friends])
    var library = before
    library.deleteGroup(friends.id, now: earlier)
    library.deletePerson(mei.id, now: earlier)
    library.change(to: before, now: later)
    #expect(library.group(friends.id)?.name == "Friends")
    #expect(library.person(mei.id)?.groupID == friends.id)
}

@Test func undoingADeletionBringsBackEveryDetail() {
    let id = UUID()
    let groupID = UUID()
    let original = Person(
        id: id, name: "Amina Okello", role: "Director", organisation: "Baobab",
        emails: ["amina@example.com"], phones: ["+44 20 7946 0000"], linkedIn: "amina",
        groupID: groupID, tags: ["energy"], followUp: day("2027-01-01"),
        caresAbout: "Trees", promised: "An introduction",
        history: [Interaction(day: day("2026-12-01"), text: "Lunch", kind: .meal, created: created)],
        created: created, modified: created
    )
    let before = Library(people: [original])
    var library = before
    library.deletePerson(id, now: later)
    #expect(library.person(id) == nil)
    library.change(to: before, now: later)
    let restored = library.person(id)
    #expect(restored?.name == "Amina Okello")
    #expect(restored?.role == "Director")
    #expect(restored?.organisation == "Baobab")
    #expect(restored?.emails == ["amina@example.com"])
    #expect(restored?.phones == ["+44 20 7946 0000"])
    #expect(restored?.linkedIn == "amina")
    #expect(restored?.groupID == groupID)
    #expect(restored?.tags == ["energy"])
    #expect(restored?.followUp == day("2027-01-01"))
    #expect(restored?.caresAbout == "Trees")
    #expect(restored?.promised == "An introduction")
    #expect(restored?.history.count == 1)
    #expect(restored?.deleted == nil)
}

@Test func loadingClearsDetailsFromRecordsDeletedBeforeThisChange() {
    let personID = UUID()
    let groupID = UUID()
    let oldPerson = Person(
        id: personID, name: "Amina Okello", role: "Director", organisation: "Baobab",
        emails: ["amina@example.com"], created: created, modified: later, deleted: later
    )
    let oldGroup = PersonGroup(
        id: groupID, name: "Friends", colour: .teal, order: 2, modified: later, deleted: later
    )
    var library = Library(people: [oldPerson], groups: [oldGroup])
    let clearedPerson = Person(id: personID, name: "", created: created, modified: later, deleted: later)
    let clearedGroup = PersonGroup(
        id: groupID, name: "", colour: .slate, order: 0, modified: later, deleted: later
    )
    #expect(library.allPeople == [clearedPerson])
    #expect(library.allGroups == [clearedGroup])
    #expect(library.people.isEmpty)
    #expect(library.groups.isEmpty)
    // The clearing counts as a change exactly once, so it can be saved once.
    let changes = library.takeChanges()
    #expect(changes.people == [clearedPerson])
    #expect(changes.groups == [clearedGroup])
    #expect(library.takeChanges().isEmpty)
    var reloaded = Library(people: changes.people, groups: changes.groups)
    #expect(reloaded == library)
    #expect(reloaded.takeChanges().isEmpty)
}

@Test func aRecordWithoutANameCountsAsDeleted() throws {
    let id = UUID()
    let nameless = Person(id: id, name: "", role: "Director", created: created, modified: later)
    let blank = Person(name: "  ", created: created, modified: later)
    var library = Library(people: [nameless, blank])
    #expect(library.people.isEmpty)
    #expect(library.person(id) == nil)
    let tombstone = try #require(library.allPeople.first { $0.id == id })
    #expect(tombstone.name == "")
    #expect(tombstone.role == "")
    #expect(tombstone.deleted == later)

    // A backup and a restore keep the record deleted.
    let backup = try Backup(data: Backup(created: later, people: library.allPeople, groups: []).data())
    let restored = Library(people: backup.people, groups: backup.groups)
    #expect(restored.people.isEmpty)
    #expect(restored.person(id) == nil)
    #expect(restored.allPeople.first { $0.id == id }?.deleted == later)

    // Putting the record back, as a restore does, also keeps it deleted.
    library.put(nameless, now: later)
    #expect(library.person(id) == nil)
    #expect(library.allPeople.first { $0.id == id }?.deleted == later)
}

@Test func aRecordWithoutANameNeverReachesListsCountsSearchImportOrCSV() {
    let nameless = Person(name: "", role: "Director", organisation: "Baobab", created: created)
    let library = Library(people: [nameless])
    let list = PeopleList(people: library.people, groups: library.groups, today: day("2027-01-01"))
    #expect(list.count(.everyone) == 0)
    #expect(list.sections(.everyone).isEmpty)
    #expect(list.sections(.everyone, search: "Director").isEmpty)
    let candidate = ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"])
    let plan = ImportPlan(candidates: [candidate], existing: library.people)
    #expect(plan.items.first?.outcome == .new)
    #expect(!CSVExport.people(library.people, groups: []).contains("Baobab"))
    #expect(!CSVExport.history(library.people).contains("Baobab"))
}

@Test func deletedDetailsStayOutOfFilesAndExports() throws {
    let id = UUID()
    let original = Person(
        id: id, name: "Amina Okello", role: "Director", organisation: "Baobab",
        emails: ["amina@example.com"], promised: "An introduction",
        history: [Interaction(day: day("2026-12-01"), text: "Lunch", kind: .meal, created: created)],
        created: created, modified: later
    )
    var library = Library(people: [original])
    library.deletePerson(id, now: later)
    let tombstone = try #require(library.allPeople.first)
    let recorded = String(decoding: try RecordCoding.encoder.encode(tombstone), as: UTF8.self)
    #expect(recorded.contains("\"name\" : \"\""))
    let backup = String(
        decoding: try Backup(created: later, people: library.allPeople, groups: []).data(), as: UTF8.self
    )
    for secret in ["Amina", "Director", "Baobab", "amina@example.com", "An introduction", "Lunch"] {
        #expect(!recorded.contains(secret))
        #expect(!backup.contains(secret))
    }
    #expect(!CSVExport.people(library.people, groups: []).contains("Amina"))
    #expect(!CSVExport.history(library.people).contains("Amina"))
}

@Test func aNamelessRecordOnDiskLoadsWithoutErrorAndStaysDeleted() throws {
    let folder = temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder.url) }
    _ = try folder.load()
    let id = UUID()
    let record = """
        {"id": "\(id.uuidString)", "name": "", "role": "Director",
        "created": "2026-09-21T14:13:20.000Z", "modified": "2026-09-21T14:13:20.000Z"}
        """
    try Data(record.utf8).write(to: folder.url.appendingPathComponent("People/\(id.uuidString).json"))
    let loaded = try folder.load()
    #expect(loaded.unreadable.isEmpty)
    let library = Library(people: loaded.people, groups: loaded.groups)
    #expect(library.people.isEmpty)
    #expect(library.person(id) == nil)
    #expect(library.allPeople.first?.deleted != nil)
    #expect(library.allPeople.first?.role == "")
}

@Test func aNameLeftOnDiskByAnOlderVersionIsClearedAndSavedOnce() throws {
    let folder = temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder.url) }
    _ = try folder.load()
    let id = UUID()
    let file = folder.url.appendingPathComponent("People/\(id.uuidString).json")
    let record = """
        {"id": "\(id.uuidString)", "name": "Amina Okello", "role": "Director",
        "created": "2026-09-21T14:13:20.000Z", "modified": "2026-09-21T14:13:20.000Z",
        "deleted": "2026-09-22T14:13:20.000Z"}
        """
    try Data(record.utf8).write(to: file)
    var library = Library(people: try folder.load().people, groups: [])
    #expect(library.allPeople.first?.name == "")
    let changes = library.takeChanges()
    #expect(changes.people.count == 1)
    for person in changes.people { try folder.save(person) }
    let saved = String(decoding: try Data(contentsOf: file), as: UTF8.self)
    #expect(!saved.contains("Amina"))
    #expect(!saved.contains("Director"))
    // Once the clearing is saved, loading again has nothing left to clear.
    var reloaded = Library(people: try folder.load().people, groups: [])
    #expect(reloaded.takeChanges().isEmpty)
    #expect(reloaded.person(id) == nil)
    #expect(reloaded.allPeople.first?.deleted != nil)
}
