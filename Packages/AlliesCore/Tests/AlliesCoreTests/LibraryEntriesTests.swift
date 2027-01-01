import Foundation
import Testing
@testable import AlliesCore

private let created = Date(timeIntervalSince1970: 1_790_000_000)
private let later = created.addingTimeInterval(60)

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private func person(_ id: UUID = UUID(), name: String = "Amina Okello", followUp: CalendarDay? = nil) -> Person {
    Person(id: id, name: name, followUp: followUp, created: created, modified: created)
}

@Test func aNoteAsTypedGetsItsTypeAndFollowUpFromTheWords() {
    let id = UUID()
    var library = Library(people: [person(id)])
    let today = day("2026-12-30")
    library.log(note: "Coffee with Amina, follow up in 2 weeks", for: id, today: today, now: later)
    let entry = library.person(id)?.history.first
    #expect(entry?.text == "Coffee with Amina, follow up in 2 weeks")
    #expect(entry?.kind == .meal)
    #expect(entry?.kindIsChosen == false)
    #expect(entry?.day == today)
    #expect(library.person(id)?.followUp == day("2027-01-13"))
    #expect(library.person(id)?.modified == later)
}

@Test func aChosenTypeStaysChosenWhileTheWordsStillSetTheFollowUp() {
    let id = UUID()
    var library = Library(people: [person(id)])
    library.log(note: "Lunch, follow up tomorrow", for: id, today: day("2026-12-30"), kind: .call, now: later)
    let entry = library.person(id)?.history.first
    #expect(entry?.kind == .call)
    #expect(entry?.kindIsChosen == true)
    #expect(library.person(id)?.followUp == day("2026-12-31"))
}

@Test func aNoteWithoutFollowUpWordsKeepsAnExistingFutureFollowUp() {
    let id = UUID()
    var library = Library(people: [person(id, followUp: day("2027-03-01"))])
    library.log(note: "Called about the board seat", for: id, today: day("2027-01-01"), now: later)
    #expect(library.person(id)?.history.first?.kind == .call)
    #expect(library.person(id)?.followUp == day("2027-03-01"))
}

@Test func aBlankNoteChangesNothingIncludingWindowsLineEndings() {
    let id = UUID()
    var library = Library(people: [person(id, followUp: day("2027-03-01"))])
    library.log(note: " \r\n\t ", for: id, today: day("2027-01-01"), now: later)
    #expect(library.person(id)?.history.isEmpty == true)
    #expect(library.person(id)?.followUp == day("2027-03-01"))
    #expect(library.takeChanges().isEmpty)
}

@Test func aNoteForAnUnknownPersonChangesNothing() {
    var library = Library()
    library.log(note: "Coffee", for: UUID(), today: day("2027-01-01"), now: later)
    #expect(library.takeChanges().isEmpty)
}

@Test func anIgnoredFollowUpBehavesExactlyLikeNoFollowUpWords() {
    let id = UUID()
    var library = Library(people: [person(id, followUp: day("2027-03-01"))])
    library.log(
        note: "Lunch, follow up tomorrow\r\n", for: id, today: day("2027-01-01"),
        ignoreFollowUp: true, now: later
    )
    #expect(library.person(id)?.history.first?.text == "Lunch, follow up tomorrow")
    #expect(library.person(id)?.history.first?.kind == .meal)
    #expect(library.person(id)?.history.first?.kindIsChosen == false)
    #expect(library.person(id)?.followUp == day("2027-03-01"))
}

@Test func ignoringAFollowUpStillRollsAnExpiredOneLikeAnyOtherNote() {
    let id = UUID()
    var library = Library(people: [person(id, followUp: day("2026-12-01"))])
    library.log(
        note: "Tea, follow up tomorrow", for: id, today: day("2027-01-01"),
        kind: .call, ignoreFollowUp: true, now: later
    )
    #expect(library.person(id)?.history.first?.kind == .call)
    #expect(library.person(id)?.history.first?.kindIsChosen == true)
    #expect(library.person(id)?.followUp == day("2027-02-01"))
}

@Test func aBlankNoteWithAnIgnoredFollowUpChangesNothing() {
    let id = UUID()
    var library = Library(people: [person(id, followUp: day("2027-03-01"))])
    library.log(note: " \r\n ", for: id, today: day("2027-01-01"), ignoreFollowUp: true, now: later)
    #expect(library.person(id)?.history.isEmpty == true)
    #expect(library.person(id)?.followUp == day("2027-03-01"))
    #expect(library.takeChanges().isEmpty)
}

