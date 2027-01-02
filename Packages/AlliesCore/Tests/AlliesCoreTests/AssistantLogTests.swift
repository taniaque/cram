import Foundation
import Testing
@testable import AlliesCore

private let made = Date(timeIntervalSince1970: 1_790_000_000)
private let later = made.addingTimeInterval(60)

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private func change(
    _ id: UUID = UUID(), person: Person.ID, kind: AssistantChange.Kind
) -> AssistantChange {
    AssistantChange(assistant: "Claude", personID: person, made: made, kind: kind)
}

@Test func changesAreNewestFirstAndOnlyTheNewest500AreKept() {
    var log = AssistantLog()
    let person = UUID()
    var previous: AssistantChange.ID?
    for index in 0..<510 {
        let item = change(person: person, kind: .added)
        log.add(item)
        #expect(log.changes.first?.id == item.id, "Newest first.")
        #expect(log.unseen == min(index + 1, 500))
        if let previous { #expect(log.changes[1].id == previous) }
        previous = item.id
    }
    #expect(log.changes.count == 500)
    #expect(log.unseen == 500)
    let library = Library(people: [Person(id: person, name: "Amina Okello", created: made)])
    #expect(log.isFull(in: library))
}

@Test func markingSeenAndTakingOneBackFreePlaces() {
    var log = AssistantLog()
    let person = UUID()
    for _ in 0..<AssistantLog.limit { log.add(change(person: person, kind: .added)) }
    let library = Library(people: [Person(id: person, name: "Amina Okello", created: made)])
    #expect(log.isFull(in: library))
    let newest = log.changes[0].id
    let oldestUnseen = log.changes[AssistantLog.limit - 1].id
    log.markSeen()
    #expect(log.unseen == 0 && !log.isFull(in: library))
    log.add(change(person: person, kind: .added))
    #expect(log.unseen == 1)
    log.remove(newest)
    #expect(log.unseen == 1, "Only a change among the newest `unseen` was seen.")
    let unseenID = log.changes[0].id
    log.remove(unseenID)
    #expect(log.unseen == 0)
    log.remove(oldestUnseen)
    log.remove(UUID())
    #expect(log.changes.count == AssistantLog.limit - 2)
}

@Test func onlyUnseenChangesThatStillStandFillTheLog() {
    let standingID = UUID(), deletedID = UUID()
    var library = Library(people: [
        Person(id: standingID, name: "Amina Okello", created: made),
        Person(id: deletedID, name: "Jonas Lindqvist", created: made),
    ])
    var log = AssistantLog()
    for _ in 0..<AssistantLog.limit { log.add(change(person: standingID, kind: .added)) }
    log.markSeen()
    for _ in 0..<AssistantLog.limit { log.add(change(person: deletedID, kind: .added)) }
    library.deletePerson(deletedID, now: later)

    #expect(log.unseen == AssistantLog.limit)
    #expect(log.standing(in: library).count == AssistantLog.limit, "The standing changes were already seen.")
    #expect(!log.isFull(in: library))
}

@Test func deletingAnUnseenNoteFreesItsPlace() {
    let id = UUID()
    let entries = (0..<AssistantLog.limit).map { index in
        Interaction(id: UUID(), day: day("2026-12-06"), text: "Note \(index)", kind: .note, created: made)
    }
    var library = Library(people: [Person(id: id, name: "Amina Okello", history: entries, created: made)])
    var log = AssistantLog()
    for entry in entries { log.add(change(person: id, kind: .note(entry.id, followUp: nil))) }
    #expect(log.isFull(in: library))

    library.deleteInteraction(entries[0].id, for: id, now: later)
    #expect(log.unseen == AssistantLog.limit)
    #expect(!log.isFull(in: library))
}

@Test func aChangeStandsOnlyWhileWhatItAddedIsThere() {
    let id = UUID()
    let entry = Interaction(id: UUID(), day: day("2026-12-06"), text: "Coffee", kind: .meal, created: made)
    var amina = Person(id: id, name: "Amina Okello", followUp: day("2027-01-31"), created: made)
    amina.record(entry)
    var library = Library(people: [amina])
    let added = change(person: id, kind: .added)
    let note = change(person: id, kind: .note(entry.id, followUp: nil))
    let missing = change(person: id, kind: .note(UUID(), followUp: nil))
    let followUp = change(person: id, kind: .followUp(.init(before: nil, after: day("2027-01-31"))))
    let moved = change(person: id, kind: .followUp(.init(before: nil, after: day("2027-02-01"))))
    let stranger = change(person: UUID(), kind: .added)
    var log = AssistantLog()
    for item in [added, note, missing, followUp, moved, stranger] { log.add(item) }

    #expect(log.standing(in: library) == [followUp, note, added])
    library.deleteInteraction(entry.id, for: id, now: later)
    #expect(log.standing(in: library) == [followUp, added])
    library.setFollowUp(day("2027-03-01"), for: id, now: later)
    #expect(log.standing(in: library) == [added])
    library.deletePerson(id, now: later)
    #expect(log.standing(in: library).isEmpty)
}

@Test func takingBackAnAddedPersonDeletesThemAsTheOwnerWould() {
    let id = UUID()
    let amina = Person(
        id: id, name: "Amina Okello", emails: ["amina@example.org"],
        history: [Interaction(day: day("2026-12-06"), text: "Coffee", kind: .meal, created: made)],
        created: made
    )
    var library = Library(people: [amina])
    let added = change(person: id, kind: .added)
    library.takeBack(added, now: later)
    #expect(library.person(id) == nil)
    #expect(library.allPeople.first?.name == "")
    #expect(library.allPeople.first?.history.isEmpty == true)
    #expect(library.allPeople.first?.deleted == later)
    // Taking it back twice does nothing more.
    library.takeBack(added, now: later.addingTimeInterval(60))
    #expect(library.allPeople.first?.deleted == later)
}

@Test func takingBackANoteRemovesItFromEveryPageAndPutsTheFollowUpBack() {
    let aminaID = UUID(), jonasID = UUID()
    let entry = Interaction(id: UUID(), day: day("2026-12-06"), text: "Lunch", kind: .meal, created: made)
    var amina = Person(id: aminaID, name: "Amina Okello", followUp: day("2027-01-31"), created: made)
    var jonas = Person(id: jonasID, name: "Jonas Lindqvist", created: made)
    amina.record(entry)
    jonas.record(entry)
    var library = Library(people: [amina, jonas])
    let note = change(
        person: aminaID,
        kind: .note(entry.id, followUp: .init(before: day("2026-12-01"), after: day("2027-01-31")))
    )
    library.takeBack(note, now: later)
    #expect(library.person(aminaID)?.history.isEmpty == true)
    #expect(library.person(jonasID)?.history.isEmpty == true, "The entry stands on the other page too.")
    #expect(library.person(aminaID)?.followUp == day("2026-12-01"))
    #expect(library.person(jonasID)?.followUp == nil)
}

@Test func takingBackANoteAfterTheOwnerSetAnotherFollowUpLeavesTheOwners() {
    let id = UUID()
    let entry = Interaction(id: UUID(), day: day("2026-12-06"), text: "Lunch", kind: .meal, created: made)
    var amina = Person(id: id, name: "Amina Okello", followUp: day("2027-01-31"), created: made)
    amina.record(entry)
    var library = Library(people: [amina])
    let note = change(
        person: id, kind: .note(entry.id, followUp: .init(before: nil, after: day("2027-01-31")))
    )
    // The owner sets a different day after the assistant wrote the note.
    library.setFollowUp(day("2027-04-15"), for: id, now: later)
    library.takeBack(note, now: later.addingTimeInterval(60))
    #expect(library.person(id)?.history.isEmpty == true)
    #expect(library.person(id)?.followUp == day("2027-04-15"))
}

@Test func takingBackAFollowUpOnlyWorksWhileThatDayIsStillSet() {
    let id = UUID()
    var library = Library(people: [Person(id: id, name: "Amina Okello", followUp: day("2027-01-14"), created: made)])
    let followUp = change(person: id, kind: .followUp(.init(before: day("2026-12-01"), after: day("2027-01-14"))))
    library.takeBack(followUp, now: later)
    #expect(library.person(id)?.followUp == day("2026-12-01"))
    // Now the day is not the one the assistant set, so nothing happens.
    library.takeBack(followUp, now: later.addingTimeInterval(60))
    #expect(library.person(id)?.followUp == day("2026-12-01"))
    // A change for somebody deleted does nothing either.
    library.deletePerson(id, now: later)
    library.takeBack(change(person: id, kind: .added), now: later)
    library.takeBack(followUp, now: later)
    #expect(library.person(id) == nil)
}

@Test func aNoteWhoseFollowUpDidNotMoveSaysSo() {
    let id = UUID()
    let entry = Interaction(id: UUID(), day: day("2026-12-06"), text: "Lunch", kind: .meal, created: made)
    var amina = Person(id: id, name: "Amina Okello", followUp: day("2027-03-01"), created: made)
    amina.record(entry)
    var library = Library(people: [amina])
    let note = change(person: id, kind: .note(entry.id, followUp: nil))
    library.takeBack(note, now: later)
    #expect(library.person(id)?.followUp == day("2027-03-01"), "Nothing is put back when nothing moved.")
}

@Test func anOwnerChangedNoteIsNoLongerOfferedToTakeBack() {
    let personID = UUID()
    let entryID = UUID()
    let entry = Interaction(id: entryID, day: day("2026-12-06"), text: "Assistant words", kind: .note, created: made)
    let person = Person(id: personID, name: "Amina Okello", history: [entry], created: made)
    let library = Library(people: [person])
    let added = change(person: personID, kind: .added)
    let note = change(person: personID, kind: .note(entryID, followUp: nil))
    let otherNote = change(person: personID, kind: .note(UUID(), followUp: nil))
    var log = AssistantLog()
    for item in [added, note, otherNote] { log.add(item) }
    #expect(log.unseen == 3)

    log.ownerChanged(entryID)
    #expect(log.standing(in: library) == [added])
    #expect(log.changes == [otherNote, added])
    #expect(log.changes.contains(note) == false)
    #expect(log.changes.contains(added))
    #expect(log.unseen == 2)

    let before = log
    log.ownerChanged(UUID())
    #expect(log == before)
}

@Test func ownerChangedRemovesOnlyUnseenNotesFromTheUnseenCount() {
    let personID = UUID()
    let firstID = UUID(), secondID = UUID()
    var log = AssistantLog()
    log.add(change(person: personID, kind: .note(firstID, followUp: nil)))
    log.markSeen()
    log.add(change(person: personID, kind: .note(secondID, followUp: nil)))
    #expect(log.unseen == 1)
    log.ownerChanged(firstID)
    #expect(log.unseen == 1)
    log.ownerChanged(secondID)
    #expect(log.unseen == 0 && log.changes.isEmpty)
}

@Test func theLogRoundTripsAndHoldsNoWords() throws {
    let id = UUID()
    let entryID = UUID()
    var log = AssistantLog()
    log.add(change(person: id, kind: .added))
    log.add(AssistantChange(
        assistant: "Claude", personID: id, made: made,
        kind: .note(entryID, followUp: .init(before: day("2026-12-01"), after: day("2027-01-31")))
    ))
    log.add(change(person: id, kind: .followUp(.init(before: nil, after: day("2027-02-01")))))
    let data = try RecordCoding.encoder.encode(log)
    let text = String(decoding: data, as: UTF8.self)
    #expect(!text.contains("Lunch") && !text.contains("Coffee"))
    let decoded = try RecordCoding.decoder.decode(AssistantLog.self, from: data)
    #expect(decoded == log)
    #expect(decoded.changes.map(\.id) == log.changes.map(\.id))
}

@Test func anUnreadableChangeIsLeftOutAndTheRestStays() throws {
    let id = UUID()
    var log = AssistantLog()
    log.add(change(person: id, kind: .added))
    log.add(change(person: id, kind: .followUp(.init(before: nil, after: day("2027-02-01")))))
    var object = try JSONSerialization.jsonObject(with: RecordCoding.encoder.encode(log)) as! [String: Any]
    var changes = object["changes"] as! [[String: Any]]
    // One change with a day that does not exist, and one that is not an object at all.
    var broken = changes[0]
    broken["kind"] = ["followUp": ["before": nil, "after": "2027-02-30"]]
    changes[0] = broken
    changes.append(["id": "not a uuid"])
    object["changes"] = changes
    object["unseen"] = 99
    let data = try JSONSerialization.data(withJSONObject: object)
    let decoded = try RecordCoding.decoder.decode(AssistantLog.self, from: data)
    #expect(decoded.changes.count == 1)
    #expect(decoded.changes[0].id == log.changes[1].id)
    #expect(decoded.unseen == 1, "Unseen never counts more than the changes there are.")
}

@Test func anUnreadableLogStillReadsAsEmpty() throws {
    let decoded = try RecordCoding.decoder.decode(
        AssistantLog.self, from: Data(#"{"changes": "none", "unseen": "many"}"#.utf8)
    )
    #expect(decoded.changes.isEmpty && decoded.unseen == 0)
}
