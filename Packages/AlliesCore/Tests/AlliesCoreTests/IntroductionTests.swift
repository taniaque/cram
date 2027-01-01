import Foundation
import Testing
@testable import AlliesCore

private let created = Date(timeIntervalSince1970: 1_790_000_000)
private let later = created.addingTimeInterval(60)

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private func person(
    _ id: UUID = UUID(), name: String = "Amina Okello", followUp: CalendarDay? = nil, deleted: Date? = nil
) -> Person {
    Person(id: id, name: name, followUp: followUp, created: created, modified: created, deleted: deleted)
}

private func temporaryFolder() -> LibraryFolder {
    LibraryFolder(url: FileManager.default.temporaryDirectory.appendingPathComponent("AlliesTests-\(UUID())"))
}

// MARK: - Point 1: the model

@Test func personLinkRoundTripsThroughAFile() throws {
    let link = PersonLink(personID: UUID(), name: "Jonas Lindqvist")
    let bare = PersonLink(name: "Mei Tanaka")
    let decoded = try JSONDecoder().decode(
        [PersonLink].self, from: JSONEncoder().encode([link, bare])
    )
    #expect(decoded == [link, bare])
    #expect(bare.personID == nil)
}

@Test func anInteractionWithoutIntroducedKeepsItsOldShapeAndReadsBackEmpty() throws {
    let entry = Interaction(day: day("2027-01-01"), text: "Lunch", kind: .meal, created: created)
    let data = try JSONEncoder().encode(entry)
    #expect(!String(decoding: data, as: UTF8.self).contains("introduced"))
    let back = try JSONDecoder().decode(Interaction.self, from: data)
    #expect(back == entry)
    #expect(back.introduced.isEmpty)
    #expect(Interaction(day: day("2027-01-01"), text: "Lunch", kind: .meal).introduced == [])
}

@Test func anInteractionWithIntroducedRoundTrips() throws {
    let jonas = UUID()
    let entry = Interaction(
        day: day("2027-01-01"), text: "Introduced Jonas to Mei", kind: .note, created: created,
        introduced: [PersonLink(personID: jonas, name: "Jonas Lindqvist")]
    )
    let back = try JSONDecoder().decode(Interaction.self, from: JSONEncoder().encode(entry))
    #expect(back == entry)
}

@Test func aFileWithoutTheNewFieldsReadsEmptyAndNil() throws {
    // A record written before this change has no introduced and no metThrough.
    let personJSON = """
        {"id": "22222222-2222-2222-2222-222222222222", "name": "Amina Okello",
         "history": [{"id": "33333333-3333-3333-3333-333333333333", "day": "2027-01-01",
                      "text": "Lunch", "kind": "meal", "created": 1790000000}]}
        """
    let decoded = try JSONDecoder().decode(Person.self, from: Data(personJSON.utf8))
    #expect(decoded.metThrough == nil)
    #expect(decoded.history.first?.introduced == [])
}

@Test func anUnreadableMetThroughReadsAsNil() throws {
    let personJSON = """
        {"id": "22222222-2222-2222-2222-222222222222", "name": "Amina Okello",
         "metThrough": {"personID": "not-a-uuid", "name": 42},
         "history": [{"id": "33333333-3333-3333-3333-333333333333", "day": "2027-01-01",
                      "text": "Lunch", "kind": "meal", "introduced": [{"name": "Jonas"}, {"personID": 5}]}]}
        """
    let decoded = try JSONDecoder().decode(Person.self, from: Data(personJSON.utf8))
    #expect(decoded.metThrough == nil)
    #expect(decoded.history.first?.introduced == [PersonLink(name: "Jonas")])
}

// MARK: - Points 2 and 4: one introduction is one entry

