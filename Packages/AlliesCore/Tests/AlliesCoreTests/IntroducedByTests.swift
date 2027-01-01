import Foundation
import Testing
@testable import AlliesCore

private let fixed = Date(timeIntervalSince1970: 1_790_000_000)
private func fixedDay(_ text: String) -> CalendarDay { CalendarDay(text)! }

private func finderFixture() -> (page: Person, jonas: Person, mei: Person) {
    let page = Person(name: "Amina Okello", created: fixed)
    let jonas = Person(name: "Jonas Lindqvist", created: fixed)
    let mei = Person(name: "Mei Tanaka", created: fixed)
    return (page, jonas, mei)
}

/// "J>A": Jonas introduced the owner to Amina. All of these stand on Amina's page.
private let notes: [(String, String)] = [
    ("Jonas introduced us", "J>A"), ("Lunch. Jonas introduced us", "J>A"), ("Yesterday Jonas introduced us", "J>A"),
    ("Jonas Lindqvist has introduced me to her", "J>A"), ("Jonas put us in touch", "J>A"),
    ("Jonas connected us over email", "J>A"), ("Jonas introduced us to Amina", "J>A"),
    ("Jonas made the introduction", "J>A"), ("Jonas made an intro", "J>A"), ("Lunch, Jonas introduced her to me", "J>A"),
    ("Introduced by Jonas over email.", "J>A"), ("Was introduced to me by Jonas", "J>A"),
    ("Met through Jonas at the fair", "J>A"), ("We met via Jonas", "J>A"), ("Intro from Jonas", "J>A"),
    ("Introduced me to Mei", "A>M"), ("Coffee. She put me in touch with Mei", "A>M"),
    ("Connected us with Mei Tanaka", "A>M"), ("Lunch, then introduced me to Mei", "A>M"),
    ("Lunch and introduced me to Mei", "A>M"), ("Amina introduced me to Mei and Rafael", "A>M A>R"),
    ("Introduced me to Mei, Rafael", "A>M A>R"), ("Jonas introduced me to Mei", "J>M"),
    // Not an introduction of the owner, not yet, or by somebody who is not in Allies.
    ("Jonas introduced her", ""), ("Jonas will introduce us", ""), ("Jonas did not introduce us", ""),
    ("Jonas has not introduced us", ""), ("Will be introduced by Jonas", ""), ("She has not been introduced by Jonas", ""),
    ("Jonas introduced Amina to Mei", ""), ("Jonas was introduced to Mei", ""), ("Introduced by Jonas to Mei", ""),
    ("Jonas made an intro to Mei", ""), ("I introduced her to Mei", ""), ("Introduced her to Mei", ""),
    ("Peter introduced us", ""), ("Peter introduced me to Mei", ""), ("Peter Lindqvist introduced us", ""),
    ("Peter, who introduced me to Mei", ""), ("My friend introduced me to Mei", ""), ("Introduced me to Peter", ""),
    ("Introduced me to her work", ""), ("Met Jonas at the fair", ""), ("Met via LinkedIn", ""),
    ("Put the deck together with Jonas", ""), ("", ""), ("🍜", ""),
]

@Test(arguments: notes) func aNoteTellsWhoIntroducedTheOwner(note: String, expected: String) {
    let (page, jonas, mei) = finderFixture()
    let people = [page, jonas, mei, Person(name: "Rafael Costa", created: fixed)]
    let found = IntroductionFinder.introducers(in: note, on: page, people: people)
    #expect(found.map { "\($0.introducer.name.prefix(1))>\($0.newcomer.name.prefix(1))" }.joined(separator: " ") == expected)
    // Never the same words for an introduction the owner made.
    #expect(found.isEmpty || IntroductionFinder.find(in: note, on: page, people: people).isEmpty)
}

@Test func onlyOneLivingContactWhoIsNotYetMetThroughSomebodyCounts() {
    let (page, jonas, mei) = finderFixture()
    let another = Person(name: "Jonas Åström", created: fixed)
    var met = mei
    met.metThrough = PersonLink(personID: jonas.id, name: jonas.name)
    let gone = Person(name: "Gone", created: fixed, deleted: fixed)
    func found(_ note: String, _ people: [Person]) -> Int {
        IntroductionFinder.introducers(in: note, on: page, people: people).count
    }
    #expect(found("Introduced by Jonas", [page, jonas]) == 1)
    #expect(found("Introduced by Jonas", [page, jonas, another]) == 0)
    #expect(found("Introduced by Jonas Åström", [page, jonas, another]) == 1)
    #expect(found("Introduced me to Mei", [page, jonas, mei]) == 1)
    #expect(found("Introduced me to Mei", [page, jonas, met]) == 0)
    #expect(found("Met through Gone", [page, gone]) == 0)
    #expect(found("Jonas introduced us. Jonas introduced us", [page, jonas]) == 1)
}

