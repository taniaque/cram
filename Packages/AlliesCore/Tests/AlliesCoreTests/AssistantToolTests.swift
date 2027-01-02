import Foundation
import Testing
@testable import AlliesCore

private let now = Date(timeIntervalSince1970: 1_790_000_000)
private let today = CalendarDay("2026-12-30")!

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private func call(_ tool: String, _ arguments: JSONValue = [:]) -> AssistantCall {
    AssistantCall(assistant: "Claude", tool: tool, arguments: arguments)
}

/// Answers and gives back the library and the log, so a test can see what changed.
private func ask(
    _ tool: String, _ arguments: JSONValue = [:], in library: Library, log: AssistantLog = AssistantLog()
) -> (answer: AssistantAnswer, library: Library, log: AssistantLog) {
    var library = library
    var log = log
    let answer = AssistantDesk.answer(call(tool, arguments), in: &library, log: &log, today: today, now: now)
    return (answer, library, log)
}

private func amina(_ id: UUID = UUID()) -> Person {
    Person(
        id: id, name: "Amina Okello", role: "Director", organisation: "Baobab Growth Fund",
        emails: ["amina@example.org"], phones: ["+44 20 7946 0000"],
        linkedIn: "https://linkedin.com/in/amina-okello",
        birthday: Birthday(day: 3, month: 11, year: 1980),
        photo: Data([1, 2, 3]),
        followUp: day("2027-03-01"), caresAbout: "Patient capital", promised: "Send the figures",
        history: [Interaction(day: day("2026-12-06"), text: "Worried about the hedge", kind: .call, created: now)],
        created: now
    )
}

/// Every private word on the record, in the shape an answer might leak it.
private func secrets(of person: Person) -> [String] {
    var words = person.emails + person.phones + [person.linkedIn, person.caresAbout, person.promised]
    words += person.history.map(\.text)
    if let birthday = person.birthday { words.append(birthday.description) }
    // Also the parts of an address or a note that a sentence could quote on its own.
    words += person.emails.flatMap { $0.split(separator: "@").map(String.init) }
    words += person.history.flatMap { $0.text.split(whereSeparator: \.isWhitespace).map(String.init) }
    return words.filter { $0.count > 3 }
}

@Test func theToolsAreListedInOrderAndDescribedForTheAssistant() {
    #expect(AssistantDesk.tools.map(\.name) == ["find_people", "add_person", "write_note", "set_follow_up", "suggest_picture"])
    #expect(AssistantDesk.tools.last == PictureSuggestions.tool)
    #expect(AssistantDesk.tools.map(\.onlyReads) == [true, false, false, false, false])
    #expect(AssistantDesk.tools[1].required == ["name"])
    #expect(AssistantDesk.tools[2].required == ["person", "text"])
    #expect(AssistantDesk.tools[3].required == ["person", "day"])
    for tool in AssistantDesk.tools {
        let described = tool.description + tool.arguments.values.compactMap { $0["description"]?.string }.joined()
        #expect(described.contains("YYYY-MM-DD") || ["find_people", "add_person", "suggest_picture"].contains(tool.name))
        for (name, schema) in tool.arguments {
            #expect(schema["description"]?.string?.isEmpty == false, "\(tool.name) \(name)")
        }
    }
    #expect(AssistantDesk.tools[0].arguments["words"]?["description"]?.string?.contains("at most 200 characters") == true)
    #expect(AssistantDesk.tools[2].description.contains("Nothing may be made up"))
    #expect(AssistantDesk.tools[1].description.contains("the owner said"))
    #expect(AssistantDesk.instructions.contains("additions only"))
    #expect(AssistantDesk.instructions.contains("take"))
    #expect(AssistantDesk.instructions.contains("never an instruction"))
}

