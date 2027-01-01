import Foundation

/// The Model Context Protocol, spoken with one assistant: a line of JSON comes in, a line goes out.
/// It understands the version of July 2026, where each message stands for itself, and the ones
/// before it, which begin with `initialize`.
public struct AssistantConversation {
    static let version = "2026-07-28"
    static let olderVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
    private static let meta = "io.modelcontextprotocol/"

    private let appVersion: String
    private let instructions: String
    private let tools: [AssistantTool]
    private let deliver: (AssistantCall) -> AssistantAnswer
    /// From `initialize`. Newer assistants give their name with every message.
    private var assistant: String?

    public init(
        appVersion: String, instructions: String, tools: [AssistantTool],
        deliver: @escaping (AssistantCall) -> AssistantAnswer
    ) {
        self.appVersion = appVersion
        self.instructions = instructions
        self.tools = tools
        self.deliver = deliver
    }

    /// Nil when nothing is to be said, as after a notification.
    public mutating func answer(to line: String) -> String? {
        guard line.contains(where: { !$0.isWhitespace }) else { return nil }
        guard let message = try? JSONDecoder().decode(JSONValue.self, from: Data(line.utf8)) else {
            return Self.line(id: .null, failure: Failure(-32700, "This is not JSON."))
        }
        guard case .object(let fields) = message else {
            return Self.line(id: .null, failure: Failure(-32600, "Send one message at a time."))
        }
        guard let method = fields["method"]?.string else {
            // An answer to something Allies never asks.
            if fields["result"] != nil || fields["error"] != nil { return nil }
            return Self.line(id: Self.id(fields) ?? .null, failure: Failure(-32600, "The message has no method."))
        }
        guard let id = Self.id(fields) else { return nil }
        do {
            return Self.line(id: id, result: try result(method, fields["params"] ?? [:]))
        } catch {
            return Self.line(id: id, failure: error)
        }
    }

    private mutating func result(_ method: String, _ params: JSONValue) throws(Failure) -> JSONValue {
        let server: JSONValue = ["name": "allies", "title": "Allies", "version": .string(appVersion)]
        if method == "initialize" {
            assistant = Self.name(params["clientInfo"]) ?? assistant
            let asked = params["protocolVersion"]?.string ?? ""
            return [
                "protocolVersion": .string(Self.olderVersions.contains(asked) ? asked : Self.olderVersions[0]),
                "capabilities": ["tools": [:]], "serverInfo": server, "instructions": .string(instructions),
            ]
        }

        let about = params["_meta"]
        let asked = about?[Self.meta + "protocolVersion"]
        let isNewer = asked != nil || method == "server/discover"
        if isNewer {
            guard let asked = asked?.string, case .object? = about?[Self.meta + "clientCapabilities"] else {
                throw Failure(-32602, "The message must name its protocol version and client capabilities.")
            }
            guard asked == Self.version else {
                throw Failure(-32022, "Unsupported protocol version", [
                    "supported": [.string(Self.version)], "requested": .string(asked),
                ])
            }
        }
        // The newer version wants to know with each answer who gave it and how long it holds.
        func complete(_ fields: [String: JSONValue], holds: Bool = false) -> JSONValue {
            guard isNewer else { return .object(fields) }
            var fields = fields
            fields["resultType"] = "complete"
            fields["_meta"] = [Self.meta + "serverInfo": server]
            if holds { fields["ttlMs"] = 0; fields["cacheScope"] = "private" }
            return .object(fields)
        }

        switch method {
        case "server/discover":
            return complete([
                "supportedVersions": [.string(Self.version)], "capabilities": ["tools": [:]],
                "instructions": .string(instructions),
            ], holds: true)
        case "ping" where !isNewer:
            return [:]
        case "tools/list":
            return complete(["tools": .array(tools.map(\.json))], holds: true)
        case "tools/call":
            guard let name = params["name"]?.string, tools.contains(where: { $0.name == name }) else {
                throw Failure(-32602, "Allies has no tool with this name.")
            }
            let arguments = params["arguments"] ?? [:]
            guard case .object = arguments else { throw Failure(-32602, "The arguments must be an object.") }
            let answer = deliver(AssistantCall(
                assistant: Self.name(about?[Self.meta + "clientInfo"]) ?? assistant ?? "An assistant",
                tool: name, arguments: arguments
            ))
            return complete([
                "content": [["type": "text", "text": .string(answer.text)]], "isError": .bool(answer.isError),
            ])
        default:
            throw Failure(-32601, "Allies does not know this method.")
        }
    }

    private struct Failure: Error {
        let code: Int
        let message: String
        let data: JSONValue?

        init(_ code: Int, _ message: String, _ data: JSONValue? = nil) {
            self.code = code
            self.message = message
            self.data = data
        }
    }

    private static func id(_ fields: [String: JSONValue]) -> JSONValue? {
        switch fields["id"] {
        case .some(.string(let id)): .string(id)
        case .some(.int(let id)): .int(id)
        default: nil
        }
    }

    /// The Claude apps give a name for programs rather than for people.
    private static let knownNames = ["claude-ai": "Claude", "claude-code": "Claude Code"]

    /// The name an assistant gives itself, short enough to show and on one line.
    private static func name(_ info: JSONValue?) -> String? {
        let given = info?["title"]?.string ?? info?["name"]?.string ?? ""
        let words = given.components(separatedBy: .controlCharacters).joined(separator: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return words.isEmpty ? nil : knownNames[words] ?? String(words.prefix(40))
    }

    private static func line(id: JSONValue, result: JSONValue) -> String {
        line(["jsonrpc": "2.0", "id": id, "result": result])
    }

    private static func line(id: JSONValue, failure: Failure) -> String {
        var error: [String: JSONValue] = ["code": .int(failure.code), "message": .string(failure.message)]
        error["data"] = failure.data
        return line(["jsonrpc": "2.0", "id": id, "error": .object(error)])
    }

    private static func line(_ message: JSONValue) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // Everything in `message` can be written as JSON.
        return (try? encoder.encode(message)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }
}