@Test func anIntroductionIsOneEntryWithTheSameIdInBothHistories() {
    let amina = person(name: "Amina Okello")
    let jonas = person(name: "Jonas Lindqvist")
    let today = day("2027-01-01")
    var library = Library(people: [amina, jonas])
    library.log(
        note: "Introduced Jonas to the board", for: amina.id, today: today,
        introduced: [jonas.id], now: later
    )
    let onAmina = library.person(amina.id)?.history
    let onJonas = library.person(jonas.id)?.history
    #expect(onAmina?.count == 1)
    #expect(onJonas?.count == 1)
    #expect(onAmina?.first?.id == onJonas?.first?.id)
    #expect(onAmina?.first?.text == "Introduced Jonas to the board")
    #expect(onAmina?.first?.day == today)
    #expect(onAmina?.first?.kind == onJonas?.first?.kind)
    #expect(onAmina?.first?.created == onJonas?.first?.created)
    // On Amina's page the entry links to Jonas; on Jonas's page it links to Amina.
    #expect(onAmina?.first?.introduced == [PersonLink(personID: jonas.id, name: "Jonas Lindqvist")])
    #expect(onJonas?.first?.introduced == [PersonLink(personID: amina.id, name: "Amina Okello")])
}

@Test func withThreePeopleThePageLinksToBothAndEachOfThemLinksToThePageOnly() {
    let amina = person(name: "Amina Okello")
    let jonas = person(name: "Jonas Lindqvist")
    let mei = person(name: "Mei Tanaka")
    var library = Library(people: [amina, jonas, mei])
    library.log(
        note: "Introduced Jonas and Mei", for: amina.id, today: day("2027-01-01"),
        introduced: [jonas.id, mei.id], now: later
    )
    let entry = library.person(amina.id)?.history.first
    #expect(entry?.introduced.map(\.personID) == [jonas.id, mei.id])
    #expect(library.person(jonas.id)?.history.first?.introduced == [PersonLink(personID: amina.id, name: "Amina Okello")])
    #expect(library.person(mei.id)?.history.first?.introduced == [PersonLink(personID: amina.id, name: "Amina Okello")])
    #expect(library.person(jonas.id)?.history.first?.id == entry?.id)
    #expect(library.person(mei.id)?.history.first?.id == entry?.id)
}

@Test func anIntroducedPersonCountsAsInTouchLikeANoteWithoutADate() {
    let amina = person(name: "Amina Okello", followUp: nil)
    let jonas = person(name: "Jonas Lindqvist", followUp: day("2026-12-01"))
    let mei = person(name: "Mei Tanaka", followUp: day("2027-06-01"))
    var library = Library(people: [amina, jonas, mei])
    library.log(
        note: "Introduced Jonas to Mei, follow up tomorrow", for: amina.id,
        today: day("2027-01-01"), introduced: [jonas.id, mei.id], now: later
    )
    // A date in the note concerns only the page's person.
    #expect(library.person(amina.id)?.followUp == day("2027-01-02"))
    // The others roll like a note without a date: an expired one moves, a future one stays.
    #expect(library.person(jonas.id)?.followUp == day("2027-02-01"))
    #expect(library.person(mei.id)?.followUp == day("2027-06-01"))
}

@Test func unknownDeletedDoubledAndOwnIdsAreLeftOut() {
    let amina = person(name: "Amina Okello")
    let jonas = person(name: "Jonas Lindqvist")
    let deleted = person(name: "", deleted: later)
    var library = Library(people: [amina, jonas, deleted])
    library.log(
        note: "Introduced Jonas", for: amina.id, today: day("2027-01-01"),
        introduced: [UUID(), deleted.id, jonas.id, jonas.id, amina.id], now: later
    )
    let entry = library.person(amina.id)?.history.first
    #expect(entry?.introduced == [PersonLink(personID: jonas.id, name: "Jonas Lindqvist")])
    #expect(library.person(jonas.id)?.history.count == 1)
    #expect(library.person(deleted.id) == nil)
    #expect(library.person(amina.id)?.history.count == 1)
}

// MARK: - Point 5: saving, retyping and deleting reach every history