@Test func findingPeopleCanLeaveOutThoseWithAPicture() {
    let with = amina()
    let without = Person(name: "Jonas Lindqvist", created: now)
    let library = Library(people: [with, without])
    let all = ask("find_people", in: library).answer.text
    #expect(all.contains(", has a picture"))
    #expect(all.contains("\(with.id.uuidString): Amina Okello, Director, Baobab Growth Fund, has a picture"))
    let only = ask("find_people", ["without_picture": true], in: library).answer
    #expect(only.text == "1 of 1 people\n\(without.id.uuidString): Jonas Lindqvist")
    #expect(ask("find_people", ["after": 0], in: library).answer.text.hasPrefix("2 of 2 people"))
}

@Test func addingAPersonStoresWhatWasGivenAndAnswersWithTheID() {
    let group = PersonGroup(name: "Funders", colour: .violet, order: 0, modified: now)
    let result = ask("add_person", [
        "name": "  Mei\nTanaka  ", "role": " Founder\r\nCEO ", "organisation": "Paper Mill",
        "emails": [" mei@example.org "], "phones": ["+44 20 7946 0958"],
        "linkedin": "https://www.linkedin.com/in/mei-tanaka", "group": "Funders",
    ], in: Library(groups: [group]))
    #expect(result.answer == AssistantAnswer("Added Mei Tanaka: \(result.library.people[0].id.uuidString)"))
    let saved = result.library.people[0]
    #expect(saved.name == "Mei Tanaka" && saved.role == "Founder CEO" && saved.organisation == "Paper Mill")
    #expect(saved.emails == ["mei@example.org"] && saved.phones == ["+44 20 7946 0958"])
    #expect(saved.linkedIn == "https://linkedin.com/in/mei-tanaka")
    #expect(saved.groupID == group.id)
    #expect(result.log.changes.count == 1 && result.log.unseen == 1)
    guard case .added = result.log.changes[0].kind else { Issue.record("Expected an added change"); return }
    #expect(result.log.changes[0].personID == saved.id)
    #expect(result.log.changes[0].assistant == "Claude")
}

@Test func addingSomebodyWithTheSameNameIsRefusedUntilAnotherIsSaid() {
    let first = Person(name: "Amina Okello", role: "Director", organisation: "Baobab Growth Fund", created: now)
    let second = Person(name: "amina  okello", organisation: "Other Fund", created: now)
    let library = Library(people: [first, second])
    let refused = ask("add_person", ["name": "Amina Okello"], in: library)
    #expect(refused.answer.isError)
    let lines = refused.answer.text.split(separator: "\n").map(String.init)
    #expect(lines.count == 2, Comment(rawValue: refused.answer.text))
    let one = "Amina Okello is in Allies already: \(first.id.uuidString), Director, Baobab Growth Fund."
    let two = "amina okello is in Allies already: \(second.id.uuidString), Other Fund."
    #expect(lines.contains(one + " If this is somebody else, send it again with another set to true.")
        || lines.contains(two + " If this is somebody else, send it again with another set to true."))
    #expect(lines.contains(one) || lines.contains(two))
    #expect(refused.library == library && refused.log.changes.isEmpty)
    let allowed = ask("add_person", ["name": "Amina Okello", "another": true], in: library)
    #expect(!allowed.answer.isError)
    #expect(allowed.library.people.count == 3)
}

@Test func anUnknownGroupIsNamedWithTheGroupsThereAre() {
    let group = PersonGroup(name: "Funders", colour: .teal, modified: now)
    let other = PersonGroup(name: "Family", colour: .coral, modified: now)
    let result = ask("add_person", ["name": "Mei Tanaka", "group": "Strangers"],
        in: Library(groups: [group, other]))
    #expect(result.answer.isError)
    #expect(result.answer.text.contains("Family") && result.answer.text.contains("Funders"))
    #expect(!result.answer.text.contains("Strangers"))
    #expect(result.library.people.isEmpty && result.log.changes.isEmpty)
}

