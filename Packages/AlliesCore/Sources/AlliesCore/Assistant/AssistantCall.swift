import Foundation

/// One thing an assistant asks Allies to do.
public struct AssistantCall: Hashable, Codable, Sendable {
    /// The name the assistant gives itself. Nobody has checked it.
    public let assistant: String
    public let tool: String
    public let arguments: JSONValue

    public init(assistant: String, tool: String, arguments: JSONValue) {
        self.assistant = assistant
        self.tool = tool
        self.arguments = arguments
    }
}

/// What Allies says back, in words the assistant reads.
public struct AssistantAnswer: Hashable, Codable, Sendable {
    public let text: String
    /// Nothing was changed or found, and `text` says why.
    public let isError: Bool

    public init(_ text: String, isError: Bool = false) {
        self.text = text
        self.isError = isError
    }
}

/// Something an assistant can ask for, as it is described to the assistant.
public struct AssistantTool: Hashable, Sendable {
    public let name: String
    public let title: String
    public let description: String
    /// The arguments, each as a piece of JSON Schema.
    public let arguments: [String: JSONValue]
    public let required: [String]
    public let onlyReads: Bool

    public init(
        name: String, title: String, description: String, arguments: [String: JSONValue] = [:],
        required: [String] = [], onlyReads: Bool = false
    ) {
        self.name = name
        self.title = title
        self.description = description
        self.arguments = arguments
        self.required = required
        self.onlyReads = onlyReads
    }

    var json: JSONValue {
        [
            "name": .string(name),
            "title": .string(title),
            "description": .string(description),
            "inputSchema": [
                "type": "object", "properties": .object(arguments), "required": .array(required.map { .string($0) }),
                "additionalProperties": false,
            ],
            "annotations": [
                "title": .string(title), "readOnlyHint": .bool(onlyReads), "destructiveHint": false,
                "openWorldHint": false,
            ],
        ]
    }
}
