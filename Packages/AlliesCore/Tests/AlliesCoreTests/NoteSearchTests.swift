import Foundation
import Testing
@testable import AlliesCore

private let day = CalendarDay("2027-03-01")!
private let created = Date(timeIntervalSince1970: 1_800_000_000)

private func entry(_ text: String, day: CalendarDay = day, created: Date = created) -> Interaction {
    Interaction(day: day, text: text, kind: .note, created: created)
}

@Test func notesMatchWordPrefixesInAnyOrderAcrossAllNoteTexts() {
    let person = Person(
        name: "Amina", caresAbout: "A term", promised: "the sheet",
        history: [entry("Wants it soon")], created: created
    )
    let results = NoteSearch.find("sheet term", in: [person])
    #expect(results.map(\.person.name) == ["Amina"])
    #expect(NoteSearch.find("term sheet", in: [person]).count == 1)
    #expect(NoteSearch.find("ter she", in: [person]).count == 1)
    #expect(NoteSearch.find("erm", in: [person]).isEmpty)
}

@Test func notesUseTheSameCaseAccentAndApostropheRulesAsNames() {
    let people = [
        Person(name: "Élodie", caresAbout: "Café terms"),
        Person(name: "Zuri", history: [entry("Asked about O'Hara's paperwork")]),
        Person(name: "Nia", promised: "Nia D’Souza")
    ]
    #expect(NoteSearch.find("CAFE", in: people).map(\.person.name) == ["Élodie"])
    #expect(NoteSearch.find("ohara", in: people).map(\.person.name) == ["Zuri"])
    #expect(NoteSearch.find("O’HARA", in: people).map(\.person.name) == ["Zuri"])
    #expect(NoteSearch.find("dsouza", in: people).map(\.person.name) == ["Nia"])
}

@Test func apostropheSearchSnippetsLeaveSurroundingPunctuationOutsideTheHit() {
    let snippet = NoteSnippet.piece(text: "About (O'Hara), tomorrow", search: "ohara")!
    #expect(snippet.before == "About (")
    #expect(snippet.hit == "O'Hara")
    #expect(snippet.after == "), tomorrow")
}

@Test func noteSearchLeavesOutDeletedPeopleAndNameMatches() {
    let nameMatch = Person(name: "Term Sheet")
    let noteMatch = Person(name: "Amina", promised: "Term sheet")
    let deleted = Person(name: "Deleted", promised: "Term sheet", deleted: created)
    let people = [nameMatch, noteMatch, deleted]
    #expect(NoteSearch.find("term", in: people, excluding: [nameMatch.id]).map(\.person.name) == ["Amina"])
    #expect(NoteSearch.find("term", in: people).map(\.person.name) == ["Amina"])
}

@Test func noteSearchStartsAtTwoTypedCharacters() {
    let person = Person(name: "Amina", caresAbout: "Term sheet")
    #expect(!NoteSearch.isEligible(""))
    #expect(!NoteSearch.isEligible(" t "))
    #expect(!NoteSearch.isEligible("🎉"))
    #expect(NoteSearch.isEligible("te"))
    #expect(NoteSearch.find("t", in: [person]).isEmpty)
    #expect(NoteSearch.find("te", in: [person]).count == 1)
}

@Test func cancelledNoteSearchReturnsNoResults() async {
    let people = (0..<128).map { index in
        Person(name: "Person \(index)", promised: "Term sheet", created: created)
    }
    let results = await Task.detached {
        withUnsafeCurrentTask { $0?.cancel() }
        return NoteSearch.find("term", in: people)
    }.value
    #expect(results.isEmpty)
}

@Test func newestMatchingEntryComesFirst() {
    let older = Person(name: "Older", history: [
        entry("Term sheet", day: day.adding(days: -2))
    ], created: created)
    let newer = Person(name: "Newer", history: [
        entry("Unrelated", day: day),
        entry("Term sheet", day: day.adding(days: -1))
    ], created: created)
    let modified = day.date(hour: 0, in: TimeZone(secondsFromGMT: 0)!).addingTimeInterval(10)
    let field = Person(name: "Field", caresAbout: "Term sheet", created: created, modified: modified)
    #expect(NoteSearch.find("term", in: [older, newer, field]).map(\.person.name) == ["Field", "Newer", "Older"])
}

@Test func aNewerEntryWithoutAMatchDoesNotOutrankAnOlderMatch() {
    let oldMatch = Person(name: "Old match", history: [
        entry("Term sheet", day: day.adding(days: -10)),
        entry("Unrelated", day: day),
    ], created: created)
    let newerMatch = Person(name: "Newer match", history: [
        entry("Term sheet", day: day.adding(days: -1)),
    ], created: created)
    #expect(NoteSearch.find("term", in: [oldMatch, newerMatch]).map(\.person.name) == ["Newer match", "Old match"])
}

@Test func snippetsKeepTheHitAtTheStartMiddleAndEnd() {
    let start = NoteSnippet.piece(
        text: "Term sheet for the new investment with a long horizon and careful follow-up.", search: "term"
    )!
    #expect(start.before == "")
    #expect(start.hit == "Term")
    #expect(start.after.hasSuffix("…"))
    #expect(!start.after.hasSuffix(" …"))

    let middle = NoteSnippet.piece(
        text: String(repeating: "before ", count: 10) + "term " + String(repeating: "after ", count: 10),
        search: "term"
    )!
    #expect(middle.before.hasPrefix("…b"))
    #expect(middle.hit == "term")
    #expect(middle.after.hasSuffix("r…"))
    #expect(middle.after.count > middle.before.count)

    let end = NoteSnippet.piece(text: String(repeating: "We discussed ", count: 10) + "term", search: "term")!
    #expect(end.before.hasPrefix("…"))
    #expect(end.before.dropFirst().first != " ")
    #expect(end.hit == "term")
    #expect(end.after == "")
}

