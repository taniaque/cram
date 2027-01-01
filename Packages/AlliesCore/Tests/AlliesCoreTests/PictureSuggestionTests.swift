import Foundation
import Testing
@testable import AlliesCore

private let fixed = Date(timeIntervalSince1970: 1_800_000_000)
private let later = fixed.addingTimeInterval(60)
private let amina = Person(id: UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")!,
                           name: "Amina Okello", created: fixed)
private let jose = Person(id: UUID(uuidString: "BBBBBBBB-0000-0000-0000-000000000002")!,
                          name: "José Åström", created: fixed)
private let address = "https://baobab.example.org/team/amina.jpg"

private func call(_ arguments: JSONValue) -> AssistantCall {
    AssistantCall(assistant: "Claude", tool: "suggest_picture", arguments: arguments)
}

private func validCall(_ address: String = address, person: Person = amina) -> AssistantCall {
    call(["person": .string(person.id.uuidString), "address": .string(address)])
}

private func suggestion(
    _ person: Person = amina, _ address: String = address, picture: Data = Data("picture".utf8), made: Date = fixed
) -> PictureSuggestion {
    PictureSuggestion(
        personID: person.id, picture: picture, address: address, assistant: "Claude", made: made)
}

// MARK: The tool

@Test func theToolTellsTheAssistantWhatAPictureMustBe() {
    let tool = PictureSuggestions.tool
    #expect(tool.name == "suggest_picture")
    #expect(tool.required == ["person", "address"])
    #expect(tool.arguments.keys.sorted() == ["address", "person"])
    #expect(!tool.onlyReads)
    let words = tool.description.lowercased()
    for expected in ["exactly this person", "their own site", "employer", "event", "picture itself",
                     "not of a page", "same person", "namesake", "linkedin", "owner looks"] {
        #expect(words.contains(expected), "missing: \(expected)")
    }
}

@Test func aCallWithAnArgumentAlliesDoesNotKnowIsRefusedByName() {
    let suggestions = PictureSuggestions()
    let library = Library(people: [amina])
    let step = suggestions.step(for: call([
        "person": .string(amina.id.uuidString), "address": .string(address), "crop": "square",
    ]), in: library)
    guard case .answer(let answer) = step else { Issue.record("Expected an answer, not a fetch"); return }
    #expect(answer.isError)
    #expect(answer.text.contains("crop"))
    #expect(suggestions.waiting.isEmpty)
}

@Test func aCallWithoutThePersonOrTheAddressIsRefused() {
    let suggestions = PictureSuggestions()
    let library = Library(people: [amina])
    for arguments: JSONValue in [["address": .string(address)], ["person": .string(amina.id.uuidString)], [:]] {
        guard case .answer(let answer) = suggestions.step(for: call(arguments), in: library) else {
            Issue.record("Expected an answer, not a fetch"); return
        }
        #expect(answer.isError)
    }
    #expect(suggestions.waiting.isEmpty)
}

// MARK: Step

@Test func aBadOrUnknownIdIsRefusedWithoutAFetch() {
    let suggestions = PictureSuggestions()
    let library = Library(people: [amina])
    for id in ["not-an-id", "CCCCCCCC-0000-0000-0000-000000000003"] {
        guard case .answer(let answer) = suggestions.step(
            for: call(["person": .string(id), "address": .string(address)]), in: library
        ) else { Issue.record("Expected an answer, not a fetch"); return }
        #expect(answer.isError)
        #expect(answer.text == "Nobody in Allies has this id. Look them up with find_people.")
    }
}

@Test func aDeletedPersonIsAsUnknownAsANeverKnownOne() {
    var library = Library(people: [amina])
    library.deletePerson(amina.id, now: fixed)
    guard case .answer(let answer) = PictureSuggestions().step(for: validCall(), in: library) else {
        Issue.record("Expected an answer, not a fetch"); return
    }
    #expect(answer.isError)
    #expect(answer.text == "Nobody in Allies has this id. Look them up with find_people.")
}

@Test func anAddressThePictureHelperRefusesComesBackInItsOwnWords() {
    let suggestions = PictureSuggestions()
    let library = Library(people: [amina])
    for bad in ["http://baobab.example.org/amina.jpg", "https://www.linkedin.com/in/amina",
                "https://127.0.0.1/amina.jpg"] {
        let refusal = PictureAddress.refusal(URL(string: bad))
        #expect(refusal != nil)
        guard case .answer(let answer) = suggestions.step(for: validCall(bad), in: library) else {
            Issue.record("Expected an answer, not a fetch"); return
        }
        #expect(answer.isError)
        #expect(answer.text == refusal)
    }
}