@Test func editingTextDayAndTypeOnOnePageReachesBothHistories() {
    let amina = person(name: "Amina Okello")
    let jonas = person(name: "Jonas Lindqvist")
    var library = Library(people: [amina, jonas])
    library.log(
        note: "Introduced Jonas to the board", for: amina.id, today: day("2027-01-01"),
        introduced: [jonas.id], now: later
    )
    let id = library.person(amina.id)!.history.first!.id

    var edited = library.person(amina.id)!.history.first!
    edited.text = "Introduced Jonas to the audit committee"
    edited.day = day("2027-01-05")
    library.save(edited, for: amina.id, now: later.addingTimeInterval(10))
    #expect(library.person(jonas.id)?.history.first?.text == "Introduced Jonas to the audit committee")
    #expect(library.person(jonas.id)?.history.first?.day == day("2027-01-05"))
    // Each history keeps its own links.
    #expect(library.person(amina.id)?.history.first?.introduced.map(\.personID) == [jonas.id])
    #expect(library.person(jonas.id)?.history.first?.introduced.map(\.personID) == [amina.id])

    library.setKind(.meeting, interaction: id, for: jonas.id, now: later.addingTimeInterval(20))
    #expect(library.person(amina.id)?.history.first?.kind == .meeting)
    #expect(library.person(amina.id)?.history.first?.kindIsChosen == true)
    #expect(library.person(jonas.id)?.history.first?.kind == .meeting)
}

@Test func deletingAnEntryOnOnePageRemovesItFromBothAndOneUndoBringsItBack() {
    let amina = person(name: "Amina Okello")
    let jonas = person(name: "Jonas Lindqvist")
    var library = Library(people: [amina, jonas])
    library.log(
        note: "Introduced Jonas", for: amina.id, today: day("2027-01-01"),
        introduced: [jonas.id], now: later
    )
    let id = library.person(amina.id)!.history.first!.id
    let before = library
    _ = library.takeChanges()

    library.deleteInteraction(id, for: amina.id, now: later.addingTimeInterval(10))
    #expect(library.person(amina.id)?.history.isEmpty == true)
    #expect(library.person(jonas.id)?.history.isEmpty == true)
    // Both records changed, so the deletion is one change for undo and saving.
    let changes = library.takeChanges()
    #expect(Set(changes.people.map(\.id)) == [amina.id, jonas.id])

    library.change(to: before, now: later.addingTimeInterval(20))
    #expect(library.person(amina.id)?.history.first?.id == id)
    #expect(library.person(jonas.id)?.history.first?.id == id)
    #expect(library.person(amina.id)?.history.first?.introduced.map(\.personID) == [jonas.id])
    #expect(library.person(jonas.id)?.history.first?.introduced.map(\.personID) == [amina.id])
}

// MARK: - Point 6: introductions(between:and:) and metThrough

@Test func introductionsBetweenTwoPeopleAreNewestFirstSoASecondOneStandsOut() {
    let amina = person(name: "Amina Okello")
    let jonas = person(name: "Jonas Lindqvist")
    let mei = person(name: "Mei Tanaka")
    var library = Library(people: [amina, jonas, mei])
    library.log(
        note: "Introduced Jonas again", for: amina.id, today: day("2027-01-01"),
        introduced: [jonas.id], now: later
    )
    library.log(
        note: "Introduced Jonas once more", for: amina.id, today: day("2027-02-01"),
        introduced: [jonas.id], now: later.addingTimeInterval(10)
    )
    library.log(
        note: "Introduced Mei", for: amina.id, today: day("2027-03-01"),
        introduced: [mei.id], now: later.addingTimeInterval(20)
    )
    let between = library.introductions(between: amina.id, and: jonas.id)
    #expect(between.map(\.text) == ["Introduced Jonas once more", "Introduced Jonas again"])
    #expect(library.introductions(between: amina.id, and: mei.id).count == 1)
    #expect(library.introductions(between: jonas.id, and: mei.id).isEmpty)
    #expect(library.introductions(between: amina.id, and: UUID()).isEmpty)
}

@Test func metThroughListsEveryoneWhosePointerAimsAtThatPersonByName() {
    let amina = person(name: "Amina Okello")
    var jonas = person(name: "Jonas Lindqvist")
    jonas.metThrough = PersonLink(personID: amina.id, name: "Amina Okello")
    var mei = person(name: "Mei Tanaka")
    mei.metThrough = PersonLink(personID: amina.id, name: "Amina Okello")
    let deletedDan = Person(name: "Deleted Dan", created: created, modified: created, deleted: later)
    var library = Library(people: [amina, jonas, mei, deletedDan])
    library.deletePerson(deletedDan.id, now: later)
    #expect(library.metThrough(amina.id).map(\.name) == ["Jonas Lindqvist", "Mei Tanaka"])
    #expect(library.metThrough(jonas.id).isEmpty)
}

