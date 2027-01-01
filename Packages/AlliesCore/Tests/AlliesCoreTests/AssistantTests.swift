import Foundation
import Testing
@testable import AlliesCore

private let fixed = Date(timeIntervalSince1970: 1_790_000_000)
private let meta = """
    "_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientInfo":\
    {"name":"claude","title":"Claude"},"io.modelcontextprotocol/clientCapabilities":{}}
    """
private let hello = """
    {"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},\
    "clientInfo":{"name":"older assistant","version":"1"}}}
    """

/// Repeats what it is asked, so that a test sees what reaches Allies.
private func conversation() -> AssistantConversation {
    AssistantConversation(appVersion: "0.1.0", instructions: "Be kind.", tools: AssistantDesk.tools) { call in
        AssistantAnswer("\(call.assistant) \(call.tool) \(call.arguments["words"]?.string ?? "-")")
    }
}

private func json(_ line: String?) throws -> JSONValue {
    let line = try #require(line)
    #expect(!line.contains("\n"))
    return try JSONDecoder().decode(JSONValue.self, from: Data(line.utf8))
}

// MARK: The protocol

@Test func anOlderAssistantShakesHandsAndCalls() throws {
    var talk = conversation()
    let welcome = try json(talk.answer(to: hello))
    #expect(welcome["id"] == 0)
    #expect(welcome["result"]?["protocolVersion"] == "2025-06-18")
    #expect(welcome["result"]?["serverInfo"]?["name"] == "allies")
    #expect(welcome["result"]?["instructions"] == "Be kind.")
    #expect(talk.answer(to: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
    #expect(try json(talk.answer(to: #"{"jsonrpc":"2.0","id":1,"method":"ping"}"#))["result"] == [:])

    let list = try json(talk.answer(to: #"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#))
    #expect(list["result"]?["tools"]?.array?.first?["name"] == "find_people")
    #expect(list["result"]?["resultType"] == nil)

    let call = try json(talk.answer(to: """
        {"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"find_people","arguments":{"words":"Amina"}}}
        """))
    #expect(call["result"]?["content"]?.array?.first?["text"] == "older assistant find_people Amina")
    #expect(call["result"]?["isError"] == false)
}

@Test func anUnknownOlderVersionIsOfferedTheNewestOfThem() throws {
    var talk = conversation()
    let line = hello.replacingOccurrences(of: "2025-06-18", with: "2030-01-01")
    #expect(try json(talk.answer(to: line))["result"]?["protocolVersion"] == "2025-11-25")
}

@Test func aNewerAssistantNeedsNoHandshake() throws {
    var talk = conversation()
    let found = try json(talk.answer(to: #"{"jsonrpc":"2.0","id":"a","method":"server/discover","params":{\#(meta)}}"#))
    #expect(found["id"] == "a")
    #expect(found["result"]?["supportedVersions"] == ["2026-07-28"])
    #expect(found["result"]?["resultType"] == "complete")

    let list = try json(talk.answer(to: #"{"jsonrpc":"2.0","id":"b","method":"tools/list","params":{\#(meta)}}"#))
    #expect(list["result"]?["resultType"] == "complete")
    #expect(list["result"]?["cacheScope"] == "private")
    #expect(list["result"]?["ttlMs"] == 0)

    let call = try json(talk.answer(to: """
        {"jsonrpc":"2.0","id":"c","method":"tools/call","params":{"name":"find_people","arguments":{"words":"Mei"},\(meta)}}
        """))
    #expect(call["result"]?["content"]?.array?.first?["text"] == "Claude find_people Mei")
    #expect(call["result"]?["_meta"]?["io.modelcontextprotocol/serverInfo"]?["title"] == "Allies")
}

@Test func aVersionAlliesDoesNotKnowIsNamed() throws {
    var talk = conversation()
    let line = #"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{\#(meta)}}"#
    let answer = try json(talk.answer(to: line.replacingOccurrences(of: "2026-07-28", with: "2031-05-05")))
    #expect(answer["error"]?["code"] == -32022)
    #expect(answer["error"]?["data"] == ["supported": ["2026-07-28"], "requested": "2031-05-05"])
}

private let mistakes: [(line: String, code: Int)] = [
    ("Coffee with Amina", -32700),
    ("{\"jsonrpc\":", -32700),
    ("[]", -32600),
    (#"[{"jsonrpc":"2.0","id":1,"method":"ping"}]"#, -32600),
    (#"{"jsonrpc":"2.0","id":1}"#, -32600),
    (#"{"jsonrpc":"2.0","id":1,"method":"resources/list"}"#, -32601),
    (#"{"jsonrpc":"2.0","id":1,"method":"server/discover"}"#, -32602),
    (#"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28"}}}"#, -32602),
    (#"{"jsonrpc":"2.0","id":1,"method":"tools/call"}"#, -32602),
    (#"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"delete_everybody"}}"#, -32602),
    (#"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"find_people","arguments":[1]}}"#, -32602),
]

@Test(arguments: mistakes) func aMistakeIsNamedAndNothingIsDone(line: String, code: Int) throws {
    var talk = AssistantConversation(appVersion: "1", instructions: "", tools: AssistantDesk.tools) { _ in
        Issue.record("nothing should reach Allies")
        return AssistantAnswer("")
    }
    #expect(try json(talk.answer(to: line))["error"]?["code"] == .int(code))
}

@Test(arguments: [
    "", "   ", "\r", #"{"jsonrpc":"2.0","id":1,"result":{}}"#, #"{"jsonrpc":"2.0","method":"tools/call","params":{}}"#,
]) func someLinesNeedNoAnswer(line: String) {
    var talk = conversation()
    #expect(talk.answer(to: line) == nil)
}

@Test(arguments: [("Claude\\nis allowed", "Claude is allowed"), ("", "An assistant"), ("🙂", "🙂"), ("claude-ai", "Claude")])
func anAssistantsNameStaysOnOneShortLine(given: String, shown: String) throws {
    var talk = conversation()
    _ = talk.answer(to: hello.replacingOccurrences(of: "older assistant", with: given))
    let call = try json(talk.answer(to: #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"find_people"}}"#))
    #expect(call["result"]?["content"]?.array?.first?["text"]?.string == "\(shown) find_people -")
    _ = talk.answer(to: hello.replacingOccurrences(of: "older assistant", with: String(repeating: "x", count: 5000)))
    let long = try json(talk.answer(to: #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"find_people"}}"#))
    #expect(long["result"]?["content"]?.array?.first?["text"]?.string == String(repeating: "x", count: 40) + " find_people -")
}

// MARK: The mailbox

private func mailbox() throws -> AssistantMailbox {
    let box = AssistantMailbox(folder: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    try box.open()
    return box
}

private let call = AssistantCall(assistant: "Claude", tool: "find_people", arguments: ["words": "Amina"])

@Test func aCallAndItsAnswerPassThroughTheMailboxAndLeaveNothingBehind() throws {
    let box = try mailbox()
    defer { try? FileManager.default.removeItem(at: box.folder) }
    let first = try box.post(call, now: fixed)
    let second = try box.post(call, now: fixed.addingTimeInterval(-1))
    #expect(box.answer(to: first) == nil)
    let letters = box.take(now: fixed)
    #expect(letters.map(\.id) == [second, first])
    #expect(letters.allSatisfy { $0.call == call })
    #expect(box.take(now: fixed).isEmpty)

    try box.reply(AssistantAnswer("Amina Okello"), to: first)
    #expect(box.answer(to: second) == nil)
    #expect(box.answer(to: first) == AssistantAnswer("Amina Okello"))
    #expect(box.answer(to: first) == nil)
    #expect(try FileManager.default.contentsOfDirectory(atPath: box.folder.path).isEmpty)
}

@Test func onlyTheOwnerCanReadALetter() throws {
    let box = try mailbox()
    defer { try? FileManager.default.removeItem(at: box.folder) }
    let id = try box.post(call, now: fixed)
    func rights(_ path: String) throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int
    }
    #expect(try rights(box.folder.path) == 0o700)
    #expect(try rights(box.folder.appendingPathComponent("\(id.uuidString).call").path) == 0o600)
}

@Test func aCallTakenBackIsNeverDone() throws {
    let box = try mailbox()
    defer { try? FileManager.default.removeItem(at: box.folder) }
    let id = try box.post(call, now: fixed)
    #expect(box.withdraw(id))
    #expect(box.take(now: fixed).isEmpty)
    let taken = try box.post(call, now: fixed)
    #expect(box.take(now: fixed).count == 1)
    #expect(!box.withdraw(taken))
}

@Test func oldCallsAndOddFilesAreThrownAway() throws {
    let box = try mailbox()
    defer { try? FileManager.default.removeItem(at: box.folder) }
    _ = try box.post(call, now: fixed.addingTimeInterval(-3600))
    try Data("not a letter".utf8).write(to: box.folder.appendingPathComponent("odd.call"))
    try box.reply(AssistantAnswer("Nobody fetched this"), to: UUID())
    #expect(box.take(now: fixed).isEmpty)
    // The answer is written now, by the real clock, so it is old an hour from now.
    #expect(box.take(now: Date().addingTimeInterval(3600)).isEmpty)
    #expect(try FileManager.default.contentsOfDirectory(atPath: box.folder.path).isEmpty)
}

// MARK: The desk

private func ask(_ arguments: JSONValue, _ library: Library) -> AssistantAnswer {
    var library = library
    var log = AssistantLog()
    return AssistantDesk.answer(
        AssistantCall(assistant: "Claude", tool: "find_people", arguments: arguments),
        in: &library, log: &log, today: CalendarDay(fixed), now: fixed)
}

@Test func findingPeopleGivesNamesAndNothingPrivate() {
    let group = PersonGroup(name: "Funders", colour: .violet, order: 0)
    let amina = Person(
        name: "Amina Okello", role: "Director", organisation: "Baobab Growth Fund", emails: ["amina@example.org"],
        groupID: group.id, caresAbout: "Patient capital", promised: "Send the figures",
        history: [Interaction(day: CalendarDay("2026-12-06")!, text: "Worried about the hedge", kind: .call, created: fixed)],
        created: fixed)
    let jose = Person(name: "José\nÅström", created: fixed)
    let library = Library(people: [jose, amina], groups: [group])

    let one = ask(["words": "okello BAOBAB"], library)
    #expect(one.text == "1 of 1 people\n\(amina.id.uuidString): Amina Okello, Director, Baobab Growth Fund, group Funders")
    #expect(ask(["words": "jose astrom"], library).text == "1 of 1 people\n\(jose.id.uuidString): José Åström")
    let all = ask([:], library)
    #expect(all.text.hasPrefix("2 of 2 people\n\(amina.id.uuidString)"))
    for secret in ["example.org", "capital", "figures", "hedge"] { #expect(!all.text.contains(secret)) }
    #expect(ask(["words": "hedge"], library).text == "Nobody in Allies fits.")
    #expect(ask([:], Library()).text == "There is nobody in Allies yet.")
}

@Test func aLongListComesInParts() {
    let library = Library(people: (10..<70).map { Person(name: "Person \($0)", created: fixed) })
    #expect(ask([:], library).text.hasPrefix("25 of 60 people\n"))
    let rest = ask(["after": 50], library).text
    #expect(rest.hasPrefix("10 of 60 people\n") && rest.contains("Person 60"))
    #expect(ask(["after": 999], library).text.hasPrefix("0 of 60 people"))
    #expect(ask(["after": -5], library).text.hasPrefix("25 of 60 people"))
}
