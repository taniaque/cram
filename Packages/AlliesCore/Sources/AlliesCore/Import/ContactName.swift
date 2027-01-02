import Foundation

/// A whole name from the parts of a Contacts card or a LinkedIn row.
public enum ContactName {
    /// A name written in Chinese, Japanese or Korean has the family name first and no space.
    public static func full(given: String, middle: String = "", family: String, suffix: String = "") -> String {
        let given = clean(given), middle = clean(middle), family = clean(family)
        let eastAsian = !family.isEmpty && (given + middle + family).unicodeScalars.allSatisfy(isEastAsian)
            && family.unicodeScalars.contains { !isKana($0) }
        let name = eastAsian
            ? family + given + middle
            : [given, middle, family].filter { !$0.isEmpty }.joined(separator: " ")
        let ending = clean(suffix)
        let key = ending.lowercased().replacingOccurrences(of: ".", with: "")
        // A suffix on its own is not a name, and a qualification such as "PhD" is no part of one.
        guard !name.isEmpty, ImportKeys.nameSuffixes.contains(key) else { return name }
        return name + " " + ending
    }

    private static func clean(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Chinese characters, Korean letters and the two Japanese syllable scripts.
    private static func isEastAsian(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3005, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x20000...0x3FFFF, 0xAC00...0xD7A3: true
        default: isKana(scalar)
        }
    }

    /// Names from abroad are written in these alone, in their own order.
    private static func isKana(_ scalar: Unicode.Scalar) -> Bool { (0x3040...0x30FF).contains(scalar.value) }
}