// MARK: - Point 7: renamed and deleted people

@Test func nameOfALinkPrefersTheLivingPersonAndFallsBackToTheStoredName() {
    let amina = person(name: "Amina Okello")
    let renamed = person(name: "Amina Okello-Reeves")
    let library = Library(people: [amina, renamed])
    #expect(library.name(of: PersonLink(personID: renamed.id, name: "Amina Okello")) == "Amina Okello-Reeves")
    #expect(library.name(of: PersonLink(name: "Jonas Lindqvist")) == "Jonas Lindqvist")
    let gone = UUID()
    #expect(library.name(of: PersonLink(personID: gone, name: "Mei Tanaka")) == "Mei Tanaka")
}

@Test func deletingOneOfTheTwoKeepsTheLinksAndTheirNamesOnTheOther() {
    let amina = person(name: "Amina Okello")
    var jonas = person(name: "Jonas Lindqvist")
    jonas.metThrough = PersonLink(personID: amina.id, name: "Amina Okello")
    var library = Library(people: [amina, jonas])
    library.log(
        note: "Introduced Jonas", for: amina.id, today: day("2027-01-01"),
        introduced: [jonas.id], now: later
    )
    let before = library
    _ = library.takeChanges()

    library.deletePerson(amina.id, now: later.addingTimeInterval(10))
    // The entry on Jonas's page keeps its link and the stored name.
    let onJonas = library.person(jonas.id)?.history.first
    #expect(onJonas?.introduced == [PersonLink(personID: amina.id, name: "Amina Okello")])
    #expect(library.name(of: onJonas!.introduced[0]) == "Amina Okello")
    #expect(library.person(jonas.id)?.metThrough == PersonLink(personID: amina.id, name: "Amina Okello"))

    // Bringing Amina back restores the pointer.
    library.change(to: before, now: later.addingTimeInterval(20))
    #expect(library.person(amina.id)?.name == "Amina Okello")
    #expect(library.person(jonas.id)?.metThrough == PersonLink(personID: amina.id, name: "Amina Okello"))
    #expect(library.person(jonas.id)?.history.first?.introduced == [PersonLink(personID: amina.id, name: "Amina Okello")])
}

// MARK: - Point 8: CSV

@Test func csvExportShowsMetThroughAndIntroducedTo() throws {
    let amina = person(name: "Amina Okello")
    var jonas = person(name: "Jonas Lindqvist")
    jonas.metThrough = PersonLink(personID: amina.id, name: "Amina Okello")
    let mei = person(name: "Mei Tanaka")
    var library = Library(people: [amina, jonas, mei])
    library.log(
        note: "Introduced Jonas to Mei", for: amina.id, today: day("2027-01-01"),
        introduced: [jonas.id, mei.id], now: later
    )
    let people = library.people
    let peopleCSV = CSVExport.people(people, groups: [])
    let lines = peopleCSV.dropFirst(1).components(separatedBy: "\r\n").dropLast()
    #expect(lines[0].hasPrefix("Name,Role,Organisation,Emails,Phones,LinkedIn,Birthday,Group,Tags,Follow up,Not suggested,Rhythm,Cares about,You promised,Family,Met through,No reply since,Last contact"))
    let jonasLine = try #require(lines.first { $0.hasPrefix("Jonas Lindqvist,") })
    #expect(jonasLine.contains(",Amina Okello,"))
    let historyRows = try CSV.parse(CSVExport.history(people))
    #expect(historyRows[0] == ["Date", "Name", "Organisation", "Type", "Note", "Introduced to", "Reply"])
    // The same entry stands in all three histories, each with its own links.
    #expect(historyRows.count == 4)
    let aminaRow = try #require(historyRows.first { $0[1] == "Amina Okello" })
    #expect(aminaRow == ["2027-01-01", "Amina Okello", "", "Note", "Introduced Jonas to Mei", "Jonas Lindqvist, Mei Tanaka", ""])
    let jonasRow = try #require(historyRows.first { $0[1] == "Jonas Lindqvist" })
    #expect(jonasRow == ["2027-01-01", "Jonas Lindqvist", "", "Note", "Introduced Jonas to Mei", "Amina Okello", ""])
    let meiRow = try #require(historyRows.first { $0[1] == "Mei Tanaka" })
    #expect(meiRow == ["2027-01-01", "Mei Tanaka", "", "Note", "Introduced Jonas to Mei", "Amina Okello", ""])
}

