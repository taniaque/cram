import Foundation

public enum KindDetector {
    private struct Match {
        let kind: InteractionKind
        let range: Range<String.Index>
    }

    /// When one of these leads the note, a meal word later in the same clause wins: "Met Amina for lunch".
    private static let mealAfter = ["met", "meet", "meeting", "met up", "saw"]

    private static let patterns: [(NSRegularExpression, InteractionKind)] = [
        (try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:coffees?|lunch(?:es)?|dinners?|drinks?|breakfast|brunch|teas?|beers?|supper|wine|aperitif)(?![\p{L}\p{N}])"#, options: [.caseInsensitive]), .meal),
        (try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:call(?:s|ed|ing)?|phones?|phoned|phoning|video|zoom|rang|spoke|facetime|teams|whatsapp|google\s+meet)(?![\p{L}\p{N}])"#, options: [.caseInsensitive]), .call),
        (try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:email(?:s|ed|ing)?|e-mail(?:ed|ing)?|mail(?:ed|ing)?|wrote|replied|forwarded)(?![\p{L}\p{N}])"#, options: [.caseInsensitive]), .email),
        (try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:met|meetings?|meet|saw|met\s+up|visits?|visited|visiting|walk|together|workshop|conference|pitch|panel|event|demo|interviews?)(?![\p{L}\p{N}])"#, options: [.caseInsensitive]), .meeting)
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
        guard let first = matches.min(by: { a, b in
            if a.range.lowerBound != b.range.lowerBound { return a.range.lowerBound < b.range.lowerBound }
            return a.range.upperBound > b.range.upperBound
        }) else { return .note }
        if first.kind == .meeting, mealAfter.contains(String(text[first.range]).lowercased()),
           let meal = matches.first(where: {
               $0.kind == .meal && $0.range.lowerBound >= first.range.upperBound
                   && $0.range.lowerBound < text.clauseEnd(after: first.range.upperBound)
           }) {
            return meal.kind
        }
        return first.kind
    }
}

private extension String {
    /// Where the current clause ends: a comma or sentence break means the rest is a new thought.
    func clauseEnd(after start: Index) -> Index {
        guard let index = rangeOfCharacter(from: CharacterSet(charactersIn: ",.!?;\r\n"), range: start..<endIndex)?.lowerBound else { return endIndex }
        return index
    }
}
