import Foundation

/// For spreadsheets: a byte order mark so Excel reads accents correctly, CRLF, quoting per RFC 4180.
public enum CSVExport {
    public static func people(_ people: [Person], groups: [PersonGroup]) -> String {
        let header = ["Name", "Role", "Organisation", "Emails", "Phones", "LinkedIn", "Group", "Tags", "Follow up", "Cares about", "You promised", "Last contact"]
        let groupNames = Dictionary(groups.map { ($0.id, $0) }, uniquingKeysWith: { current, incoming in
            incoming.modified > current.modified ? incoming : current
        }).mapValues(\.name)
        let rows = people.filter { $0.deleted == nil }.sorted { nameFirst($0.name, $1.name) }.map { person -> [String] in
            [
                person.name,
                person.role,
                person.organisation,
                person.emails.joined(separator: "; "),
                person.phones.joined(separator: "; "),
                person.linkedIn,
                person.groupID.flatMap { groupNames[$0] } ?? "",
                person.tags.joined(separator: "; "),
                person.followUp.map { $0.description } ?? "",
                person.caresAbout,
                person.promised,
                person.lastInteraction.map { $0.day.description } ?? "",
            ]
        }
        return csv(header: header, rows: rows)
    }

    /// One row per interaction across all people, newest first.
    public static func history(_ people: [Person]) -> String {
        let header = ["Date", "Name", "Organisation", "Type", "Note"]
        let entries = people.filter { $0.deleted == nil }.flatMap { person in
            person.history.map { (person, $0) }
        }.sorted { Interaction.newestFirst($0.1, $1.1) }
        let rows = entries.map { person, interaction in
            [interaction.day.description, person.name, person.organisation, typeName(interaction.kind), interaction.text]
        }
        return csv(header: header, rows: rows)
    }

    private static func typeName(_ kind: InteractionKind) -> String {
        switch kind {
        case .call: "Call"
        case .meal: "Meal"
        case .email: "Email"
        case .meeting: "Meeting"
        case .note: "Note"
        }
    }

    private static func csv(header: [String], rows: [[String]]) -> String {
        let lines = ([header] + rows).map { $0.map(field).joined(separator: ",") }
        return "\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n"
    }

    private static func field(_ value: String) -> String {
        let safe = formulaSafe(value)
        if safe.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return safe
    }

    /// A spreadsheet would run a value like "=1+1" as a formula, so it gets a leading apostrophe.
    /// A phone number stays as it is.
    private static func formulaSafe(_ value: String) -> String {
        guard let first = value.first, "=+-@\t\r".contains(first) else { return value }
        if isPhoneNumber(value) { return value }
        return "'" + value
    }

    /// Only a leading plus makes it a phone number; "-5" is still formula-like.
    private static func isPhoneNumber(_ value: String) -> Bool {
        guard value.hasPrefix("+") else { return false }
        let rest = value.dropFirst()
        guard !rest.isEmpty, rest.allSatisfy({ $0.isNumber || " ()-.".contains($0) }) else { return false }
        return rest.contains { $0.isNumber }
    }

    private static func nameFirst(_ a: String, _ b: String) -> Bool {
        let foldedA = a.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let foldedB = b.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return foldedA != foldedB ? foldedA < foldedB : a < b
    }
}