@Test func restoringABackupKeepsIntroductionsAndMetThrough() {
    let amina = person(name: "Amina Okello")
    var jonas = person(name: "Jonas Lindqvist")
    jonas.metThrough = PersonLink(personID: amina.id, name: "Amina Okello")
    var library = Library(people: [amina, jonas])
    library.log(
        note: "Introduced Jonas", for: amina.id, today: day("2027-01-01"),
        introduced: [jonas.id], now: later
    )
    let backup = Backup(created: later, people: library.allPeople, groups: [])

    var restored = Library()
    restored.restore(backup, now: later.addingTimeInterval(10))
    let entry = restored.person(amina.id)?.history.first
    #expect(entry?.introduced == [PersonLink(personID: jonas.id, name: "Jonas Lindqvist")])
    #expect(restored.person(jonas.id)?.history.first?.id == entry?.id)
    #expect(restored.person(jonas.id)?.metThrough == PersonLink(personID: amina.id, name: "Amina Okello"))
    #expect(restored.introductions(between: amina.id, and: jonas.id).count == 1)
}

// MARK: - Point 3: IntroductionFinder

private func finderPeople() -> (page: Person, others: [Person]) {
    let page = person(name: "Amina Okello")
    let others = [
        person(name: "Jonas Lindqvist"),
        person(name: "Mei Tanaka"),
        person(name: "Zoë Åström"),
        person(name: "Lars Peter von Trier"),
    ]
    return (page, others)
}

@Test func everyCueFindsTheNameAfterIt() {
    let (page, others) = finderPeople()
    let texts = [
        "Introduced Jonas to the board.",
        "INTRODUCED Jonas.",
        "Connected Jonas with the board.",
        "Connected Jonas to the board",
        "Put Jonas in touch with the board.",
        "Made an introduction to Jonas.",
        "Made an intro to Jonas",
        "Made an introduction between Jonas and Mei",
    ]
    for text in texts {
        let matches = IntroductionFinder.find(in: text, on: page, people: [page] + others)
        #expect(matches.contains { $0.candidates.contains { $0.name == "Jonas Lindqvist" } }, "Jonas not found in: \(text)")
    }
    let matches = IntroductionFinder.find(in: "Introduced Jonas to the board", on: page, people: [page] + others)
    #expect(matches.map(\.phrase) == ["Jonas"])
    #expect(matches.first?.candidates.map(\.name) == ["Jonas Lindqvist"])
    // Any case of the cue works.
    #expect(IntroductionFinder.find(in: "introduced Jonas to the board", on: page, people: [page] + others).map(\.phrase) == ["Jonas"])
    let jonas = IntroductionFinder.find(in: "Connected JONAS with the board", on: page, people: [page] + others)
    #expect(jonas.count == 1)
    #expect(jonas.first?.phrase == "JONAS")
    #expect(jonas.first?.candidates.map(\.name) == ["Jonas Lindqvist"])
}

@Test func noMatchForWhatHasNotHappenedOrRefused() {
    let (page, others) = finderPeople()
    let texts = [
        "Will introduce Jonas",
        "Would introduce Jonas",
        "Should introduce Jonas",
        "Introduce Jonas",
        "Promised to introduce Jonas",
        "Wants an introduction to Jonas",
        "Would like to be introduced to Jonas",
        "Not introduced Jonas",
        "Never introduced Jonas",
        "Introduced me to Jonas",
        "Introduced us to Jonas",
        "Introduced myself to Jonas",
        "Introduced by Jonas",
        "Jonas introduced her to Mei",
        "Jonas introduced Mei to Lars",
        "Jonas has just introduced her to Mei",
        "Amina introduced Mei to me",
        "She introduced us, and Mei to Jonas",
        "She was introduced to Jonas",
        "Introduced to Jonas",
        "Introduced her to Jonas Berg",
        "Introduced her to Peter Lindqvist",
        "Introduced her to Jonas de Vries",
        "Connected to the board, Jonas called",
        "Put the date in the diary. Jonas was in touch with Mei",
        "Introduced Amina to the board",
    ]
    for text in texts {
        let matches = IntroductionFinder.find(in: text, on: page, people: [page] + others)
        #expect(matches.isEmpty, "unexpected match in: \(text)")
    }
}