@Test func aGoodCallAsksForThePicture() {
    let suggestions = PictureSuggestions()
    let step = suggestions.step(for: validCall(), in: Library(people: [amina]))
    #expect(step == .fetch(amina.id, address: address))
}

@Test func aRefusedAddressIsNeverTakenAgainForThatPerson() {
    var suggestions = PictureSuggestions()
    let library = Library(people: [amina, jose])
    _ = suggestions.add(suggestion(), in: library)
    suggestions.refuse(amina.id)
    #expect(suggestions.waiting.isEmpty)

    // Another fragment and another spelling of the host are the same address.
    for same in ["https://BAOBAB.example.org/team/amina.jpg#portrait",
                 "https://baobab.example.org/team/amina.jpg"] {
        guard case .answer(let answer) = suggestions.step(for: validCall(same), in: library) else {
            Issue.record("Expected an answer, not a fetch"); return
        }
        #expect(answer.isError)
        #expect(answer.text == "The owner said that this picture is not Amina Okello. Do not suggest it again.")
    }
    // For somebody else the same address is still welcome.
    #expect(suggestions.step(for: validCall(person: jose), in: library) == .fetch(jose.id, address: address))
}

@Test func theSameAddressThatAlreadyWaitsNeedsNoSecondFetch() {
    var suggestions = PictureSuggestions()
    let library = Library(people: [amina])
    _ = suggestions.add(suggestion(), in: library)
    let step = suggestions.step(for: validCall("https://BAOBAB.example.org/team/amina.jpg#other"), in: library)
    guard case .answer(let answer) = step else { Issue.record("Expected an answer, not a fetch"); return }
    #expect(!answer.isError)
    #expect(answer.text == "This picture waits for the owner already.")
    #expect(suggestions.waiting.count == 1)
}

@Test func twoHundredWaitingPicturesStopNewOnesButNotAReplacement() {
    var suggestions = PictureSuggestions()
    let people = (0..<PictureSuggestions.limit).map { Person(name: "Person \($0)", created: fixed) }
    let library = Library(people: people + [amina, jose])
    for (index, person) in people.enumerated() {
        _ = suggestions.add(suggestion(person, "https://example.org/\(index).jpg", made: fixed), in: library)
    }
    #expect(suggestions.waiting.count == PictureSuggestions.limit)

    guard case .answer(let full) = suggestions.step(for: validCall(person: jose), in: library) else {
        Issue.record("Expected an answer, not a fetch"); return
    }
    #expect(full.isError)
    #expect(full.text == "200 pictures wait for the owner. Ask them to open Allies and look, then go on.")

    // Somebody who is gone makes room, and their picture goes with the next one that comes.
    var smaller = library
    smaller.deletePerson(people[5].id, now: later)
    #expect(suggestions.step(for: validCall(person: jose), in: smaller) == .fetch(jose.id, address: address))
    var after = suggestions
    _ = after.add(suggestion(jose), in: smaller)
    #expect(after.waiting.count == PictureSuggestions.limit)

    // A person who already waits may still get a newer picture in place of the old one.
    #expect(suggestions.step(for: validCall("https://example.org/new.jpg", person: people[0]), in: library)
        == .fetch(people[0].id, address: "https://example.org/new.jpg"))
}

// MARK: Add

@Test func addingKeepsThePictureAndReplacesTheEarlierOneForThatPerson() {
    var suggestions = PictureSuggestions()
    let library = Library(people: [amina, jose])
    let first = suggestions.add(suggestion(), in: library)
    #expect(!first.isError)
    #expect(first.text == "The owner sees this picture for Amina Okello in Allies and decides.")
    _ = suggestions.add(suggestion(jose, "https://example.org/jose.jpg", made: later), in: library)
    _ = suggestions.add(suggestion(amina, "https://example.org/new.jpg", picture: Data("new".utf8), made: later),
                        in: library)
    #expect(suggestions.waiting.count == 2)
    #expect(suggestions.waiting.map(\.personID) == [jose.id, amina.id])
    #expect(suggestions.waiting.last?.address == "https://example.org/new.jpg")
    #expect(suggestions.waiting.last?.picture == Data("new".utf8))
    // The people themselves are untouched until the owner chooses.
    #expect(library.person(amina.id)?.photo == nil)
}

