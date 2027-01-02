import Foundation
import Testing
@testable import AlliesCore

private let created = Date(timeIntervalSince1970: 1_700_000_000)
private let later = Date(timeIntervalSince1970: 1_800_000_000)

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

@Test func aBackupBringsBackWhatTheLibraryLost() {
    let amina = Person(id: UUID(), name: "Amina Okello", created: created, modified: created)
    let jonasID = UUID()
    let jonasOld = Person(id: jonasID, name: "Jonas Lindqvist", created: created, modified: created)
    let jonasNew = Person(id: jonasID, name: "Jonas Lindqvist", role: "Partner", created: created, modified: later)
    var library = Library(people: [jonasOld])
    library.restore(Backup(created: later, people: [amina, jonasNew], groups: []), now: later)
    #expect(library.person(amina.id) == amina)
    #expect(library.person(jonasID)?.role == "Partner")
    // A restore keeps the records' own modified dates, so it does not look like a new edit.
    #expect(library.person(amina.id)?.modified == created)
    #expect(library.person(jonasID)?.modified == later)
    #expect(library.takeChanges().people.count == 2)
}

@Test func anIdenticalBackupChangesNothing() {
    let amina = Person(id: UUID(), name: "Amina Okello", created: created, modified: created)
    var library = Library(people: [amina])
    library.restore(Backup(created: later, people: [amina], groups: []), now: later)
    #expect(library.person(amina.id) == amina)
    #expect(library.takeChanges().isEmpty)
}

@Test func anOlderBackupDoesNotOverwriteNewerRecords() {
    let id = UUID()
    let old = Person(id: id, name: "Amina Okello", role: "Director", created: created, modified: created)
    let current = Person(id: id, name: "Amina Okello", role: "Owner", created: created, modified: later)
    var library = Library(people: [current])
    library.restore(Backup(created: created, people: [old], groups: []), now: created)
    #expect(library.person(id)?.role == "Owner")
    #expect(library.person(id)?.modified == later)
    #expect(library.takeChanges().isEmpty)
}

@Test func groupsComeBackToo() {
    let groupID = UUID()
    let friends = PersonGroup(id: groupID, name: "Friends", colour: .teal, modified: created)
    var library = Library()
    library.restore(Backup(created: later, people: [], groups: [friends]), now: later)
    #expect(library.group(groupID) == friends)
    #expect(library.takeChanges().groups.count == 1)
}

private func detailedPerson(
    _ id: UUID, name: String, modified: Date, groupID: UUID? = nil, deleted: Date? = nil
) -> Person {
    Person(
        id: id, name: name, role: "Director", organisation: "Baobab",
        emails: ["amina@example.com"], phones: ["+44 20 7946 0000"], linkedIn: "amina",
        groupID: groupID, tags: ["energy"], followUp: day("2027-01-13"),
        caresAbout: "Trees", promised: "An introduction",
        history: [Interaction(day: day("2026-12-06"), text: "Lunch", kind: .meal, created: created)],
        created: created, modified: modified, deleted: deleted
    )
}

private func detailedGroup(
    _ id: UUID, name: String, modified: Date, deleted: Date? = nil
) -> PersonGroup {
    PersonGroup(id: id, name: name, colour: .teal, order: 2, modified: modified, deleted: deleted)
}