@Test func snippetsKeepLongWordsWholeAndHandleEmojiLineBreaksAndRightToLeftText() {
    let longWord = String(repeating: "x", count: 100)
    let long = NoteSnippet.piece(text: "Start \(longWord) end", search: "x")!
    #expect(long.hit == longWord)
    #expect(long.before == "Start ")
    #expect(long.after == " end")

    let emoji = NoteSnippet.piece(text: "🎉 Launch term 🚀", search: "term")!
    #expect(emoji.text == "🎉 Launch term 🚀")
    #expect(emoji.hit == "term")

    let lines = NoteSnippet.piece(text: "First line\r\nterm\nlast", search: "term")!
    #expect(lines.text == "First line term last")
    #expect(lines.hit == "term")

    let rtl = NoteSnippet.piece(text: "مرحبا term عالم", search: "term")!
    #expect(rtl.before == "مرحبا ")
    #expect(rtl.hit == "term")
    #expect(rtl.after == " عالم")
}

@Test func snippetsCutOnlyAtWholeWords() {
    let snippet = NoteSnippet.piece(
        text: "one two three four five six seven eight nine ten eleven twelve thirteen fourteen", search: "five"
    )!
    #expect(snippet.before == "…three four ")
    #expect(snippet.hit == "five")
    #expect(snippet.after == " six seven eight nine ten eleven twelve thirteen…")
    #expect((45...70).contains(snippet.text.count))
    #expect(snippet.before.first != " ")
    #expect(snippet.after.last != " ")
    #expect(NoteSnippet.piece(text: "", search: "term") == nil)
    #expect(NoteSnippet.piece(text: "unrelated", search: "term") == nil)
}

@Test func noteSearchFindsAFamilyMemberByNameAndNote() {
    let amina = Person(
        name: "Amina",
        family: [FamilyMember(
            relation: .child, name: "Leo",
            birthday: Birthday(day: 9, month: 1, year: 2025), note: "Loves trains"
        )]
    )
    let byName = NoteSearch.find("leo", in: [amina])
    #expect(byName.map(\.person.name) == ["Amina"])
    #expect(byName.first?.snippet.text == "Leo, Loves trains")
    #expect(byName.first?.snippet.hit == "Leo")
    #expect(NoteSearch.find("trains", in: [amina]).map(\.person.name) == ["Amina"])
}

@Test func noteSearchDoesNotFindAContactThroughSomeoneElsesFamily() {
    let tobias = Person(name: "Tobias Okello")
    let amina = Person(
        name: "Amina",
        family: [FamilyMember(relation: .partner, personID: tobias.id, name: "Tobias Okello")]
    )
    // Tobias is found by his own name in the list, never twice through Amina's family.
    #expect(NoteSearch.find("tobias", in: [amina, tobias], excluding: [tobias.id]).isEmpty)
}

@Test func noteSearchFindsAMemberWhoseContactWasDeleted() throws {
    let deletedID = try #require(UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000009"))
    let deleted = Person(id: deletedID, name: "", deleted: created)
    let amina = Person(
        name: "Amina",
        family: [FamilyMember(
            relation: .child, personID: deletedID, name: "Leo", note: "Loves trains"
        )]
    )
    let byName = NoteSearch.find("leo", in: [amina, deleted])
    #expect(byName.map(\.person.name) == ["Amina"])
    #expect(byName.first?.snippet.text == "Leo, Loves trains")
    #expect(NoteSearch.find("trains", in: [amina, deleted]).map(\.person.name) == ["Amina"])
}

@Test func noteSearchPerformance() {
    let people = (0..<500).map { personIndex in
        Person(
            name: "Person \(personIndex)",
            history: (0..<100).map { noteIndex in
                entry(noteIndex == 99 ? "Note \(noteIndex) with a needle" : "Note \(noteIndex) about something else",
                      day: day.adding(days: -noteIndex))
            },
            created: created
        )
    }
    let clock = ContinuousClock()
    let start = clock.now
    let results = NoteSearch.find("needle", in: people)
    let elapsed = start.duration(to: clock.now)
    print("Note search: 500 people × 100 notes took \(elapsed)")
    #expect(results.count == 500)
    #if DEBUG
    #expect(elapsed < .seconds(5))
    #endif
}

#if !DEBUG
@Test func noteSearchPerformanceAtFullSize() {
    let people = (0..<5_000).map { personIndex in
        Person(
            name: "Person \(personIndex)",
            history: (0..<100).map { noteIndex in
                entry(noteIndex == 99 ? "Note \(noteIndex) with a needle" : "Note \(noteIndex) about something else",
                      day: day.adding(days: -noteIndex))
            },
            created: created
        )
    }
    let clock = ContinuousClock()
    let start = clock.now
    let results = NoteSearch.find("needle", in: people)
    let elapsed = start.duration(to: clock.now)
    print("Note search: 5,000 people × 100 notes took \(elapsed)")
    #expect(results.count == 5_000)
}
#endif
