import Foundation
import Testing
@testable import CramCore

private let created = Date(timeIntervalSince1970: 1_700_000_000)
private let later = Date(timeIntervalSince1970: 1_800_000_000)

@Test func aBackupBringsBackWhatTheLibraryLost() {
    let amina = Person(id: UUID(), name: "Amina Okello", created: created, modified: created)
    let jonasID = UUID()
    let jonasOld = Person(id: jonasID, name: "Jonas Lindqvist", created: created, modified: created)
    let jonasNew = Person(id: jonasID, name: "Jonas Lindqvist", role: "Partner", created: created, modified: later)
    var library = Library(people: [jonasOld])
    library.restore(Backup(created: later, people: [amina, jonasNew], groups: []))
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
    library.restore(Backup(created: later, people: [amina], groups: []))
    #expect(library.person(amina.id) == amina)
    #expect(library.takeChanges().isEmpty)
}

@Test func anOlderBackupDoesNotOverwriteNewerRecords() {
    let id = UUID()
    let old = Person(id: id, name: "Amina Okello", role: "Director", created: created, modified: created)
    let current = Person(id: id, name: "Amina Okello", role: "Owner", created: created, modified: later)
    var library = Library(people: [current])
    library.restore(Backup(created: created, people: [old], groups: []))
    #expect(library.person(id)?.role == "Owner")
    #expect(library.person(id)?.modified == later)
    #expect(library.takeChanges().isEmpty)
}

@Test func groupsComeBackToo() {
    let groupID = UUID()
    let friends = PersonGroup(id: groupID, name: "Friends", colour: .teal, modified: created)
    var library = Library()
    library.restore(Backup(created: later, people: [], groups: [friends]))
    #expect(library.group(groupID) == friends)
    #expect(library.takeChanges().groups.count == 1)
}
