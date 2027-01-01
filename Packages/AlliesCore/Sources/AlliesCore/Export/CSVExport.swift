import Foundation

/// For spreadsheets: a byte order mark so Excel reads accents correctly, CRLF, quoting per RFC 4180.
public enum CSVExport {
    public static func people(_ people: [Person], groups: [PersonGroup]) -> String {
        let header = ["Name", "Role", "Organisation", "Emails", "Phones", "LinkedIn", "Birthday", "Group", "Tags", "Follow up", "Not suggested", "Rhythm", "Cares about", "You promised", "Family", "Met through", "No reply since", "Last contact"]
        let groupNames = Dictionary(groups.map { ($0.id, $0) }, uniquingKeysWith: { current, incoming in
            incoming.modified > current.modified ? incoming : current
        }).mapValues(\.name)
        let living = people.filter { $0.deleted == nil }
        let names = names(of: living)
        let familyIndex = FamilyIndex(people: living)
        let rows = living.sorted { Text.compare($0.name, $1.name) == .orderedAscending }.map { person -> [String] in
            [
                person.name,
                person.role,
                person.organisation,
                person.emails.joined(separator: "; "),
                person.phones.joined(separator: "; "),
                person.linkedIn,
                person.birthday.map { $0.description } ?? "",
                person.groupID.flatMap { groupNames[$0] } ?? "",
                person.tags.joined(separator: "; "),
                person.followUp.map { $0.description } ?? "",
                person.isQuiet ? "Yes" : "",
                person.rhythm.map { $0.title } ?? "",
                person.caresAbout,
                person.promised,
                Self.familyCell(familyIndex.entries(for: person.id)),
                person.metThrough.map { name(of: $0, names) } ?? "",
                person.noReplySince.map { $0.description } ?? "",
                person.lastInteraction.map { $0.day.description } ?? "",
            ]
        }
        return csv(header: header, rows: rows)
    }

    /// "Leo (child, 2025-11-03); Jonas Lindqvist (partner)": the person's own members and the
    /// links that point at them, not the children seen through a partner.
    private static func familyCell(_ entries: [FamilyEntry]) -> String {
        entries.filter { $0.through == nil }.map { entry in
            var parts = [entry.relation.rawValue]
            if let birthday = entry.member.birthday { parts.append(birthday.description) }
            if !entry.member.note.isEmpty { parts.append(entry.member.note) }
            return "\(entry.name) (\(parts.joined(separator: ", ")))"
        }.joined(separator: "; ")
    }

    private static func names(of living: [Person]) -> [Person.ID: String] {
        Dictionary(living.map { ($0.id, $0.name) }, uniquingKeysWith: { _, latest in latest })
    }

    private static func name(of link: PersonLink, _ names: [Person.ID: String]) -> String {
        link.personID.flatMap { names[$0] } ?? link.name
    }

    /// One row per interaction across all people, newest first. An introduction appears in each
    /// history, with the names it links to.
    public static func history(_ people: [Person]) -> String {
        let header = ["Date", "Name", "Organisation", "Type", "Note", "Introduced to", "Reply"]
        let living = people.filter { $0.deleted == nil }
        let names = names(of: living)
        let entries = living.flatMap { person in
            person.history.map { (person, $0) }
        }.sorted { Interaction.newestFirst($0.1, $1.1) }
        let rows = entries.map { person, interaction in
            [
                interaction.day.description, person.name, person.organisation,
                interaction.kind.rawValue.capitalized, interaction.text,
                interaction.introduced.map { name(of: $0, names) }.joined(separator: ", "),
                interaction.noReply ? "No reply" : "",
            ]
        }
        return csv(header: header, rows: rows)
    }

    /// One row per introduction, newest first, made by the owner or for them.
    public static func introductions(_ people: [Person]) -> String {
        csv(header: ["Date", "Introduced by", "Person", "Introduced to", "Note"], rows: Introductions.all(people).map {
            [$0.day?.description ?? "", $0.introducer?.name ?? "You", $0.person.name, $0.to?.name ?? "You", $0.note]
        })
    }

    private static func csv(header: [String], rows: [[String]]) -> String {
        let phones = header.firstIndex(of: "Phones")
        let lines = ([header] + rows).map { row in
            row.enumerated().map { field($0.element, isPhone: $0.offset == phones) }.joined(separator: ",")
        }
        return "\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n"
    }

    private static func field(_ value: String, isPhone: Bool = false) -> String {
        let safe = formulaSafe(value, isPhone: isPhone)
        // Scalars, because a Windows line break is a single Character that equals neither of its halves.
        if safe.unicodeScalars.contains(where: { ",\"\n\r".unicodeScalars.contains($0) }) {
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return safe
    }

    /// A spreadsheet would run a value like "=1+1" as a formula, so it gets a leading apostrophe.
    /// A phone number stays as it is.
    private static func formulaSafe(_ value: String, isPhone: Bool) -> String {
        guard let first = value.first, "=+-@\t\r".contains(first) else { return value }
        if isPhone, isPhoneNumber(value) { return value }
        return "'" + value
    }

    /// Only a leading plus makes it a phone number; "-5" is still formula-like.
    private static func isPhoneNumber(_ value: String) -> Bool {
        guard value.hasPrefix("+") else { return false }
        let rest = value.dropFirst()
        guard !rest.isEmpty, rest.allSatisfy({ $0.isNumber || " ()-.".contains($0) }) else { return false }
        return rest.contains { $0.isNumber }
    }
}
