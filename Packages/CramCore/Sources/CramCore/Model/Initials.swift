/// The one or two letters shown in a person's circle: first and last word of the name.
public enum Initials {
    public static func from(_ name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace)
        guard let first = words.first?.first else { return "?" }
        guard words.count > 1, let last = words.last?.first else { return capital(first) }
        return capital(first) + capital(last)
    }

    /// One letter, even where the capital form is two, as with "ß".
    private static func capital(_ letter: Character) -> String {
        String(letter.uppercased().prefix(1))
    }
}