@Test func addingForAPersonWhoIsGoneKeepsNothing() {
    var suggestions = PictureSuggestions()
    var library = Library(people: [amina])
    library.deletePerson(amina.id, now: fixed)
    let answer = suggestions.add(suggestion(), in: library)
    #expect(answer.isError)
    #expect(answer.text == "Nobody in Allies has this id. Look them up with find_people.")
    #expect(suggestions.waiting.isEmpty)
}

// MARK: Standing, refusing, removing

@Test func standingSkipsPeopleWhoAreGoneAndKeepsTheOldestFirst() {
    var suggestions = PictureSuggestions()
    var library = Library(people: [amina, jose])
    _ = suggestions.add(suggestion(amina, "https://example.org/first.jpg"), in: library)
    _ = suggestions.add(suggestion(jose, "https://example.org/second.jpg", made: later), in: library)
    library.deletePerson(amina.id, now: later)
    #expect(suggestions.standing(in: library).map(\.personID) == [jose.id])
    #expect(suggestions.waiting.count == 2)
}

@Test func refusingSomebodyWithNothingWaitingDoesNothing() {
    var suggestions = PictureSuggestions()
    suggestions.refuse(amina.id)
    #expect(suggestions.waiting.isEmpty)
    #expect(suggestions == PictureSuggestions())
    // So the address is not refused afterwards either.
    #expect(suggestions.step(for: validCall(), in: Library(people: [amina]))
        == .fetch(amina.id, address: address))
}

@Test func onlyTheNewestFiftyRefusalsAreRememberedForAPerson() {
    var suggestions = PictureSuggestions()
    let library = Library(people: [amina])
    for index in 0..<60 {
        let address = "https://example.org/\(index).jpg"
        _ = suggestions.add(suggestion(amina, address), in: library)
        suggestions.refuse(amina.id)
    }
    #expect(suggestions.waiting.isEmpty)
    // The ten oldest have fallen out of the fifty kept.
    for index in 0..<10 {
        let address = "https://example.org/\(index).jpg"
        #expect(suggestions.step(for: validCall(address), in: library) == .fetch(amina.id, address: address))
    }
    for index in 10..<60 {
        guard case .answer(let answer) = suggestions.step(for: validCall("https://example.org/\(index).jpg"), in: library)
        else { Issue.record("Expected an answer, not a fetch"); return }
        #expect(answer.isError)
    }
}

@Test func removingTakesOnlyTheChosenPeopleOut() {
    var suggestions = PictureSuggestions()
    let library = Library(people: [amina, jose])
    _ = suggestions.add(suggestion(), in: library)
    _ = suggestions.add(suggestion(jose, "https://example.org/jose.jpg", made: later), in: library)
    suggestions.remove([amina.id, UUID()])
    #expect(suggestions.waiting.map(\.personID) == [jose.id])
    suggestions.remove([])
    #expect(suggestions.waiting.count == 1)
}

// MARK: Site

@Test func theSiteIsTheHostWithoutWww() {
    #expect(suggestion().site == "baobab.example.org")
    #expect(suggestion(amina, "https://WWW.Baobab.Example.org:443/a.jpg#x").site == "baobab.example.org")
    #expect(suggestion(amina, "not an address").site == "")
}

// MARK: Use

@Test func usingTheChosenPicturesPutsThemOnTheirPeople() {
    let old = Data("old".utf8)
    let new = Data("new".utf8)
    var person = amina
    person.photo = old
    var library = Library(people: [person, jose])
    _ = library.takeChanges()

    library.use([suggestion(amina, picture: new), suggestion(jose, picture: new)], now: later)
    #expect(library.person(amina.id)?.photo == new)
    #expect(library.person(jose.id)?.photo == new)
    #expect(library.person(amina.id)?.modified == later)
    #expect(library.person(jose.id)?.modified == later)
    #expect(Set(library.takeChanges().people.map(\.id)) == [amina.id, jose.id])
}

@Test func theSamePictureAlreadyThereChangesNothing() {
    let photo = Data("same".utf8)
    var person = amina
    person.photo = photo
    var library = Library(people: [person])
    _ = library.takeChanges()
    let before = library
    library.use([suggestion(amina, picture: photo)], now: later)
    #expect(library == before)
    #expect(library.person(amina.id)?.modified == fixed)
    #expect(library.takeChanges().isEmpty)
}

