import Foundation
import Testing
@testable import CramCore

private let fixed = Date(timeIntervalSince1970: 1_790_000_000)
private let later = fixed.addingTimeInterval(60)
private let today = CalendarDay("2027-01-10")!

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private func call(_ tool: String, _ arguments: JSONValue = [:]) -> AssistantCall {
    AssistantCall(assistant: "Claude", tool: tool, arguments: arguments)
}

private func ask(
    _ tool: String, _ arguments: JSONValue = [:], in library: Library
) -> (answer: AssistantAnswer, library: Library) {
    var library = library
    var log = AssistantLog()
    let answer = AssistantDesk.answer(call(tool, arguments), in: &library, log: &log, today: today, now: fixed)
    return (answer, library)
}

private let hiddenID = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")!

private func hidden() -> Person {
    Person(
        id: hiddenID, name: "Amina Okello", role: "Director", organisation: "Baobab",
        followUp: day("2027-02-10"), isQuiet: true, isPrivate: true,
        history: [Interaction(
            id: UUID(uuidString: "BBBBBBBB-0000-0000-0000-000000000002")!,
            day: day("2027-01-02"), text: "Coffee", kind: .meal, created: fixed
        )],
        created: fixed
    )
}

@Test func privateDefaultsToFalseAndSurvivesCodingButMissingOrUnreadableReadsAsFalse() throws {
    #expect(!Person(name: "Daniel Mensah").isPrivate)
    let person = Person(name: "Daniel Mensah", isPrivate: true, created: fixed)
    let data = try JSONEncoder().encode(person)
    #expect(try JSONDecoder().decode(Person.self, from: data).isPrivate)
    #expect(String(decoding: data, as: UTF8.self).contains("\"private\":true"))

    let id = "AAAAAAAA-0000-0000-0000-000000000001"
    let missing = """
    {"id":"\(id)","name":"Daniel Mensah","created":800000000,"modified":800000000}
    """
    #expect(try JSONDecoder().decode(Person.self, from: Data(missing.utf8)).isPrivate == false)
    let unreadable = """
    {"id":"\(id)","name":"Daniel Mensah","private":"yes","created":800000000,"modified":800000000}
    """
    #expect(try JSONDecoder().decode(Person.self, from: Data(unreadable.utf8)).isPrivate == false)
}

@Test func aDeletedRecordIsScrubbedOfPrivate() throws {
    let person = Person(name: "Daniel Mensah", isPrivate: true, created: fixed, modified: later, deleted: later)
    let library = Library(people: [person])
    #expect(library.allPeople == [Person(id: person.id, name: "", created: fixed, modified: later, deleted: later)])
    let stored = try JSONDecoder().decode(Person.self, from: JSONEncoder().encode(library.allPeople[0]))
    #expect(stored.isPrivate == false)

    var living = Library(people: [hidden()])
    living.deletePerson(hiddenID, now: later)
    #expect(living.allPeople.first?.isPrivate == false)
}

@Test func settingPrivateTouchesNothingElseOnTheRecord() throws {
    let person = hidden()
    var library = Library(people: [person])
    _ = library.takeChanges()
    library.setPrivate(false, for: person.id, now: later)
    let shown = try #require(library.person(person.id))
    #expect(shown.isPrivate == false)
    #expect(shown.isQuiet == person.isQuiet)
    #expect(shown.followUp == person.followUp)
    #expect(shown.history == person.history)
    #expect(shown.name == person.name && shown.role == person.role)
    #expect(shown.modified == later)
    #expect(library.takeChanges().people.map(\.id) == [person.id])

    // The same value again is no change, and an unknown or deleted id is left alone.
    library.setPrivate(false, for: person.id, now: later.addingTimeInterval(10))
    #expect(library.person(person.id)?.modified == later)
    #expect(library.takeChanges().isEmpty)
    library.setPrivate(true, for: UUID(), now: later)
    #expect(library.takeChanges().isEmpty)
    library.deletePerson(person.id, now: later)
    _ = library.takeChanges()
    library.setPrivate(true, for: person.id, now: later)
    #expect(library.takeChanges().isEmpty)

    var restored = Library(people: [person])
    restored.setPrivate(true, for: person.id, now: later)
    #expect(restored.takeChanges().isEmpty, "Already hidden is no change.")
}

@Test func aHiddenPersonIsNotFoundAndNotCounted() {
    let other = Person(name: "Jonas Lindqvist", created: fixed)
    let library = Library(people: [hidden(), other])

    let all = ask("find_people", in: library).answer
    #expect(all.text == "1 of 1 people\n\(other.id.uuidString): Jonas Lindqvist")
    #expect(ask("find_people", ["words": "Amina"], in: library).answer.text == "Nobody in Cram fits.")
    #expect(ask("find_people", ["words": "Director"], in: library).answer.text == "Nobody in Cram fits.")
    #expect(ask("find_people", ["without_picture": true], in: library).answer.text.hasPrefix("1 of 1 people"))

    // With nobody else there, a hidden person counts as nobody at all.
    let only = Library(people: [hidden()])
    #expect(ask("find_people", in: only).answer.text == "There is nobody in Cram yet.")
    #expect(ask("find_people", ["words": "Amina"], in: only).answer.text == "There is nobody in Cram yet.")
}

