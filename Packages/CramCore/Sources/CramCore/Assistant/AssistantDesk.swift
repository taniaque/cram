import Foundation

/// What assistants can ask for, and what Cram does then. Only names, roles, organisations and groups
/// ever leave: never a note, a promise, a birthday, an email address or a phone number.
public enum AssistantDesk {
    /// As many people as one answer holds.
    static let page = 25

    public static let instructions = """
        Cram is the owner's private address book for keeping in touch. Look somebody up with find_people \
        before you add them. If several people fit a name, ask the owner which one they mean.
        """

    public static let tools: [AssistantTool] = [
        AssistantTool(
            name: "find_people", title: "Find people",
            description: """
                Finds people in Cram by name, role or organisation and gives their id, name, role, \
                organisation and group. Without words it lists everybody, \(page) at a time.
                """,
            arguments: [
                "words": ["type": "string", "description": "A name, role or organisation, or parts of them."],
                "after": ["type": "integer", "description": "How many people to skip, to see the next ones."],
            ],
            onlyReads: true
        ),
    ]

    /// Does what was asked in `library` and says what came of it.
    public static func answer(_ call: AssistantCall, in library: inout Library, now: Date) -> AssistantAnswer {
        switch call.tool {
        case "find_people": findPeople(call.arguments, in: library)
        default: AssistantAnswer("Cram has no tool with this name.", isError: true)
        }
    }

    private static func findPeople(_ arguments: JSONValue, in library: Library) -> AssistantAnswer {
        let words = Text.folded(arguments["words"]?.string ?? "").split(whereSeparator: \.isWhitespace)
        let found = library.people.filter { person in
            let about = Text.folded("\(person.name) \(person.role) \(person.organisation)")
            return words.allSatisfy { about.contains($0) }
        }.sorted { Text.compare($0.name, $1.name) == .orderedAscending }
        guard !found.isEmpty else {
            return AssistantAnswer(library.people.isEmpty ? "There is nobody in Cram yet." : "Nobody in Cram fits.")
        }
        let shown = found.dropFirst(max(0, arguments["after"]?.int ?? 0)).prefix(page)
        let lines = shown.map { person -> String in
            var parts = [person.name, person.role, person.organisation].filter { !$0.isEmpty }
            if let group = library.group(person.groupID) { parts.append("group \(group.name)") }
            // One line each, whatever somebody has put into a name.
            return "\(person.id.uuidString): " + parts.joined(separator: ", ")
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        return AssistantAnswer("\(shown.count) of \(found.count) people\n" + lines.joined(separator: "\n"))
    }
}