@Test func keepingMetThroughAndItsNoteUndoesTogether() {
    let (page, jonas, mei) = finderFixture()
    var library = Library(people: [page, jonas, mei])
    let before = library
    let today = fixedDay("2027-01-02")
    let found = IntroductionFinder.introducers(in: "Jonas introduced us", on: page, people: [page, jonas, mei])
    library.log(note: "Jonas introduced us", for: page.id, today: today, metThrough: found, now: fixed)
    #expect(library.person(page.id)?.metThrough == PersonLink(personID: jonas.id, name: jonas.name))
    #expect(library.person(page.id)?.history.count == 1)
    let changed = library.takeChanges()
    #expect(changed.people.map(\.id) == [page.id])

    library.change(to: before, now: fixed.addingTimeInterval(1))
    #expect(library.person(page.id)?.metThrough == nil)
    #expect(library.person(page.id)?.history.isEmpty == true)
}

@Test func keepingMetThroughLeavesExistingLinksAndUnknownPeopleAlone() {
    let (page, jonas, mei) = finderFixture()
    var existing = mei
    existing.metThrough = PersonLink(name: "Somebody else")
    let deleted = Person(name: "Gone", created: fixed, deleted: fixed)
    var library = Library(people: [page, jonas, existing, deleted])
    library.log(note: "Jonas introduced us", for: page.id, today: fixedDay("2027-01-02"),
                metThrough: [
                    IntroducedBy(introducer: jonas, newcomer: mei),
                    IntroducedBy(introducer: deleted, newcomer: page),
                    IntroducedBy(introducer: jonas, newcomer: Person(name: "Unknown")),
                ], now: fixed)
    #expect(library.person(mei.id)?.metThrough == PersonLink(name: "Somebody else"))
    #expect(library.person(page.id)?.metThrough == nil)
}

@Test func introductionRecordsReadBothSourcesWithStableNamesAndIds() {
    let (page, jonas, mei) = finderFixture()
    let dan = Person(name: "Dan Deleted", created: fixed)
    var newcomer = mei
    newcomer.metThrough = PersonLink(personID: jonas.id, name: jonas.name)
    var library = Library(people: [page, jonas, newcomer, dan])
    library.log(note: "Coffee, \"nice\"", for: page.id, today: fixedDay("2027-01-03"),
                introduced: [mei.id, dan.id], now: fixed)
    library.log(note: "Older note", for: mei.id, today: fixedDay("2026-12-01"), now: fixed)
    var renamed = library.person(mei.id)!
    renamed.name = "Mei Chen"
    library.put(renamed, now: fixed)
    library.deletePerson(jonas.id, now: fixed)
    library.deletePerson(dan.id, now: fixed)

    let records = Introductions.all(library.allPeople)
    #expect(Introductions.all(library.allPeople) == records)
    #expect(records.count == 3)
    let through = records.first { $0.introducer?.personID == jonas.id }!
    #expect(through.person.name == "Mei Chen")
    #expect(through.to == nil && through.day == fixedDay("2026-12-01") && through.note == "")
    #expect(through.introducer?.name == "Jonas Lindqvist")
    let together = records.filter { $0.introducer == nil }
    #expect(together.count == 2)
    #expect(together.allSatisfy { $0.day == fixedDay("2027-01-03") && $0.note == "Coffee, \"nice\"" })
    #expect(together.contains { $0.person.name == "Amina Okello" && $0.to?.name == "Mei Chen" })
    #expect(together.contains { $0.person.name == "Amina Okello" && $0.to?.name == "Dan Deleted" })
    #expect(records.first?.day == fixedDay("2027-01-03"))
    #expect(Set(records.map(\.id)).count == records.count)
}

@Test func anEntryWithThreePeopleUsesThePageWithMostLinksAndOneWithoutADaySortsLast() {
    let (page, jonas, mei) = finderFixture()
    let noDay = Person(name: "No History", metThrough: PersonLink(name: "Old friend"), created: fixed)
    let records = Introductions.all([page, jonas, mei, noDay])
    #expect(records.count == 1)
    #expect(records[0].person.name == "No History")
    #expect(records[0].day == nil && records[0].note == "")

    var library = Library(people: [page, jonas, mei])
    library.log(note: "Three of us", for: page.id, today: fixedDay("2027-02-01"),
                introduced: [jonas.id, mei.id], now: fixed)
    let together = Introductions.all(library.people)
    #expect(together.count == 2)
    #expect(together.allSatisfy { $0.person.name == "Amina Okello" })
    #expect(together.allSatisfy { $0.to?.name != "Amina Okello" })
}