@Test func preparingAnEditedEntryTrimsTheTextAndRefusesEmptyText() {
    let entry = Interaction(day: day("2027-01-01"), text: "  Lunch\r\n ", kind: .note, created: created)
    #expect(entry.preparedForSave()?.text == "Lunch")
    let blank = Interaction(day: day("2027-01-01"), text: " \r\n\t ", kind: .note, created: created)
    #expect(blank.preparedForSave() == nil)
    let empty = Interaction(day: day("2027-01-01"), text: "", kind: .note, created: created)
    #expect(empty.preparedForSave() == nil)
}

@Test func preparingAnEditedEntryDetectsTheTypeAgainUnlessItWasChosen() {
    let detected = Interaction(day: day("2027-01-01"), text: "Lunch at Nobu", kind: .note, created: created)
    #expect(detected.preparedForSave()?.kind == .meal)
    #expect(detected.preparedForSave()?.kindIsChosen == false)
    #expect(detected.preparedForSave(replacing: detected)?.kind == detected.kind, "A new date alone keeps the type")
    // A type the owner corrected survives any later edit of the words.
    let chosen = Interaction(day: day("2027-01-01"), text: "Lunch at Nobu", kind: .call, kindIsChosen: true, created: created)
    #expect(chosen.preparedForSave()?.kind == .call)
    // Odd text survives untouched.
    let odd = Interaction(day: day("2027-01-01"), text: "🍜 with Fatima\nمرحبا", kind: .note, created: created)
    #expect(odd.preparedForSave()?.text == "🍜 with Fatima\nمرحبا")
}

@Test func correctingTheTypeMarksItChosen() {
    let id = UUID()
    let entry = Interaction(day: day("2027-01-01"), text: "Coffee", kind: .note, created: created)
    var amina = person(id)
    amina.record(entry)
    var library = Library(people: [amina])
    library.setKind(.meal, interaction: entry.id, for: id, now: later)
    let saved = library.person(id)?.history.first
    #expect(saved?.kind == .meal)
    #expect(saved?.kindIsChosen == true)
    #expect(saved?.text == "Coffee")
    #expect(library.person(id)?.modified == later)
}

@Test func correctingAnUnknownEntryOrPersonChangesNothing() {
    let id = UUID()
    let entry = Interaction(day: day("2027-01-01"), text: "Coffee", kind: .note, created: created)
    var amina = person(id)
    amina.record(entry)
    var library = Library(people: [amina])
    library.setKind(.meal, interaction: UUID(), for: id, now: later)
    library.setKind(.meal, interaction: entry.id, for: UUID(), now: later)
    #expect(library.person(id) == amina)
    #expect(library.takeChanges().isEmpty)
}

@Test func savingAnEditedEntryReplacesOnlyThatEntry() {
    let id = UUID()
    let first = Interaction(day: day("2027-01-01"), text: "Coffee", kind: .meal, created: created)
    let second = Interaction(day: day("2027-01-02"), text: "Call", kind: .call, created: created)
    var amina = person(id)
    amina.record(first)
    amina.record(second)
    var library = Library(people: [amina])
    var edited = first
    edited.text = "Coffee and cake"
    library.save(edited, for: id, now: later)
    #expect(library.person(id)?.history.count == 2)
    #expect(library.person(id)?.history.first(where: { $0.id == first.id })?.text == "Coffee and cake")
    #expect(library.person(id)?.history.first(where: { $0.id == second.id })?.text == "Call")
}

@Test func savingAnEntryThatIsNotThereChangesNothing() {
    let id = UUID()
    let entry = Interaction(day: day("2027-01-01"), text: "Coffee", kind: .meal, created: created)
    var amina = person(id)
    amina.record(entry)
    var library = Library(people: [amina])
    let stranger = Interaction(day: day("2027-01-01"), text: "Tea", kind: .meal, created: created)
    library.save(stranger, for: id, now: later)
    library.save(stranger, for: UUID(), now: later)
    #expect(library.person(id) == amina)
    #expect(library.takeChanges().isEmpty)
}

@Test func deletingAnEntryRemovesOnlyThatEntry() {
    let id = UUID()
    let first = Interaction(day: day("2027-01-01"), text: "Coffee", kind: .meal, created: created)
    let second = Interaction(day: day("2027-01-02"), text: "Call", kind: .call, created: created)
    var amina = person(id)
    amina.record(first)
    amina.record(second)
    var library = Library(people: [amina])
    library.deleteInteraction(first.id, for: id, now: later)
    #expect(library.person(id)?.history.map(\.text) == ["Call"])
    // Deleting the same entry again, or an unknown one, changes nothing.
    library.deleteInteraction(first.id, for: id, now: later)
    library.deleteInteraction(UUID(), for: UUID(), now: later)
    #expect(library.person(id)?.history.map(\.text) == ["Call"])
}