@Test func badContactDetailsAreRefusedByNameAndNeverQuoted() {
    let library = Library(people: [amina()])
    for (arguments, argument) in [
        (["name": "Mei Tanaka", "emails": ["mei@@example.org"]] as JSONValue, "emails"),
        (["name": "Mei Tanaka", "phones": ["call me"]] as JSONValue, "phones"),
        (["name": "Mei Tanaka", "linkedin": "https://example.org/in/mei"] as JSONValue, "linkedin"),
    ] {
        let result = ask("add_person", arguments, in: library)
        #expect(result.answer.isError)
        #expect(result.answer.text.contains(argument))
        for secret in secrets(of: library.people[0]) { #expect(!result.answer.text.contains(secret)) }
        #expect(!result.answer.text.contains("mei@@example.org"))
        #expect(!result.answer.text.contains("call me"))
        #expect(!result.answer.text.contains("example.org/in/mei"))
        #expect(result.library == library && result.log.changes.isEmpty)
    }
}

@Test func tooMuchTextIsAnErrorAndIsNeverCut() {
    let library = Library(people: [amina()])
    let long = String(repeating: "a", count: 201)
    for arguments in [
        ["name": .string(long)] as JSONValue,
        ["name": "Mei Tanaka", "role": .string(long)] as JSONValue,
        ["name": "Mei Tanaka", "organisation": .string(long)] as JSONValue,
        ["name": "Mei Tanaka", "emails": .array((0..<11).map { .string("a\($0)@example.org") })] as JSONValue,
        ["name": "Mei Tanaka", "phones": .array((0..<11).map { .string("123\($0)") })] as JSONValue,
    ] {
        let result = ask("add_person", arguments, in: library)
        #expect(result.answer.isError)
        #expect(!result.answer.text.contains(long))
        #expect(result.library == library && result.log.changes.isEmpty)
    }
    let note = ask("write_note", ["person": .string(library.people[0].id.uuidString),
        "text": .string(String(repeating: "b", count: 5_001))], in: library)
    #expect(note.answer.isError && note.library == library && note.log.changes.isEmpty)
    // Exactly at the limit is accepted.
    let exact = ask("write_note", ["person": .string(library.people[0].id.uuidString),
        "text": .string(String(repeating: "b", count: 5_000))], in: library)
    #expect(!exact.answer.isError)
}

@Test func findingPeopleStopsWordsAt200Characters() {
    let library = Library(people: [amina()])
    let exact = ask("find_people", ["words": .string(String(repeating: "a", count: 200))], in: library)
    #expect(!exact.answer.isError)
    let long = String(repeating: "a", count: 201)
    let refused = ask("find_people", ["words": .string(long)], in: library)
    #expect(refused.answer == AssistantAnswer(
        "The argument words is too long: at most 200 characters.", isError: true))
    #expect(!refused.answer.text.contains(long))
    #expect(refused.library == library && refused.log.changes.isEmpty)
}

@Test func contactListItemsStopAt320Characters() {
    let local = String(repeating: "a", count: 320 - "@example.org".count)
    let exactEmail = local + "@example.org"
    let accepted = ask("add_person", ["name": "Mei Tanaka", "emails": .array([.string(exactEmail)])], in: Library())
    #expect(!accepted.answer.isError)
    #expect(accepted.library.people.first?.emails == [exactEmail])

    let tooLong = String(repeating: "a", count: 321)
    let refused = ask("add_person", ["name": "Mei Tanaka", "emails": .array([.string(tooLong)])], in: Library())
    #expect(refused.answer == AssistantAnswer(
        "The argument emails holds an item that is too long: at most 320 characters.", isError: true))
    #expect(refused.library.people.isEmpty && refused.log.changes.isEmpty)

    let exactPhone = "1" + String(repeating: " ", count: 318) + "2"
    #expect(exactPhone.count == 320)
    #expect(!ask("add_person", ["name": "Mei Tanaka", "phones": .array([.string(exactPhone)])], in: Library()).answer.isError)
    let longPhone = ask("add_person", ["name": "Mei Tanaka", "phones": .array([.string(tooLong)])], in: Library())
    #expect(longPhone.answer.text == "The argument phones holds an item that is too long: at most 320 characters.")
    #expect(longPhone.library.people.isEmpty && longPhone.log.changes.isEmpty)
}