@Test func aHiddenIDIsAsUnknownAsANeverKnownOne() {
    let library = Library(people: [hidden()])
    for (tool, arguments) in [
        ("write_note", ["person": .string(hiddenID.uuidString), "text": "Tea"] as JSONValue),
        ("set_follow_up", ["person": .string(hiddenID.uuidString), "day": "2027-01-14"] as JSONValue),
    ] {
        let result = ask(tool, arguments, in: library)
        #expect(result.answer == AssistantAnswer(
            "Nobody in Cram has this id. Look them up with find_people.", isError: true))
        #expect(result.library == library)
    }
}

@Test func addingTheSameNameAsAHiddenPersonSimplyAdds() throws {
    let library = Library(people: [hidden()])
    let result = ask("add_person", ["name": "Amina Okello"], in: library)
    #expect(!result.answer.isError)
    #expect(result.library.people.count == 2)
    let added = try #require(result.library.people.first { $0.id != hiddenID })
    #expect(added.name == "Amina Okello" && !added.isPrivate)
    #expect(result.answer.text == "Added Amina Okello: \(added.id.uuidString)")
    #expect(!result.answer.text.contains(hiddenID.uuidString))
    #expect(!result.answer.text.contains("already"))
    #expect(result.library.person(hiddenID) == hidden())

    // The new one is found, the hidden one still is not.
    let found = ask("find_people", in: result.library).answer.text
    #expect(found.hasPrefix("1 of 1 people"))
    #expect(found.contains(added.id.uuidString))
    #expect(!found.contains(hiddenID.uuidString))
}

@Test func pictureSuggestionsTreatAHiddenPersonAsGone() {
    let library = Library(people: [hidden()])
    let address = "https://baobab.example.org/team/amina.jpg"
    let arguments: JSONValue = ["person": .string(hiddenID.uuidString), "address": .string(address)]
    var suggestions = PictureSuggestions()

    guard case .answer(let step) = suggestions.step(for: call("suggest_picture", arguments), in: library) else {
        Issue.record("Expected an answer, not a fetch"); return
    }
    #expect(step == AssistantAnswer("Nobody in Cram has this id. Look them up with find_people.", isError: true))

    let suggestion = PictureSuggestion(
        personID: hiddenID, picture: Data("picture".utf8), address: address, assistant: "Claude", made: fixed)
    let added = suggestions.add(suggestion, in: library)
    #expect(added == AssistantAnswer("Nobody in Cram has this id. Look them up with find_people.", isError: true))
    #expect(suggestions.waiting.isEmpty)

    // A picture already waiting stops standing once the person is hidden, and makes room again.
    var shown = hidden()
    shown.isPrivate = false
    var visible = Library(people: [shown])
    _ = suggestions.add(suggestion, in: visible)
    #expect(suggestions.waiting.count == 1)
    #expect(suggestions.standing(in: visible).count == 1)
    #expect(suggestions.standing(in: library).isEmpty)
    visible.setPrivate(true, for: hiddenID, now: later)
    #expect(suggestions.standing(in: visible).isEmpty)
}

@Test func everyToolLeavesAHiddenPersonOutOfItsAnswer() {
    let person = hidden()
    let library = Library(people: [person])
    let id = person.id.uuidString
    let address = "https://baobab.example.org/team/amina.jpg"
    var answers: [String] = []

    for (tool, arguments) in [
        ("find_people", [:] as JSONValue),
        ("find_people", ["words": "Amina"] as JSONValue),
        ("find_people", ["words": "Okello", "without_picture": true] as JSONValue),
        ("write_note", ["person": .string(id), "text": "Tea"] as JSONValue),
        ("set_follow_up", ["person": .string(id), "day": "2027-01-14"] as JSONValue),
    ] {
        answers.append(ask(tool, arguments, in: library).answer.text)
    }
    var suggestions = PictureSuggestions()
    let pictureCall = call("suggest_picture", ["person": .string(id), "address": .string(address)])
    if case .answer(let answer) = suggestions.step(for: pictureCall, in: library) {
        answers.append(answer.text)
    } else {
        Issue.record("suggest_picture offered to fetch a hidden person's picture")
    }
    answers.append(suggestions.add(PictureSuggestion(
        personID: person.id, picture: Data("picture".utf8), address: address,
        assistant: "Claude", made: fixed), in: library).text)

    #expect(answers.count == 7)
    for answer in answers {
        #expect(!answer.contains(person.name), Comment(rawValue: answer))
        #expect(!answer.contains(id), Comment(rawValue: answer))
        #expect(!answer.contains(person.role), Comment(rawValue: answer))
        #expect(!answer.contains(person.organisation), Comment(rawValue: answer))
    }

    // Adding the same name is the one call that answers with a name: the one the assistant sent.
    let added = ask("add_person", ["name": .string(person.name)], in: library)
    #expect(!added.answer.isError)
    #expect(!added.answer.text.contains(id))
    #expect(added.library.people.count == 2)
}