@Test func ordinarySentencesAboutAnIntroductionAreUnderstood() {
    let (page, others) = finderPeople()
    let anne = person(name: "Anne-Marie O'Brien")
    let sentences: [(String, [String])] = [
        ("Lunch with Amina and introduced her to Jonas", ["Jonas"]),
        ("She wants to invest, introduced her to Jonas", ["Jonas"]),
        ("Yesterday introduced her to Jonas Lindqvist from Norrsken", ["Jonas Lindqvist"]),
        ("I introduced her to Lars Trier. Follow up in 2 weeks", ["Lars Trier"]),
        ("Put her in touch with Jonas", ["Jonas"]),
        ("Connected her with jonas and Mei", ["Mei"]),
        ("Jonas introduced us, and I connected her with Mei", ["Mei"]),
        ("Introduced her to Jonas's team", ["Jonas"]),
        ("Introduced her to Anne-Marie O’Brien", ["Anne-Marie O’Brien"]),
        ("Introduced her to Jonas Lindqvist, and Jonas was glad", ["Jonas Lindqvist"]),
    ]
    for (text, names) in sentences {
        #expect(IntroductionFinder.find(in: text, on: page, people: [page, anne] + others).map(\.phrase) == names, "\(text)")
    }
}

@Test func namesStandAfterTheCueInTheSameSentenceOnly() {
    let (page, others) = finderPeople()
    #expect(IntroductionFinder.find(in: "Jonas was here. Then I introduced Mei.", on: page, people: [page] + others).map(\.phrase) == ["Mei"])
    #expect(IntroductionFinder.find(in: "I introduced. Jonas came later.", on: page, people: [page] + others).isEmpty)
    #expect(IntroductionFinder.find(in: "Introduced Jonas\r\nand then Mei", on: page, people: [page] + others).map(\.phrase).contains("Jonas"))
    #expect(IntroductionFinder.find(in: "Introduced Jonas and then Mei", on: page, people: [page] + others).map(\.phrase) == ["Jonas", "Mei"])
}

@Test func aNameInsideAWordDoesNotMatch() {
    let (page, others) = finderPeople()
    #expect(IntroductionFinder.find(in: "Introduced Meiji to the board", on: page, people: [page] + others).isEmpty)
    #expect(IntroductionFinder.find(in: "Introduced Jonasberg", on: page, people: [page] + others).isEmpty)
}

@Test func fullNamesFirstAndLongestFirst() {
    let (page, others) = finderPeople()
    let matches = IntroductionFinder.find(in: "Introduced Lars Peter von Trier to the board", on: page, people: [page] + others)
    #expect(matches.count == 1)
    #expect(matches.first?.phrase == "Lars Peter von Trier")
    #expect(matches.first?.candidates.map(\.name) == ["Lars Peter von Trier"])
    // Without the full name the first name matches.
    #expect(IntroductionFinder.find(in: "Introduced Lars to the board", on: page, people: [page] + others).first?.phrase == "Lars")
    // A surname alone matches too.
    #expect(IntroductionFinder.find(in: "Introduced Trier to the board", on: page, people: [page] + others).first?.phrase == "Trier")
}

@Test func accentsAreComparedFolded() {
    let (page, others) = finderPeople()
    let matches = IntroductionFinder.find(in: "Introduced Zoe Astrom to the board", on: page, people: [page] + others)
    #expect(matches.count == 1)
    #expect(matches.first?.candidates.map(\.name) == ["Zoë Åström"])
}