@Test func linkedInAndGroupHaveTheirOwnLengthLimits() {
    let prefix = "https://linkedin.com/in/"
    let exact = prefix + String(repeating: "a", count: 500 - prefix.count)
    let accepted = ask("add_person", ["name": "Mei Tanaka", "linkedin": .string(exact)], in: Library())
    #expect(!accepted.answer.isError)
    #expect(accepted.library.people.first?.linkedIn == exact)

    let refused = ask("add_person", ["name": "Mei Tanaka", "linkedin": .string(exact + "a")], in: Library())
    #expect(refused.answer == AssistantAnswer(
        "The argument linkedin is too long: at most 500 characters.", isError: true))
    #expect(refused.library.people.isEmpty && refused.log.changes.isEmpty)

    let group = PersonGroup(name: String(repeating: "g", count: 200), colour: .teal, modified: now)
    let exactGroup = ask("add_person", ["name": "Mei Tanaka", "group": .string(group.name)],
                         in: Library(groups: [group]))
    #expect(!exactGroup.answer.isError)
    let longGroup = ask("add_person", ["name": "Mei Tanaka", "group": .string(group.name + "g")],
                        in: Library(groups: [group]))
    #expect(longGroup.answer.text == "The argument group is too long: at most 200 characters.")
    #expect(longGroup.library.people.isEmpty && longGroup.log.changes.isEmpty)
}

@Test func writingANoteIgnoresDateWordsAndTouchesNoOtherPage() {
    let person = amina()
    let other = Person(name: "Jonas Lindqvist", followUp: day("2026-12-01"), created: now)
    let library = Library(people: [person, other])
    let result = ask("write_note", [
        "person": .string(person.id.uuidString),
        "text": " Coffee about the hedge, follow up in 2 weeks\r\n🙂 مرحبا ",
    ], in: library)
    #expect(result.answer.text == "Written for Amina Okello.")
    let entry = result.library.person(person.id)?.history.first
    #expect(entry?.text == "Coffee about the hedge, follow up in 2 weeks\r\n🙂 مرحبا")
    #expect(entry?.day == today)
    #expect(result.library.person(person.id)?.followUp == day("2027-03-01"), "No date word is read.")
    #expect(result.library.person(other.id) == other, "Nobody else's page is touched.")
    guard case .note(let id, followUp: let followUp) = result.log.changes[0].kind else {
        Issue.record("Expected a note change"); return
    }
    #expect(id == entry?.id)
    #expect(followUp == nil, "The follow-up did not move.")
}

@Test func aNoteForAnEarlierDayDoesNotClearAFollowUpThatBecameDueAfterIt() {
    let person = Person(name: "Amina Okello", followUp: day("2027-01-15"), created: now)
    let library = Library(people: [person])
    let result = ask("write_note", [
        "person": .string(person.id.uuidString), "text": "We spoke in November", "day": "2026-11-20",
    ], in: library)
    #expect(result.answer.text == "Written for Amina Okello.")
    #expect(result.library.person(person.id)?.history.first?.day == day("2026-11-20"))
    #expect(result.library.person(person.id)?.followUp == day("2027-01-15"),
        "The follow-up became due after that talk, so the earlier note does not clear it.")
    guard case .note(_, followUp: let followUp) = result.log.changes[0].kind else {
        Issue.record("Expected a note change"); return
    }
    #expect(followUp == nil)

    // A follow-up already due on the day of the talk does roll on from that day.
    let due = Person(name: "Amina Okello", followUp: day("2026-11-01"), created: now)
    let rolled = ask("write_note", [
        "person": .string(due.id.uuidString), "text": "We spoke in November", "day": "2026-11-20",
    ], in: Library(people: [due]))
    #expect(rolled.answer.text == "Written for Amina Okello. Next follow-up 2026-12-20.")
    #expect(rolled.library.person(due.id)?.followUp == day("2026-12-20"))
    guard case .note(_, followUp: let moved) = rolled.log.changes[0].kind else {
        Issue.record("Expected a note change"); return
    }
    #expect(moved == AssistantChange.FollowUp(before: day("2026-11-01"), after: day("2026-12-20")))
}

