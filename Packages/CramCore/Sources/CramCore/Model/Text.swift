import Foundation

enum Text {
    private static let locale = Locale(identifier: "en")

    static func folded(_ text: String) -> String {
        // Most names hold plain letters only, and the full folding takes many times as long.
        if text.utf8.allSatisfy({ $0 < 0x80 }) { return text.lowercased() }
        return text.folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: locale
        ).lowercased()
    }

    static func compare(_ left: String, _ right: String) -> ComparisonResult {
        quickly(left, right) ?? slowly(left, right)
    }

    /// The order as far as the first difference settles it: two plain letters, or a letter and a
    /// space. Lists of thousands are sorted after every change, and comparing in full is slow.
    static func quickly(_ left: String, _ right: String) -> ComparisonResult? {
        for (a, b) in zip(left.utf8, right.utf8) where a != b {
            guard let a = rank(a), let b = rank(b) else { return nil }
            if a != b { return a < b ? .orderedAscending : .orderedDescending }
        }
        return nil
    }

    /// Capitals count as small letters and a space comes before every letter.
    private static func rank(_ byte: UInt8) -> UInt8? {
        switch byte {
        case 0x20, 0x61...0x7A: byte
        case 0x41...0x5A: byte + 0x20
        default: nil
        }
    }

    static func slowly(_ left: String, _ right: String) -> ComparisonResult {
        let comparison = left.compare(
            right, options: [.numeric, .caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: locale
        )
        if comparison != .orderedSame { return comparison }
        let foldedLeft = folded(left)
        let foldedRight = folded(right)
        if foldedLeft != foldedRight { return foldedLeft < foldedRight ? .orderedAscending : .orderedDescending }
        if left == right { return .orderedSame }
        return left < right ? .orderedAscending : .orderedDescending
    }
}