@Test func twoNamesAfterOneCueGiveTwoMatchesAndTheSamePersonTwiceGivesOne() {
    let (page, others) = finderPeople()
    let both = IntroductionFinder.find(in: "Introduced her to Jonas and Mei", on: page, people: [page] + others)
    #expect(both.map(\.phrase) == ["Jonas", "Mei"])
    let twice = IntroductionFinder.find(in: "Introduced Jonas and Jonas", on: page, people: [page] + others)
    #expect(twice.count == 1)
    #expect(twice.first?.candidates.map(\.name) == ["Jonas Lindqvist"])
    #expect(IntroductionFinder.find(in: "Introduced Jonas and Jonas", on: page, people: [page] + others).first?.phrase == "Jonas")
}

@Test func thePagePersonAndDeletedPeopleNeverMatch() {
    let (page, others) = finderPeople()
    let deleted = person(name: "Deleted Dan", deleted: later)
    let matches = IntroductionFinder.find(in: "Introduced Amina to Jonas", on: page, people: [page] + others + [deleted])
    #expect(matches.map(\.phrase) == ["Jonas"])
    #expect(IntroductionFinder.find(in: "Introduced Dan", on: page, people: [page] + others + [deleted]).isEmpty)
}

@Test func aFirstNameSharedBySeveralGivesOneMatchWithAllCandidatesSortedByName() {
    let page = person(name: "Amina Okello")
    let people = [
        person(name: "Jonas Åström"),
        person(name: "Jonas Lindqvist"),
        person(name: "Mei Tanaka"),
    ]
    let matches = IntroductionFinder.find(in: "Introduced Jonas to the board", on: page, people: [page] + people)
    #expect(matches.count == 1)
    #expect(matches.first?.candidates.map(\.name).sorted() == ["Jonas Lindqvist", "Jonas Åström"].sorted())
    #expect(matches.first?.candidates.map(\.name) == matches.first?.candidates.map(\.name).sorted { Text.compare($0, $1) == .orderedAscending })
}

@Test func aNoteWithNoNameAfterTheCueFindsNothing() {
    let (page, others) = finderPeople()
    #expect(IntroductionFinder.find(in: "Introduced them to the board", on: page, people: [page] + others).isEmpty)
    #expect(IntroductionFinder.find(in: "", on: page, people: [page] + others).isEmpty)
    #expect(IntroductionFinder.find(in: "🍜 مرحبا introduced", on: page, people: [page] + others).isEmpty)
}

@Test func findingNamesAmongFiveThousandPeopleIsQuick() {
    let page = person(name: "Amina Okello")
    var people = [page]
    for index in 0..<5_000 {
        people.append(person(name: "Person \(index) Someone"))
    }
    people.append(person(name: "Jonas Lindqvist"))
    let start = Date()
    let matches = IntroductionFinder.find(in: "Introduced Jonas to the board", on: page, people: people)
    let elapsed = Date().timeIntervalSince(start)
    #expect(matches.count == 1)
    #expect(matches.first?.candidates.map(\.name) == ["Jonas Lindqvist"])
    #expect(elapsed < 1.0, "took \(elapsed) seconds")
}

// MARK: - Round trip through a folder

@Test func introductionsAndMetThroughSurviveSavingAndLoading() throws {
    let folder = temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder.url) }
    _ = try folder.load()
    let amina = person(name: "Amina Okello")
    var jonas = person(name: "Jonas Lindqvist")
    jonas.metThrough = PersonLink(personID: amina.id, name: "Amina Okello")
    var library = Library(people: [amina, jonas])
    library.log(
        note: "Introduced Jonas to the board", for: amina.id, today: day("2027-01-01"),
        introduced: [jonas.id], now: later
    )
    try folder.save(library.takeChanges())

    let loaded = Library(people: try folder.load().people, groups: [])
    let entry = loaded.person(amina.id)?.history.first
    #expect(entry?.introduced == [PersonLink(personID: jonas.id, name: "Jonas Lindqvist")])
    #expect(loaded.person(jonas.id)?.history.first?.id == entry?.id)
    #expect(loaded.person(jonas.id)?.history.first?.introduced == [PersonLink(personID: amina.id, name: "Amina Okello")])
    #expect(loaded.person(jonas.id)?.metThrough == PersonLink(personID: amina.id, name: "Amina Okello"))
    #expect(loaded.introductions(between: amina.id, and: jonas.id).count == 1)
    #expect(loaded.metThrough(amina.id).map(\.name) == ["Jonas Lindqvist"])
}