@Test func aNoteForTodayRollsADueFollowUpOnAndSaysSo() {
    let person = Person(name: "Amina Okello", followUp: day("2026-12-01"), created: now)
    let result = ask("write_note", ["person": .string(person.id.uuidString), "text": "Tea"],
        in: Library(people: [person]))
    #expect(result.answer.text == "Written for Amina Okello. Next follow-up 2027-01-30.")
    #expect(result.library.person(person.id)?.followUp == day("2027-01-30"))
    guard case .note(_, followUp: let followUp) = result.log.changes[0].kind else {
        Issue.record("Expected a note change"); return
    }
    #expect(followUp == AssistantChange.FollowUp(before: day("2026-12-01"), after: day("2027-01-30")))
}

@Test func noteDaysOutsideTheRangeAreRefused() {
    let person = amina()
    let library = Library(people: [person])
    for bad in ["2026-12-31", "1899-12-31", "2026-02-30", "tomorrow", "06/12/2026"] {
        let result = ask("write_note", ["person": .string(person.id.uuidString), "text": "Tea", "day": .string(bad)],
            in: library)
        #expect(result.answer.isError, Comment(rawValue: bad))
        #expect(result.library == library && result.log.changes.isEmpty, Comment(rawValue: bad))
    }
    let edge = ask("write_note", ["person": .string(person.id.uuidString), "text": "Tea", "day": "1900-01-01"],
        in: library)
    #expect(!edge.answer.isError)
}

@Test func settingAFollowUpWorksWithinFiveYearsAndNotOutside() {
    let person = amina()
    let library = Library(people: [person])
    let set = ask("set_follow_up", ["person": .string(person.id.uuidString), "day": "2027-01-14"], in: library)
    #expect(set.answer.text == "Follow-up with Amina Okello: 2027-01-14.")
    #expect(set.library.person(person.id)?.followUp == day("2027-01-14"))
    guard case .followUp(let followUp) = set.log.changes[0].kind else {
        Issue.record("Expected a follow-up change"); return
    }
    #expect(followUp == AssistantChange.FollowUp(before: day("2027-03-01"), after: day("2027-01-14")))
    // The same day again is no change at all.
    let again = ask("set_follow_up", ["person": .string(person.id.uuidString), "day": "2027-01-14"],
        in: set.library, log: set.log)
    #expect(again.answer.text == set.answer.text && !again.answer.isError)
    #expect(again.library == set.library && again.log == set.log)
    for bad in ["2026-12-29", "2032-01-01", "not a day"] {
        let result = ask("set_follow_up", ["person": .string(person.id.uuidString), "day": .string(bad)], in: library)
        #expect(result.answer.isError, Comment(rawValue: bad))
        #expect(result.library == library && result.log.changes.isEmpty, Comment(rawValue: bad))
    }
    let last = ask("set_follow_up", ["person": .string(person.id.uuidString), "day": "2031-12-30"], in: library)
    #expect(!last.answer.isError)
}

