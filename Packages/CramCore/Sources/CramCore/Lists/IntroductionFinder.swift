import Foundation

/// A name in a note that reads as an introduction.
public struct IntroductionMatch: Equatable, Sendable {
    /// The words understood as the name.
    public let phrase: String
    /// One person when it is clear, several when the name fits more than one.
    public let candidates: [Person]
    /// Where the name stands in the note.
    public let range: Range<String.Index>

    public init(phrase: String, candidates: [Person], range: Range<String.Index>) {
        self.phrase = phrase
        self.candidates = candidates
        self.range = range
    }
}

/// Finds the people a note introduces, looking only after words that tell of an introduction,
/// so an ordinary word that happens to be a name is not taken for one.
public enum IntroductionFinder {
    public static func find(in text: String, on page: Person, people: [Person]) -> [IntroductionMatch] {
        let living = people.filter { $0.deleted == nil && $0.id != page.id }
        guard !living.isEmpty else { return [] }
        // Each folded name variant to the people it fits, so a name shared by several is one match.
        var variants: [String: [Person]] = [:]
        var mostWords = 1
        for person in living {
            let words = person.name.split(whereSeparator: \.isWhitespace).map(String.init)
            guard let first = words.first else { continue }
            var names: Set<String> = [words.joined(separator: " "), first]
            if words.count > 1 { names.insert(words.last!) }
            for name in names {
                let folded = Text.folded(name)
                guard !folded.isEmpty else { continue }
                if !variants[folded, default: []].contains(where: { $0.id == person.id }) {
                    variants[folded, default: []].append(person)
                }
                mostWords = max(mostWords, folded.split(whereSeparator: \.isWhitespace).count)
            }
        }
        guard !variants.isEmpty else { return [] }

        var found: [IntroductionMatch] = []
        var taken: [Range<String.Index>] = []
        var seen: Set<Person.ID> = []
        // Full names first, the longest first, then the earliest, so a long name wins over its own
        // first word and a name stands in one match only.
        let candidates = cueRanges(in: text).flatMap { cue -> [IntroductionMatch] in
            guard let sentence = sentence(of: cue, in: text),
                  !isRefused(cue, sentence: sentence, in: text, people: living, variants: variants)
            else { return [] }
            return names(after: cue, in: sentence, text: text, variants: variants, mostWords: mostWords)
        }.sorted {
            if $0.phrase.count != $1.phrase.count { return $0.phrase.count > $1.phrase.count }
            return $0.range.lowerBound < $1.range.lowerBound
        }
        for match in candidates {
            guard !taken.contains(where: { $0.overlaps(match.range) }) else { continue }
            guard match.candidates.contains(where: { !seen.contains($0.id) }) else { continue }
            taken.append(match.range)
            for person in match.candidates { seen.insert(person.id) }
            found.append(match)
        }
        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// "introduced", "connected ... with/to", "put ... in touch with", "made an introduction/intro to/between".
    private static let cueRegex = try! NSRegularExpression(pattern:
        #"(?<![\p{L}\p{N}])(?:introduced|connected(?:[^\s,.!?;:()\r\n]+[ \t]+)*?(?:with|to)|put(?:[^\s,.!?;:()\r\n]+[ \t]+)*?in[ \t]+touch[ \t]+with|made[ \t]+an?[ \t]+(?:introduction|intro)[ \t]+(?:to|between))(?![\p{L}\p{N}])"#,
        options: [.caseInsensitive]
    )

    /// Words that mean the introduction has not happened yet, or that it was refused.
    private static let notYet: Set<String> = [
        "will", "would", "should", "shall", "can", "could", "may", "might", "must",
        "want", "wants", "wanted", "wish", "wishes", "wished", "hope", "hopes", "hoped",
        "plan", "plans", "planned", "intend", "intends", "intended", "promise", "promised",
        "promises", "need", "needs", "needed", "like", "likes", "liked",
        "not", "never", "no", "cannot",
    ]

    /// The cue stands for the owner only when they are the one introducing: not when somebody
    /// else is named just before it, and not when the owner was the one introduced.
    private static func isRefused(
        _ cue: Range<String.Index>, sentence: Range<String.Index>, in text: String,
        people: [Person], variants: [String: [Person]]
    ) -> Bool {
        let before = text[sentence.lowerBound..<cue.lowerBound].lowercased()
            .split(whereSeparator: \.isWhitespace).map(String.init)
        if before.contains(where: { notYet.contains($0) || $0.hasSuffix("n't") || $0.hasSuffix("n’t") }) { return true }
        if let last = before.last, last != "i" && last != "we" && last != "me" && last != "us" {
            if ["he", "she", "they", "him", "her", "them"].contains(last) { return true }
            if variants[Text.folded(last)] != nil { return true }
        }
        let after = text[cue.upperBound..<sentence.upperBound]
        guard let first = after.split(whereSeparator: \.isWhitespace).first else { return false }
        return ["me", "us", "myself", "ourselves", "by"].contains(String(first).lowercased())
    }

    /// The name phrases after the cue in the same sentence, with the people each fits.
    private static func names(
        after cue: Range<String.Index>, in sentence: Range<String.Index>, text: String,
        variants: [String: [Person]], mostWords: Int
    ) -> [IntroductionMatch] {
        let region = text[cue.upperBound..<sentence.upperBound]
        let tokens = region.indices.compactMap { index -> (word: String, range: Range<String.Index>)? in
            guard region[index].isLetter else { return nil }
            var end = index
            while end < region.endIndex, region[end].isLetter { end = region.index(after: end) }
            return (String(region[index..<end]), index..<end)
        }
        var matches: [IntroductionMatch] = []
        for (position, token) in tokens.enumerated() {
            guard text[token.range].first?.isUppercase == true else { continue }
            for count in 1...min(mostWords, tokens.count - position) {
                let last = tokens[position + count - 1]
                let range = token.range.lowerBound..<last.range.upperBound
                let phrase = String(text[range])
                let folded = Text.folded(tokens[position..<position + count].map(\.word).joined(separator: " "))
                guard let people = variants[folded] else { continue }
                matches.append(IntroductionMatch(
                    phrase: phrase,
                    candidates: people.sorted { Text.compare($0.name, $1.name) == .orderedAscending },
                    range: range
                ))
            }
        }
        return matches
    }

    private static func cueRanges(in text: String) -> [Range<String.Index>] {
        cueRegex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range, in: text)
        }
    }

    private static func sentence(of cue: Range<String.Index>, in text: String) -> Range<String.Index>? {
        let start = text.sentenceStart(before: cue.lowerBound)
        let end = text.sentenceEnd(after: cue.upperBound)
        guard start < end else { return nil }
        return start..<end
    }
}

private extension String {
    func sentenceEnd(after start: Index) -> Index {
        guard let index = indices.first(where: { $0 >= start && isSentenceBreak(at: $0) }) else { return endIndex }
        return self.index(after: index)
    }

    func sentenceStart(before end: Index) -> Index {
        var start = startIndex
        for index in indices where index < end && isSentenceBreak(at: index) {
            start = self.index(after: index)
        }
        return start
    }

    func isSentenceBreak(at index: Index) -> Bool {
        let character = self[index]
        if character == "\r" || character == "\n" || character == "!" || character == "?" { return true }
        guard character == "." else { return false }
        let next = self.index(after: index)
        if index > startIndex, next < endIndex, self[self.index(before: index)].isNumber, self[next].isNumber {
            return false
        }
        return true
    }
}
