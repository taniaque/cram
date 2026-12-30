import Foundation

public enum KindDetector {
    private struct Match {
        let kind: InteractionKind
        let range: Range<String.Index>
    }

    private static let patterns: [(NSRegularExpression, InteractionKind)] = [
        (try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:coffee|lunch|dinner|drinks|drink|breakfast|brunch|tea|beer)(?![\p{L}\p{N}])"#, options: [.caseInsensitive]), .meal),
        (try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:call|called|phone|phoned|video|zoom|rang|spoke)(?![\p{L}\p{N}])"#, options: [.caseInsensitive]), .call),
        (try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:email|emailed|e-mail|mail|mailed|wrote)(?![\p{L}\p{N}])"#, options: [.caseInsensitive]), .email),
        (try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:met|meeting|met[ \t]+up|visit|visited|walk|together|workshop|conference)(?![\p{L}\p{N}])"#, options: [.caseInsensitive]), .meeting)
    ]

    public static func detect(_ text: String) -> InteractionKind {
        let text = FollowUpParser.withoutFollowUp(text)
        let range = NSRange(text.startIndex..., in: text)
        let matches = patterns.flatMap { regex, kind -> [Match] in
            return regex.matches(in: text, range: range).compactMap { match in
                guard let range = Range(match.range, in: text) else { return nil }
                return Match(kind: kind, range: range)
            }
        }
        return matches.min { a, b in
            if a.range.lowerBound != b.range.lowerBound { return a.range.lowerBound < b.range.lowerBound }
            return a.range.upperBound > b.range.upperBound
        }?.kind ?? .note
    }
}
