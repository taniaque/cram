import Foundation

enum Text {
    private static let locale = Locale(identifier: "en")

    static func folded(_ text: String) -> String {
        text.folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: locale
        ).lowercased()
    }

    static func compare(_ left: String, _ right: String) -> ComparisonResult {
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