@Test func useLeavesUnknownAndDeletedPeopleAlone() {
    var library = Library(people: [amina, jose])
    library.deletePerson(jose.id, now: fixed)
    _ = library.takeChanges()
    let before = library
    library.use([suggestion(jose), suggestion(Person(name: "Nobody", created: fixed))], now: later)
    #expect(library == before)
    #expect(library.takeChanges().isEmpty)
    #expect(library.allPeople.first { $0.id == jose.id }?.photo == nil)
}

// MARK: Decoding

@Test func aSuggestionSurvivesSavingAndLoading() throws {
    let original: PictureSuggestions = {
        var suggestions = PictureSuggestions()
        _ = suggestions.add(suggestion(), in: Library(people: [amina]))
        suggestions.refuse(amina.id)
        _ = suggestions.add(suggestion(jose, "https://example.org/jose.jpg#frag", made: later),
                            in: Library(people: [jose]))
        return suggestions
    }()
    let data = try JSONEncoder().encode(original)
    let read = try JSONDecoder().decode(PictureSuggestions.self, from: data)
    #expect(read == original)
    #expect(read.waiting.map(\.personID) == [jose.id])
    // The refusal survived too.
    guard case .answer(let answer) = read.step(for: validCall(), in: Library(people: [amina])) else {
        Issue.record("Expected an answer, not a fetch"); return
    }
    #expect(answer.isError)
}

@Test func anUnreadableSuggestionIsLeftOutAndTheRestStays() throws {
    let good = suggestion()
    let other = suggestion(jose, "https://example.org/jose.jpg", made: later)
    let encoder = JSONEncoder()
    let goodJSON = String(decoding: try encoder.encode(good), as: UTF8.self)
    let otherJSON = String(decoding: try encoder.encode(other), as: UTF8.self)
    let json = """
    {"waiting":[\(goodJSON),{"personID":"not-an-id","picture":"AAAA"},{"personID":"\(jose.id.uuidString)"},\(otherJSON)],
     "refused":{"not-an-id":["https://example.org/x.jpg"],"\(jose.id.uuidString)":"oops",\
    "\(amina.id.uuidString)":[7,"https://example.org/wrong.jpg"]}}
    """
    let read = try JSONDecoder().decode(PictureSuggestions.self, from: Data(json.utf8))
    #expect(read.waiting == [good, other])
    guard case .answer(let answer) = read.step(
        for: validCall("https://example.org/wrong.jpg"), in: Library(people: [amina])
    ) else { Issue.record("Expected an answer, not a fetch"); return }
    #expect(answer.text.contains("is not Amina Okello"))
}

@Test func anEmptyOrDamagedStoreReadsAsEmpty() throws {
    #expect(try JSONDecoder().decode(PictureSuggestions.self, from: Data(#"{"waiting":"no"}"#.utf8)) == PictureSuggestions())
    #expect(try JSONDecoder().decode(PictureSuggestions.self, from: Data(#"{}"#.utf8)) == PictureSuggestions())
    #expect(PictureSuggestions().waiting.isEmpty)
}

@Test func nothingAboutDeletedPeopleStays() {
    let gone = Person(name: "Mei Tanaka", created: fixed)
    let unread = Person(name: "Rafael Costa", created: fixed)
    var library = Library(people: [amina, jose, gone, unread])
    library.setPrivate(true, for: jose.id, now: fixed)
    var suggestions = PictureSuggestions()
    let everybody = Library(people: [amina, jose, gone, unread])
    for person in [amina, jose, gone, unread] {
        _ = suggestions.add(suggestion(person, "https://example.org/no.jpg"), in: everybody)
        suggestions.refuse(person.id)
        _ = suggestions.add(suggestion(person, "https://example.org/yes.jpg"), in: everybody)
    }
    library.deletePerson(gone.id, now: later)
    // Rafael's file could not be read this time, so the library does not know him.
    let opened = Library(people: library.allPeople.filter { $0.id != unread.id })

    suggestions.forgetDeleted(in: opened)
    #expect(suggestions.waiting.map(\.personID) == [amina.id, jose.id, unread.id])
    // Were she to come back, her picture could be suggested anew; the refusals of the others stay.
    #expect(suggestions.step(for: validCall("https://example.org/no.jpg", person: gone), in: everybody)
        == .fetch(gone.id, address: "https://example.org/no.jpg"))
    guard case .answer(let answer) = suggestions.step(
        for: validCall("https://example.org/no.jpg", person: unread), in: everybody
    ) else { Issue.record("The refusal was forgotten"); return }
    #expect(answer.isError)
}
