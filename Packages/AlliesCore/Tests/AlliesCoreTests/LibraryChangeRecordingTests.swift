import Foundation
import Testing
@testable import AlliesCore

private let created = Date(timeIntervalSince1970: 1_790_000_000)
private let now = created.addingTimeInterval(60)

private func person(_ id: UUID = UUID(), name: String = "Amina Okello") -> Person {
    Person(id: id, name: name, created: created, modified: created)
}

private func group(_ id: UUID = UUID(), name: String = "Friends") -> PersonGroup {
    PersonGroup(id: id, name: name, colour: .teal, modified: created)
}

private func expectEveryChangedRecordIsRecorded(
    _ operation: String, before: Library, after: Library, changes: Library.Changes
) {
    let peopleBefore = Dictionary(uniqueKeysWithValues: before.allPeople.map { ($0.id, $0) })
    let peopleAfter = Dictionary(uniqueKeysWithValues: after.allPeople.map { ($0.id, $0) })
    let groupsBefore = Dictionary(uniqueKeysWithValues: before.allGroups.map { ($0.id, $0) })
    let groupsAfter = Dictionary(uniqueKeysWithValues: after.allGroups.map { ($0.id, $0) })
    let changedPeople = Set(peopleAfter.filter { peopleBefore[$0.key] != $0.value }.keys)
    let changedGroups = Set(groupsAfter.filter { groupsBefore[$0.key] != $0.value }.keys)
    #expect(Set(changes.people.map(\.id)) == changedPeople, "\(operation): changed people")
    #expect(Set(changes.groups.map(\.id)) == changedGroups, "\(operation): changed groups")
    for changed in changes.people { #expect(peopleAfter[changed.id] == changed, "\(operation): person contents") }
    for changed in changes.groups { #expect(groupsAfter[changed.id] == changed, "\(operation): group contents") }
}

@Test func everyLibraryMutationRecordsEveryRecordItChanges() {
    let today = CalendarDay(year: 2026, month: 12, day: 30)!

    do {
        var library = Library()
        let before = library
        library.put(person(), now: now)
        expectEveryChangedRecordIsRecorded("put person", before: before, after: library, changes: library.takeChanges())
    }

    do {
        var library = Library()
        let before = library
        library.put(group(), now: now)
        expectEveryChangedRecordIsRecorded("put group", before: before, after: library, changes: library.takeChanges())
    }

    do {
        var library = Library(people: [person()])
        _ = library.takeChanges()
        let before = library
        library.deletePerson(library.people[0].id, now: now)
        expectEveryChangedRecordIsRecorded("delete person", before: before, after: library, changes: library.takeChanges())
    }

    do {
        let friends = group()
        var first = person()
        first.groupID = friends.id
        var second = person()
        second.groupID = friends.id
        var library = Library(people: [first, second], groups: [friends])
        _ = library.takeChanges()
        let before = library
        library.deleteGroup(friends.id, now: now)
        expectEveryChangedRecordIsRecorded("delete group", before: before, after: library, changes: library.takeChanges())
    }

    do {
        let ids = [UUID(), UUID(), UUID()]
        var library = Library(groups: ids.enumerated().map { index, id in
            PersonGroup(id: id, name: "Group \(index)", colour: .blue, order: index, modified: created)
        })
        _ = library.takeChanges()
        let before = library
        library.moveGroups([ids[2], ids[0], ids[1]], now: now)
        expectEveryChangedRecordIsRecorded("move groups", before: before, after: library, changes: library.takeChanges())
    }

    do {
        var library = Library(people: [person()])
        _ = library.takeChanges()
        let before = library
        library.gotInTouch(library.people[0].id, today: today, now: now)
        expectEveryChangedRecordIsRecorded("got in touch", before: before, after: library, changes: library.takeChanges())
    }

    do {
        var library = Library(people: [person()])
        _ = library.takeChanges()
        let before = library
        library.log("Lunch", for: library.people[0].id, today: today, followUp: nil, kind: .meal, now: now)
        expectEveryChangedRecordIsRecorded("log", before: before, after: library, changes: library.takeChanges())
    }

    do {
        var library = Library(people: [person()])
        _ = library.takeChanges()
        let before = library
        library.setFollowUp(today, for: library.people[0].id, now: now)
        expectEveryChangedRecordIsRecorded("set follow-up", before: before, after: library, changes: library.takeChanges())
    }

    do {
        let removed = person()
        let kept = person(name: "Kept")
        let before = Library(people: [removed, kept], groups: [group()])
        var target = before
        target.deletePerson(removed.id, now: now)
        target.deleteGroup(before.groups[0].id, now: now)
        target.put(person(name: "Added"), now: now)
        target.put(group(name: "Added group"), now: now)
        var library = before
        library.change(to: target, now: now)
        expectEveryChangedRecordIsRecorded("change", before: before, after: library, changes: library.takeChanges())
    }

    do {
        let deleted = person()
        var gone = deleted
        gone.modified = now
        gone.deleted = now
        let before = Library(people: [gone], groups: [])
        let backup = Backup(created: created, people: [deleted, person(name: "Added")], groups: [group()])
        var library = before
        _ = library.takeChanges()
        library.restore(backup, now: backup.created)
        expectEveryChangedRecordIsRecorded("restore", before: before, after: library, changes: library.takeChanges())
    }

    do {
        let original = person()
        let before = Library(people: [original])
        let plan = ImportPlan(candidates: [
            ImportCandidate(name: original.name, emails: ["amina@example.com"]),
            ImportCandidate(name: "Jonas Lindqvist"),
        ], existing: before.people)
        var library = before
        _ = library.apply(plan, decisions: [:], group: UUID(), now: now)
        expectEveryChangedRecordIsRecorded("import", before: before, after: library, changes: library.takeChanges())
    }

    do {
        var library = Library(people: [person()])
        _ = library.takeChanges()
        let before = library
        library.log(note: "Coffee, follow up tomorrow", for: library.people[0].id, today: today, now: now)
        expectEveryChangedRecordIsRecorded("log note", before: before, after: library, changes: library.takeChanges())
    }

    do {
        let entry = Interaction(day: today, text: "Coffee", kind: .note, created: created)
        var original = person()
        original.record(entry)
        var library = Library(people: [original])
        _ = library.takeChanges()
        let before = library
        library.setKind(.meal, interaction: entry.id, for: original.id, now: now)
        expectEveryChangedRecordIsRecorded("set kind", before: before, after: library, changes: library.takeChanges())
    }

    do {
        let entry = Interaction(day: today, text: "Coffee", kind: .note, created: created)
        var original = person()
        original.record(entry)
        var library = Library(people: [original])
        _ = library.takeChanges()
        let before = library
        var edited = entry
        edited.text = "Coffee and cake"
        library.save(edited, for: original.id, now: now)
        expectEveryChangedRecordIsRecorded("save entry", before: before, after: library, changes: library.takeChanges())
    }

    do {
        let entry = Interaction(day: today, text: "Coffee", kind: .note, created: created)
        var original = person()
        original.record(entry)
        var library = Library(people: [original])
        _ = library.takeChanges()
        let before = library
        library.deleteInteraction(entry.id, for: original.id, now: now)
        expectEveryChangedRecordIsRecorded("delete entry", before: before, after: library, changes: library.takeChanges())
    }

    do {
        let firstID = UUID(), secondID = UUID(), memberID = UUID(), reverseID = UUID()
        var first = person(firstID)
        first.family = [FamilyMember(
            id: memberID, relation: .partner, personID: secondID, name: "Jonas Lindqvist"
        )]
        var second = person(secondID, name: "Jonas Lindqvist")
        second.family = [FamilyMember(
            id: reverseID, relation: .partner, personID: firstID, name: "Amina Okello"
        )]
        var library = Library(people: [first, second])
        _ = library.takeChanges()
        let before = library
        library.removeFamilyMember(memberID, owner: firstID, now: now)
        #expect(library.person(firstID)?.family.isEmpty == true)
        #expect(library.person(secondID)?.family.isEmpty == true)
        expectEveryChangedRecordIsRecorded(
            "remove family link", before: before, after: library, changes: library.takeChanges()
        )

        library.change(to: before, now: now)
        #expect(library.person(firstID)?.family.first?.id == memberID)
        #expect(library.person(secondID)?.family.first?.id == reverseID)
    }

    do {
        var library = Library(people: [person()], groups: [group()])
        _ = library.takeChanges()
        let before = library
        let changes = library.takeChanges()
        #expect(changes.isEmpty, "take changes with nothing pending")
        expectEveryChangedRecordIsRecorded("take changes", before: before, after: library, changes: changes)
    }
}
