import Foundation

/// A name in a note that tells of an introduction.
public struct IntroductionMatch: Equatable, Sendable {
    /// The words understood as the name.
    public let phrase: String
    /// One person when it is clear, several when the name fits more than one.
    public let candidates: [Person]
    /// Where the name stands in the note.
    public let range: Range<String.Index>
}

/// Somebody who introduced the owner to somebody else.
public struct IntroducedBy: Hashable, Sendable {
    public let introducer: Person
    public let newcomer: Person
}

/// Finds whom the owner introduced to the person of a page, and who introduced the owner. It looks
/// only at words that tell of an introduction that has happened, so that no ordinary word is taken
/// for a name.
public enum IntroductionFinder {
    private static let cue = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}])(?:introduced|connected(?=[^.!?\r\n]*?\s(?:with|to)\s)|put(?=[^.!?\r\n]*?\sin\s+touch\s+with\s)|made\s+an?\s+(?:introduction|intro)\s+(?:to|between))(?![\p{L}\p{N}])"#,
        options: .caseInsensitive
    )

    /// Before the cue: it has not happened, or somebody else did it.
    private static let refusals: Set<String> = [
        "will", "would", "should", "shall", "can", "cannot", "could", "may", "might", "must", "not", "t", "never",
        "be", "been", "being", "is", "are", "was", "were", "get", "got", "gets", "well",
    ]
    private static let others: Set<String> = ["he", "she", "they", "who"]
    /// Words that may stand between who introduces and the cue: "Jonas has introduced her".
    private static let fillers: Set<String> = ["has", "have", "had", "just", "also", "already", "then", "kindly", "finally"]
    private static let particles: Set<String> = [
        "von", "van", "de", "den", "der", "del", "della", "da", "di", "dos", "al", "el", "bin", "la", "le", "ter",
    ]

    private struct Word {
        /// Without capitals and accents.
        let text: String
        let range: Range<String.Index>
        let isCapital: Bool
        /// Only a space, a hyphen or an apostrophe stands between it and the word before.
        let isJoined: Bool
    }

    public static func find(in text: String, on page: Person, people: [Person]) -> [IntroductionMatch] {
        lazy var names = people.filter { $0.deleted == nil }.map { (person: $0, words: words(in: $0.name[...]).map(\.text)) }
        var matches: [IntroductionMatch] = []
        var seen: Set<Person.ID> = [page.id]
        var reached = text.startIndex
        for match in cue.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let cue = Range(match.range, in: text), cue.lowerBound >= reached else { continue }
            let end = text.sentenceEnd(after: cue.upperBound)
            let after = words(in: text[cue.upperBound..<end])
            guard after.contains(where: \.isCapital), !isRefused(after),
                  !isRefused(before: words(in: text[text.sentenceStart(before: cue.lowerBound)..<cue.lowerBound]),
                             isName: { word in names.contains { $0.words.contains(word) } })
            else { continue }
            reached = end

            var position = 0
            while position < after.count {
                guard after[position].isCapital else { position += 1; continue }
                let (found, length) = whoFits(after[position...], in: names)
                // Somebody named already, or the person of the page.
                if !found.isEmpty, seen.isDisjoint(with: found.map(\.id)) {
                    seen.formUnion(found.map(\.id))
                    let range = after[position].range.lowerBound..<after[position + length - 1].range.upperBound
                    matches.append(IntroductionMatch(
                        phrase: String(text[range]),
                        candidates: found.sorted { Text.compare($0.name, $1.name) == .orderedAscending }, range: range
                    ))
                }
                position += length
            }
        }
        return matches
    }

    /// Finds who introduced the owner to whom: "Jonas introduced us", "Introduced by Jonas", "Met
    /// through Jonas", "Introduced me to Mei". A name must fit exactly one contact, and whoever is
    /// known to have been met through somebody is left out.
    public static func introducers(in text: String, on page: Person, people: [Person]) -> [IntroducedBy] {
        guard told.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil else { return [] }
        let names = people.filter { $0.deleted == nil }.map { (person: $0, words: words(in: $0.name[...]).map(\.text)) }
        var found: [IntroducedBy] = []
        var start = text.startIndex
        while start < text.endIndex {
            let end = text.sentenceEnd(after: start)
            let (sentence, named) = plain(words(in: text[start..<end]), names: names)
            start = end
            for way in ways {
                for match in way.matches(in: sentence, range: NSRange(sentence.startIndex..., in: sentence)) {
                    func people(_ group: String) -> [Person]? {
                        Range(match.range(withName: group), in: sentence).map { range in
                            sentence[range].split(separator: " ").compactMap { word in
                                word.first == "#" ? Int(word.dropFirst()).map { named[$0] } : nil
                            }
                        }
                    }
                    guard let introducer = people("by")?.first ?? (way === byAnybody ? page : nil) else { continue }
                    for newcomer in people("who") ?? [page]
                    where newcomer.id != introducer.id && newcomer.metThrough == nil
                        && !found.contains(where: { $0.newcomer.id == newcomer.id }) {
                        found.append(IntroducedBy(introducer: introducer, newcomer: newcomer))
                    }
                }
            }
        }
        return found
    }

    /// A quick look, so that an ordinary note costs next to nothing while it is typed.
    private static let told = try! NSRegularExpression(
        pattern: #"(?<!\p{L})(?:introduced|introduction|intro|connected|put\s+(?:me|us)|met\s[^.!?]*?(?:through|via))(?!\p{L})"#,
        options: .caseInsensitive
    )

    /// The ways to tell it, read in the words of `plain`: a contact is "#" and a number, a comma ";".
    private static let ways: [NSRegularExpression] = [byName, byAnybody, through]
    private static let deed = {
        let whom = #"(?: (?:to|with) (?:(?<who>#\d+(?:(?: ;)?(?: and)? #\d+)*)|her|him|them|each other|one another)(?!\S)|(?! (?:to|with) ))"#
        return "(?:(?:introduced|connected) (?:me|us)|put (?:me|us) in touch)(?!\\S)" + whom
    }()
    private static let did = "(?: (?:has|have|had|just|also|already|then|kindly|finally|later))* "
    /// "Jonas introduced us", "Jonas has introduced me to Mei", "Jonas made the introduction".
    private static let byName = way(#"(?<by>#\d+)"# + did
        + "(?:" + deed + #"|introduced (?:her|him|them) to (?:me|us)(?!\S)|made (?:(?:the|an|a) )?(?:introduction|intro)(?! (?:to|between|for) )(?!\S))"#)
    /// "Introduced me to Mei", "she put me in touch with Mei": the person of the page did it.
    private static let byAnybody = way("(?:^|; |and |but |he |she |they )(?:(?:has|have|had|just|also|already|then|kindly|finally|later) )*" + deed)
    /// "Introduced by Jonas", "met them through Jonas", "intro from Jonas".
    private static let through = way(
        #"(?<!not )(?<!never )(?<!be )(?<!t been )(?<!not been )(?<!never been )(?:introduced(?: (?:me|us))?(?: to (?:me|us|her|him|them|each other))?|connected|introduction|intro|met(?: (?:her|him|them|each other))?)"#
            + #" (?:by|through|via|from) (?<by>#\d+)(?!\S)(?! to #)"#
    )

    private static func way(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: "(?<!\\S)" + pattern)
    }

    /// The words of a sentence in small letters without accents. A name that fits one contact becomes
    /// "#" and its place in the list, any other name "?", and a comma or a dash ";".
    private static func plain(
        _ words: [Word], names: [(person: Person, words: [String])]
    ) -> (sentence: String, named: [Person]) {
        var written: [String] = []
        var named: [Person] = []
        var position = 0
        while position < words.count {
            let word = words[position]
            if position > 0, !word.isJoined { written.append(";") }
            var (fits, length) = word.isCapital ? whoFits(words[position...], in: names) : ([], 1)
            // "Yesterday Jonas introduced us": the capital at the start belongs to no name.
            if fits.isEmpty, length > 1, position == 0,
               whoFits(words[1...], in: names).people.contains(where: { Self.words(in: $0.name[...]).first?.text == words[1].text }) {
                length = 1
            }
            if fits.count == 1 {
                written.append("#\(named.count)")
                named.append(fits[0])
            } else {
                written.append(fits.isEmpty && length == 1 ? word.text : "?")
            }
            position += max(1, length)
        }
        return (written.joined(separator: " "), named)
    }

    /// The people the name at the start of `words` fits, and how many words it takes up. A full name
    /// comes first. "Jonas Berg" is never Jonas Lindqvist.
    private static func whoFits(
        _ words: ArraySlice<Word>, in names: [(person: Person, words: [String])]
    ) -> (people: [Person], length: Int) {
        let rest = words.dropFirst()
        let name = words.prefix(1) + rest.prefix { $0.isJoined }
        let written = name.map(\.text)
        let full = names.filter { $0.words.count > 1 && written.starts(with: $0.words) }
        if let length = full.map(\.words.count).max() {
            return (full.filter { $0.words.count == length }.map(\.person), length)
        }
        let capitals = name.prefix(while: \.isCapital).count
        if capitals == 2 {
            return (names.filter { $0.words.first == written[0] && $0.words.last == written[1] }.map(\.person), 2)
        }
        if capitals > 2 || written.count > 1 && particles.contains(written[1]) { return ([], capitals) }
        return (names.filter { $0.words.first == written[0] || $0.words.last == written[0] }.map(\.person), 1)
    }

    /// "Introduced me to Jonas", "introduced by Jonas", "introduced to Jonas", "introduced Jonas to us".
    private static func isRefused(_ after: [Word]) -> Bool {
        let words = after.map(\.text)
        let owner: Set<String> = ["me", "us", "myself", "ourselves"]
        return owner.union(["by", "to", "with"]).contains(words.first ?? "")
            || zip(words, words.dropFirst()).contains { $0 == "to" && owner.contains($1) }
    }

    /// "Should be introduced", "Jonas introduced her".
    private static func isRefused(before: [Word], isName: (String) -> Bool) -> Bool {
        if before.suffix(2).contains(where: { refusals.contains($0.text) }) { return true }
        guard let subject = before.last(where: { !fillers.contains($0.text) }) else { return false }
        return others.contains(subject.text) || subject.isCapital && subject.text != "i" && isName(subject.text)
    }

    private static func words(in text: Substring) -> [Word] {
        var words: [Word] = []
        for part in text.split(whereSeparator: { !$0.isLetter }) {
            let gap = words.last.map { text[$0.range.upperBound..<part.startIndex] } ?? ""
            words.append(Word(
                text: Text.folded(String(part)), range: part.startIndex..<part.endIndex,
                isCapital: part.first?.isUppercase == true, isJoined: gap.allSatisfy { " -'’".contains($0) }
            ))
        }
        return words
    }
}
