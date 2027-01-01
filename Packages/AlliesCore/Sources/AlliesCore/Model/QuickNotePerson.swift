import Foundation

public enum QuickNotePerson {
    /// Picks a person only when the typed name cannot refer to anyone else in the library.
    public static func match(for name: String, in people: [Person]) -> Person? {
        let folded = Text.folded(name.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !folded.isEmpty else { return nil }
        let active = people.filter { $0.deleted == nil }
        let exact = active.filter {
            Text.folded($0.name.trimmingCharacters(in: .whitespacesAndNewlines)) == folded
        }
        if exact.count == 1 { return exact[0] }
        guard exact.isEmpty else { return nil }
        let first = active.filter {
            Text.folded($0.firstName.trimmingCharacters(in: .whitespacesAndNewlines)) == folded
        }
        guard first.count == 1, let person = first.first else { return nil }
        let ambiguous = active.contains {
            return $0.id != person.id
                && (Text.folded($0.name).hasPrefix(folded) || Text.folded($0.firstName).hasPrefix(folded))
        }
        return ambiguous ? nil : person
    }
}