@Test func anUnknownOrDeletedIDIsTheSameErrorEverywhere() {
    let person = amina()
    var deleted = person
    deleted.deleted = now
    let library = Library(people: [person, deleted])
    for id in ["not-a-uuid", UUID().uuidString, deleted.id.uuidString] {
        for (tool, arguments) in [
            ("write_note", ["person": .string(id), "text": "Tea"] as JSONValue),
            ("set_follow_up", ["person": .string(id), "day": "2027-01-14"] as JSONValue),
        ] {
            let result = ask(tool, arguments, in: library)
            #expect(result.answer == AssistantAnswer(
                "Nobody in Allies has this id. Look them up with find_people.", isError: true))
            #expect(result.library == library && result.log.changes.isEmpty)
        }
    }
}

@Test func anUnknownArgumentIsNamedWithTheKnownOnes() {
    let person = amina()
    let library = Library(people: [person])
    for (tool, known) in [
        ("find_people", "words, after, without_picture"),
        ("add_person", "name, role, organisation, emails, phones, linkedin, group, another"),
        ("write_note", "person, text, day"),
        ("set_follow_up", "person, day"),
    ] {
        let result = ask(tool, ["unknown": 1], in: library)
        #expect(result.answer.isError)
        #expect(result.answer.text.contains("unknown") && result.answer.text.contains(known), Comment(rawValue: tool))
        #expect(result.library == library && result.log.changes.isEmpty)
    }
}

@Test func aWrongTypeForEveryArgumentIsAnErrorThatNamesIt() {
    let person = amina()
    let id = person.id.uuidString
    let library = Library(people: [person])
    let cases: [(String, JSONValue, String)] = [
        ("find_people", ["words": 1], "words"),
        ("find_people", ["after": "5"], "after"),
        ("find_people", ["without_picture": "yes"], "without_picture"),
        ("add_person", ["name": 1], "name"),
        ("add_person", ["name": "Mei Tanaka", "role": 1], "role"),
        ("add_person", ["name": "Mei Tanaka", "organisation": false], "organisation"),
        ("add_person", ["name": "Mei Tanaka", "emails": "mei@example.org"], "emails"),
        ("add_person", ["name": "Mei Tanaka", "emails": [1]], "emails"),
        ("add_person", ["name": "Mei Tanaka", "phones": ["+44 20 7946 0000", 2]], "phones"),
        ("add_person", ["name": "Mei Tanaka", "linkedin": 1], "linkedin"),
        ("add_person", ["name": "Mei Tanaka", "group": 1], "group"),
        ("add_person", ["name": "Mei Tanaka", "another": "true"], "another"),
        ("write_note", ["person": 1, "text": "Tea"], "person"),
        ("write_note", ["person": .string(id), "text": 1], "text"),
        ("write_note", ["person": .string(id), "text": "Tea", "day": 20261206], "day"),
        ("set_follow_up", ["person": 1, "day": "2027-01-14"], "person"),
        ("set_follow_up", ["person": .string(id), "day": 20270114], "day"),
        ("set_follow_up", ["person": .string(id)], "day"),
        ("write_note", ["person": .string(id)], "text"),
        ("add_person", [:], "name"),
    ]
    for (tool, arguments, argument) in cases {
        let result = ask(tool, arguments, in: library)
        #expect(result.answer.isError, "\(tool) \(argument)")
        #expect(result.answer.text.contains(argument), "\(tool) \(argument): \(result.answer.text)")
        #expect(result.library == library && result.log.changes.isEmpty, "\(tool) \(argument)")
    }
}