private func expectRecordedChanges(
    before: Library, after: Library, changes: Library.Changes,
    source: SourceLocation = #_sourceLocation
) {
    let peopleBefore = Dictionary(uniqueKeysWithValues: before.allPeople.map { ($0.id, $0) })
    let peopleAfter = Dictionary(uniqueKeysWithValues: after.allPeople.map { ($0.id, $0) })
    let groupsBefore = Dictionary(uniqueKeysWithValues: before.allGroups.map { ($0.id, $0) })
    let groupsAfter = Dictionary(uniqueKeysWithValues: after.allGroups.map { ($0.id, $0) })
    let changedPeople = Set(peopleAfter.filter { peopleBefore[$0.key] != $0.value }.keys)
    let changedGroups = Set(groupsAfter.filter { groupsBefore[$0.key] != $0.value }.keys)
    #expect(Set(changes.people.map(\.id)) == changedPeople, sourceLocation: source)
    #expect(Set(changes.groups.map(\.id)) == changedGroups, sourceLocation: source)
    for person in changes.people { #expect(peopleAfter[person.id] == person, sourceLocation: source) }
    for group in changes.groups { #expect(groupsAfter[group.id] == group, sourceLocation: source) }
}

@Test func restoreFollowsTheDeletionRulesForPeople() {
    let restoreTime = later.addingTimeInterval(100)
    let absent = detailedPerson(UUID(), name: "Absent Amina", modified: created)
    let olderCurrent = detailedPerson(UUID(), name: "Older current", modified: created)
    let newerBackup = detailedPerson(olderCurrent.id, name: "Newer backup", modified: later)
    let newerCurrent = detailedPerson(UUID(), name: "Newer current", modified: later)
    let olderBackup = detailedPerson(newerCurrent.id, name: "Older backup", modified: created)
    let tieCurrent = detailedPerson(UUID(), name: "Tie current", modified: created)
    let tieBackup = detailedPerson(tieCurrent.id, name: "Tie backup", modified: created)
    let deletedCurrent = detailedPerson(UUID(), name: "Deleted current", modified: created, deleted: later)
    let resurrection = detailedPerson(deletedCurrent.id, name: "Restored Amina", modified: created)
    let liveCurrent = detailedPerson(UUID(), name: "Live current", modified: created)
    let deletedBackup = detailedPerson(liveCurrent.id, name: "Deleted backup", modified: later.addingTimeInterval(1_000), deleted: later.addingTimeInterval(1_000))
    let bothDeletedCurrent = detailedPerson(UUID(), name: "", modified: created, deleted: later)
    let bothDeletedBackup = detailedPerson(bothDeletedCurrent.id, name: "Backup tombstone", modified: later.addingTimeInterval(1_000), deleted: later.addingTimeInterval(1_000))
    let deletedOnly = detailedPerson(UUID(), name: "Backup only", modified: created, deleted: later)
    var library = Library(people: [
        olderCurrent, newerCurrent, tieCurrent, deletedCurrent, liveCurrent, bothDeletedCurrent,
    ])
    _ = library.takeChanges()
    let before = library

    let backup = Backup(
        created: created,
        people: [absent, newerBackup, olderBackup, tieBackup, resurrection, deletedBackup, bothDeletedBackup, deletedOnly],
        groups: []
    )
    library.restore(backup, now: restoreTime)

    var expectedResurrection = resurrection
    expectedResurrection.modified = restoreTime
    #expect(library.person(absent.id) == absent)
    #expect(library.person(olderCurrent.id) == newerBackup)
    #expect(library.person(newerCurrent.id) == newerCurrent)
    #expect(library.person(tieCurrent.id) == tieCurrent)
    #expect(library.person(deletedCurrent.id) == expectedResurrection)
    #expect(library.person(liveCurrent.id) == liveCurrent)
    #expect(library.allPeople.first { $0.id == bothDeletedCurrent.id } == before.allPeople.first { $0.id == bothDeletedCurrent.id })
    #expect(library.allPeople.first { $0.id == bothDeletedCurrent.id }?.emails.isEmpty == true)
    #expect(library.person(deletedOnly.id) == nil)
    let deletedOnlyStored = library.allPeople.first { $0.id == deletedOnly.id }
    #expect(deletedOnlyStored?.name == "")
    #expect(deletedOnlyStored?.emails.isEmpty == true)
    #expect(deletedOnlyStored?.history.isEmpty == true)
    expectRecordedChanges(before: before, after: library, changes: library.takeChanges())
}

@Test func restoreFollowsTheDeletionRulesForGroups() {
    let restoreTime = later.addingTimeInterval(100)
    let absent = detailedGroup(UUID(), name: "Absent", modified: created)
    let olderCurrent = detailedGroup(UUID(), name: "Older current", modified: created)
    let newerBackup = detailedGroup(olderCurrent.id, name: "Newer backup", modified: later)
    let newerCurrent = detailedGroup(UUID(), name: "Newer current", modified: later)
    let olderBackup = detailedGroup(newerCurrent.id, name: "Older backup", modified: created)
    let tieCurrent = detailedGroup(UUID(), name: "Tie current", modified: created)
    let tieBackup = detailedGroup(tieCurrent.id, name: "Tie backup", modified: created)
    let deletedCurrent = detailedGroup(UUID(), name: "", modified: created, deleted: later)
    let resurrection = detailedGroup(deletedCurrent.id, name: "Restored", modified: created)
    let liveCurrent = detailedGroup(UUID(), name: "Live current", modified: created)
    let deletedBackup = detailedGroup(liveCurrent.id, name: "", modified: later.addingTimeInterval(1_000), deleted: later.addingTimeInterval(1_000))
    let bothDeletedCurrent = detailedGroup(UUID(), name: "", modified: created, deleted: later)
    let bothDeletedBackup = detailedGroup(bothDeletedCurrent.id, name: "Backup tombstone", modified: later.addingTimeInterval(1_000), deleted: later.addingTimeInterval(1_000))
    let deletedOnly = detailedGroup(UUID(), name: "Backup only", modified: created, deleted: later)
    var library = Library(groups: [
        olderCurrent, newerCurrent, tieCurrent, deletedCurrent, liveCurrent, bothDeletedCurrent,
    ])
    _ = library.takeChanges()
    let before = library

    let backup = Backup(
        created: created,
        people: [],
        groups: [absent, newerBackup, olderBackup, tieBackup, resurrection, deletedBackup, bothDeletedBackup, deletedOnly]
    )
    library.restore(backup, now: restoreTime)

    var expectedResurrection = resurrection
    expectedResurrection.modified = restoreTime
    #expect(library.group(absent.id) == absent)
    #expect(library.group(olderCurrent.id) == newerBackup)
    #expect(library.group(newerCurrent.id) == newerCurrent)
    #expect(library.group(tieCurrent.id) == tieCurrent)
    #expect(library.group(deletedCurrent.id) == expectedResurrection)
    #expect(library.group(liveCurrent.id) == liveCurrent)
    #expect(library.allGroups.first { $0.id == bothDeletedCurrent.id } == before.allGroups.first { $0.id == bothDeletedCurrent.id })
    #expect(library.allGroups.first { $0.id == bothDeletedCurrent.id }?.colour == .slate)
    #expect(library.group(deletedOnly.id) == nil)
    let deletedOnlyStored = library.allGroups.first { $0.id == deletedOnly.id }
    #expect(deletedOnlyStored?.name == "")
    #expect(deletedOnlyStored?.colour == .slate)
    expectRecordedChanges(before: before, after: library, changes: library.takeChanges())
}

@Test func aPersonKeepsItsGroupWhenTheGroupHasJustComeBack() {
    let groupID = UUID()
    let personID = UUID()
    let group = detailedGroup(groupID, name: "Friends", modified: created)
    let member = detailedPerson(personID, name: "Amina Okello", modified: created, groupID: groupID)
    var library = Library(
        people: [detailedPerson(personID, name: "", modified: created, deleted: later)],
        groups: [detailedGroup(groupID, name: "", modified: created, deleted: later)]
    )
    _ = library.takeChanges()

    library.restore(Backup(created: created, people: [member], groups: [group]), now: later)

    #expect(library.group(groupID)?.name == "Friends")
    #expect(library.person(personID)?.groupID == groupID)
    #expect(library.person(personID)?.name == "Amina Okello")
}

@Test func aRestoredPersonHasNoGroupWhenTheGroupStaysDeleted() {
    let groupID = UUID()
    let member = detailedPerson(UUID(), name: "Amina Okello", modified: created, groupID: groupID)
    let deletedGroup = detailedGroup(groupID, name: "Old friends", modified: later, deleted: later)
    var library = Library()

    library.restore(Backup(created: created, people: [member], groups: [deletedGroup]), now: later)

    #expect(library.person(member.id)?.groupID == nil)
    #expect(library.group(groupID) == nil)
    #expect(library.allGroups.first?.name == "")
}

@Test func restoringTheSameBackupTwiceChangesNothingTheSecondTime() {
    let groupID = UUID()
    let group = detailedGroup(groupID, name: "Friends", modified: created)
    let member = detailedPerson(UUID(), name: "Amina Okello", modified: created, groupID: groupID)
    let deleted = detailedPerson(UUID(), name: "", modified: created, deleted: later)
    let backup = Backup(created: created, people: [member, deleted], groups: [group])
    var library = Library(
        people: [detailedPerson(member.id, name: "", modified: created, deleted: later)],
        groups: [detailedGroup(groupID, name: "", modified: created, deleted: later)]
    )
    library.restore(backup, now: later)
    _ = library.takeChanges()
    let once = library

    library.restore(backup, now: later.addingTimeInterval(100))

    #expect(library == once)
    #expect(library.takeChanges().isEmpty)
}

@Test func oneUndoTakesTheWholeRestoreBackAndRedoBringsItAgain() {
    let groupID = UUID()
    let group = detailedGroup(groupID, name: "Friends", modified: created)
    let member = detailedPerson(UUID(), name: "Amina Okello", modified: created, groupID: groupID)
    let before = Library(people: [], groups: [])
    var library = before
    library.restore(Backup(created: created, people: [member], groups: [group]), now: later)
    let restored = library
    _ = library.takeChanges()

    library.change(to: before, now: later)
    #expect(library.people.isEmpty)
    #expect(library.groups.isEmpty)
    expectRecordedChanges(before: restored, after: library, changes: library.takeChanges())

    library.change(to: restored, now: later.addingTimeInterval(100))
    #expect(library.person(member.id)?.name == "Amina Okello")
    #expect(library.group(groupID)?.name == "Friends")
    expectRecordedChanges(before: before, after: library, changes: library.takeChanges())
}