@Test func aPairStaysWhenThePageWithTheNoteIsDeleted() {
    let (page, jonas, mei) = finderFixture()
    var library = Library(people: [page, jonas, mei])
    library.log(note: "Dinner for three", for: page.id, today: fixedDay("2027-02-01"),
                introduced: [jonas.id, mei.id], now: fixed)
    let before = Introductions.all(library.people)
    library.deletePerson(page.id, now: fixed)
    let after = Introductions.all(library.allPeople)
    #expect(after.count == 2)
    #expect(Set(after.map(\.id)) == Set(before.map(\.id)))
    #expect(Set(after.map { $0.person.personID }) == [jonas.id, mei.id])
    #expect(after.allSatisfy { $0.to?.personID == page.id })
}

@Test func aNameAbsentFromTheNoteChoosesThePage() throws {
    let amina = Person(name: "Amina Okello", created: fixed)
    let rafael = Person(name: "Rafael Costa", created: fixed)
    var library = Library(people: [amina, rafael])
    library.log(note: "Introduced her to Rafael over coffee", for: amina.id,
                today: fixedDay("2027-02-01"), introduced: [rafael.id], now: fixed)
    let record = try #require(Introductions.all(library.people).first)
    #expect(record.person.personID == amina.id)
    #expect(record.to?.personID == rafael.id)
}

@Test(arguments: [
    ("Jonas Lindqvist", "Mei Tanaka"),
    ("Mei Lindqvist", "Jonas Tanaka")
]) func theNoteChoosesThePageForAPairRegardlessOfAlphabet(pageName: String, otherName: String) throws {
    let page = Person(name: pageName, created: fixed)
    let other = Person(name: otherName, created: fixed)
    let note = pageName.hasPrefix("Jonas")
        ? "Introduced Jonas to Mei" : "Introduced Mei to Jonas"
    var library = Library(people: [page, other])
    library.log(note: note, for: page.id, today: fixedDay("2027-02-01"),
                introduced: [other.id], now: fixed)
    let record = try #require(Introductions.all(library.people).first)
    #expect(record.person.personID == page.id)
    #expect(record.to?.personID == other.id)
}

@Test func theEarlierFirstNameInTheNoteChoosesItsPage() throws {
    let amina = Person(name: "Amina Okello", created: fixed)
    let jonas = Person(name: "Jonas Lindqvist", created: fixed)
    let first = Interaction(id: UUID(), day: fixedDay("2027-02-01"), text: "Introduced Jonas to Mei",
                            kind: .note, created: fixed,
                            introduced: [PersonLink(personID: jonas.id, name: jonas.name)])
    var second = first
    second.introduced = [PersonLink(personID: amina.id, name: amina.name)]
    var onAmina = amina
    var onJonas = jonas
    onAmina.record(first)
    onJonas.record(second)
    let record = try #require(Introductions.all([onAmina, onJonas]).first)
    #expect(record.person.personID == amina.id)
    #expect(record.to?.personID == jonas.id)
}

@Test(arguments: ["Jean-Pierre Moreau", "D’Angelo Russo", "D'Angelo Russo", "Anne‑Marie Berg"])
func aFirstNameOfSeveralPartsIsFoundInTheNote(name: String) throws {
    let mei = Person(name: "Mei Tanaka", created: fixed)
    let other = Person(name: name, created: fixed)
    var library = Library(people: [mei, other])
    library.log(note: "Introduced Mei to \(other.firstName)", for: mei.id, today: fixedDay("2027-02-01"),
                introduced: [other.id], now: fixed)
    let record = try #require(Introductions.all(library.people).first)
    #expect(record.person.personID == mei.id)
    #expect(record.to?.personID == other.id)
}

@Test(arguments: ["Introduced Mei's friend to Jonas", "Introduced “Mei” to 'Jonas'", "Introduced Mei’s – to Jonas."])
func aNameIsFoundNextToOtherSigns(note: String) throws {
    let mei = Person(name: "Mei Tanaka", created: fixed)
    let jonas = Person(name: "Jonas Brandt", created: fixed)
    var library = Library(people: [mei, jonas])
    library.log(note: note, for: mei.id, today: fixedDay("2027-02-01"), introduced: [jonas.id], now: fixed)
    let record = try #require(Introductions.all(library.people).first)
    #expect(record.person.personID == mei.id)
}

@Test func halfOfAFirstNameIsNotThatName() throws {
    let marie = Person(name: "Marie Berg", created: fixed)
    let jean = Person(name: "Jean-Marie Moreau", created: fixed)
    var library = Library(people: [marie, jean])
    library.log(note: "Introduced Marie to Jean-Marie", for: marie.id, today: fixedDay("2027-02-01"),
                introduced: [jean.id], now: fixed)
    let record = try #require(Introductions.all(library.people).first)
    #expect(record.person.personID == marie.id)
}