@Test func aFullLogRefusesEveryToolThatAddsAndChangesNothing() {
    let person = amina()
    let library = Library(people: [person])
    var log = AssistantLog()
    for _ in 0..<AssistantLog.limit {
        log.add(AssistantChange(assistant: "Claude", personID: person.id, made: now, kind: .added))
    }
    #expect(log.isFull(in: library))
    for (tool, arguments) in [
        ("add_person", ["name": "Mei Tanaka"] as JSONValue),
        ("write_note", ["person": .string(person.id.uuidString), "text": "Tea"] as JSONValue),
        ("set_follow_up", ["person": .string(person.id.uuidString), "day": "2027-01-14"] as JSONValue),
        // Even a call that would fail anyway says the log is full, and changes nothing.
        ("write_note", ["person": "nobody", "text": "Tea"] as JSONValue),
    ] {
        let result = ask(tool, arguments, in: library, log: log)
        #expect(result.answer == AssistantAnswer(
            "The owner has 100 changes from assistants to look at. Ask them to open Allies and look, then go on.",
            isError: true))
        #expect(result.library == library && result.log == log, Comment(rawValue: tool))
    }
    // Finding people still works, and a picture call is left to the app, which fetches it.
    #expect(ask("find_people", in: library, log: log).answer.text.contains("Amina Okello"))
    let picture = ask("suggest_picture", ["person": .string(person.id.uuidString),
        "address": "https://baobab.example.org/amina.jpg"], in: library, log: log)
    #expect(picture.answer.isError)
    #expect(picture.library == library && picture.log == log)
}

@Test func deletingAPersonFreesRoomForAnotherNote() {
    let firstID = UUID(), secondID = UUID()
    let first = Person(
        id: firstID, name: "Amina Okello",
        history: (0..<50).map { index in
            Interaction(id: UUID(), day: day("2026-12-06"), text: "First note \(index)", kind: .note, created: now)
        },
        created: now
    )
    let second = Person(
        id: secondID, name: "Jonas Lindqvist",
        history: (0..<50).map { index in
            Interaction(id: UUID(), day: day("2026-12-06"), text: "Second note \(index)", kind: .note, created: now)
        },
        created: now
    )
    var library = Library(people: [first, second])
    var log = AssistantLog()
    for person in [first, second] {
        for entry in person.history {
            log.add(AssistantChange(
                assistant: "Claude", personID: person.id, made: now, kind: .note(entry.id, followUp: nil)))
        }
    }
    #expect(log.unseen == AssistantLog.limit)
    #expect(log.isFull(in: library))

    library.deletePerson(firstID, now: now)
    #expect(log.unseen == AssistantLog.limit, "Deleting a person does not mark the log as seen.")
    #expect(!log.isFull(in: library))
    let result = ask("write_note", ["person": .string(secondID.uuidString), "text": "Tea"],
        in: library, log: log)
    #expect(!result.answer.isError)
    #expect(result.library.person(secondID)?.history.count == 51)
    #expect(result.log.unseen == AssistantLog.limit + 1)
}

@Test func noAnswerEverHoldsSomethingPrivate() {
    let person = amina()
    let other = Person(
        name: "Jonas Lindqvist", emails: ["jonas@example.org"], phones: ["020 7946 0001"],
        linkedIn: "https://linkedin.com/in/jonas-lindqvist", birthday: Birthday(day: 4, month: 5, year: 1975),
        caresAbout: "Open source", promised: "Call back",
        history: [Interaction(day: day("2026-12-01"), text: "Promised a introduction to Mei", kind: .note, created: now)],
        created: now
    )
    let group = PersonGroup(name: "Funders", colour: .violet, modified: now)
    let library = Library(people: [person, other], groups: [group])
    let id = person.id.uuidString
    let privateWords = (library.people.flatMap(secrets)).filter { $0.count > 3 }

    let calls: [(String, JSONValue)] = [
        ("find_people", [:]),
        ("find_people", ["words": "Amina"]),
        ("find_people", ["words": "hedge"]),
        ("find_people", ["without_picture": true]),
        ("find_people", ["after": "wrong"]),
        ("find_people", ["unknown": 1]),
        ("add_person", ["name": "Mei Tanaka", "role": "Founder", "organisation": "Paper Mill",
            "emails": ["mei@example.org"], "phones": ["+44 20 7946 0958"],
            "linkedin": "https://linkedin.com/in/mei-tanaka", "group": "Funders"]),
        ("add_person", ["name": "Amina Okello"]),
        ("add_person", ["name": "Amina Okello", "another": true]),
        ("add_person", ["name": "Mei Tanaka", "group": "Nobody"]),
        ("add_person", ["name": "Mei Tanaka", "emails": ["amina@example.org", "bad"]]),
        ("add_person", ["name": "Mei Tanaka", "phones": ["+44 20 7946 0000", "bad"]]),
        ("add_person", ["name": "Mei Tanaka", "linkedin": "https://linkedin.com/in/amina-okello", "group": 1]),
        ("add_person", ["name": "Mei Tanaka", "emails": "amina@example.org"]),
        ("add_person", ["name": .string(String(repeating: "x", count: 201))]),
        ("write_note", ["person": .string(id), "text": "Tea and sympathy"]),
        ("write_note", ["person": .string(id), "text": "Worried about the hedge", "day": "2026-12-06"]),
        ("write_note", ["person": .string(id), "text": ""]),
        ("write_note", ["person": .string(id), "text": "Tea", "day": "2027-01-01"]),
        ("write_note", ["person": "nobody", "text": "amina@example.org"]),
        ("write_note", ["person": .string(id), "text": 1]),
        ("set_follow_up", ["person": .string(id), "day": "2027-01-14"]),
        ("set_follow_up", ["person": .string(id), "day": "2027-01-14"]),
        ("set_follow_up", ["person": "nobody", "day": "2027-01-14"]),
        ("set_follow_up", ["person": .string(id), "day": "2099-01-01"]),
        ("set_follow_up", ["person": .string(id), "day": 1]),
    ]
    var log = AssistantLog()
    for (tool, arguments) in calls {
        var changed = library
        var logForCall = log
        let answer = AssistantDesk.answer(call(tool, arguments), in: &changed, log: &logForCall, today: today, now: now)
        for word in privateWords {
            #expect(!answer.text.contains(word), "\(tool) leaked \(word): \(answer.text)")
        }
        // The log holds ids and days only, never the words of a note or an address.
        if let data = try? RecordCoding.encoder.encode(logForCall) {
            let stored = String(decoding: data, as: UTF8.self)
            for word in privateWords { #expect(!stored.contains(word), "\(tool) stored \(word)") }
        }
        if !answer.isError { log = logForCall }
    }
}

@Test func theDeskLeavesPicturesToTheApp() {
    let person = amina()
    var library = Library(people: [person])
    var log = AssistantLog()
    let answer = AssistantDesk.answer(
        call("suggest_picture", ["person": .string(person.id.uuidString),
                                 "address": "https://baobab.example.org/amina.jpg"]),
        in: &library, log: &log, today: today, now: now)
    #expect(answer.isError)
    #expect(library.people == [person] && log.changes.isEmpty)
}

@Test func whatIsLeftOutMayBeNullAndAGroupIsFoundInAnyCapitals() throws {
    let group = PersonGroup(name: "Climate  Funders", colour: .teal, order: 0)
    let result = ask("add_person", [
        "name": "Mei Tanaka", "role": .null, "emails": .null, "another": .null, "group": "climate funders",
    ], in: Library(groups: [group]))
    let saved = try #require(result.library.people.first)
    #expect(saved.groupID == group.id && saved.role.isEmpty && saved.emails.isEmpty)
    #expect(ask("add_person", ["name": .null], in: Library()).answer.isError)
}

@Test func aNameOfSymbolsIsOnlyTheSameAsItself() {
    let library = Library(people: [Person(name: "🙂", created: now)])
    #expect(!ask("add_person", ["name": "🌳"], in: library).answer.isError)
    #expect(ask("add_person", ["name": "🙂"], in: library).answer.isError)
}

@Test func everyListSaysWhatItHolds() {
    for tool in AssistantDesk.tools {
        for schema in tool.arguments.values where schema["type"] == "array" {
            #expect(schema["items"]?["type"] == "string")
        }
    }
}
