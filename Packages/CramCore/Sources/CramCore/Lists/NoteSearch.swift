import Foundation

/// A short, single-line extract with the first matching word kept separate for highlighting.
public struct NoteSnippet: Equatable, Sendable {
    public let before: String
    public let hit: String
    public let after: String

    public var text: String { before + hit + after }

    /// Returns the first word beginning any typed word, with enough surrounding words to give it context.
    public static func piece(text: String, search: String) -> NoteSnippet? {
        let words = NoteSearch.words(search)
        guard !words.isEmpty else { return nil }
        let normalised = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard let hit = firstHit(in: normalised, words: words) else { return nil }
        let characters = Array(normalised)
        let lower = normalised.distance(from: normalised.startIndex, to: hit.lowerBound)
        let upper = normalised.distance(from: normalised.startIndex, to: hit.upperBound)
        let start = wordBoundary(in: characters, at: max(0, lower - 20), movingLeft: true)
        let end = wordBoundary(in: characters, at: min(characters.count - 1, upper - 1 + 40), movingLeft: false)
        let prefix = start > 0 ? "…" : ""
        let suffix = end < characters.count ? "…" : ""
        let trailing = upper <= end ? characters[upper..<end].map(String.init).joined() : ""
        return NoteSnippet(
            before: prefix + characters[start..<lower].map(String.init).joined(),
            hit: characters[lower..<upper].map(String.init).joined(),
            after: trailing + suffix
        )
    }

    private static func firstHit(in text: String, words: [String]) -> Range<String.Index>? {
        var result: Range<String.Index>?
        var index: String.Index = text.startIndex
        while index < text.endIndex {
            guard text[index].isLetter || text[index].isNumber else {
                index = text.index(after: index)
                continue
            }
            var end: String.Index = text.index(after: index)
            while end < text.endIndex {
                guard text[end].isLetter || text[end].isNumber else { break }
                end = text.index(after: end)
            }
            let folded = Text.folded(String(text[index..<end]))
            let startsAWord = words.contains(where: { folded.hasPrefix($0) })
            if startsAWord, result == nil { result = index..<end }
            index = end
        }
        // The apostrophe-free spelling is a search word too, so O'Hara can be found with "ohara".
        var wordStart = text.startIndex
        while wordStart < text.endIndex {
            var end = wordStart
            while end < text.endIndex, !text[end].isWhitespace { end = text.index(after: end) }
            let raw = text[wordStart..<end]
            if raw.contains("'") || raw.contains("’") {
                let folded = Text.folded(String(raw)).filter { $0.isLetter || $0.isNumber }
                if words.contains(where: { folded.hasPrefix($0) }),
                   let lower = raw.firstIndex(where: { $0.isLetter || $0.isNumber }),
                   let upper = raw.lastIndex(where: { $0.isLetter || $0.isNumber }),
                   result == nil || wordStart < (result?.lowerBound ?? text.endIndex) {
                    result = lower..<raw.index(after: upper)
                }
            }
            wordStart = end
            if wordStart < text.endIndex { wordStart = text.index(after: wordStart) }
        }
        return result
    }

    private static func wordBoundary(in text: [Character], at index: Int, movingLeft: Bool) -> Int {
        guard text.indices.contains(index) else { return movingLeft ? 0 : text.count - 1 }
        if movingLeft {
            var result = index
            while result > 0, !text[result - 1].isWhitespace { result -= 1 }
            return result
        }
        var result = index
        while result < text.count - 1, !text[result + 1].isWhitespace { result += 1 }
        return result + 1
    }
}

public struct NoteSearchResult: Identifiable, Equatable, Sendable {
    public let person: Person
    public let snippet: NoteSnippet

    public var id: Person.ID { person.id }
}

public enum NoteSearch {
    public static func isEligible(_ search: String) -> Bool {
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.count >= 2 && !words(text).isEmpty
    }

    /// Searches history and the two person notes without changing or retaining any derived data.
    public static func find(
        _ search: String, in people: [Person], excluding nameMatches: Set<Person.ID> = []
    ) -> [NoteSearchResult] {
        guard isEligible(search) else { return [] }
        let typedWords = Set(words(search))
        let needles = Dictionary(uniqueKeysWithValues: typedWords.map { ($0, Array($0.utf8)) })
        var matches: [RankedResult] = []
        for (index, person) in people.enumerated() where person.deleted == nil && !nameMatches.contains(person.id) {
            if index % 64 == 0, Task.isCancelled { return [] }
            var remaining = typedWords
            var newest: Field?
            for entry in person.history {
                let candidates = candidateWords(remaining, needles: needles, in: entry.text)
                guard !candidates.isEmpty else { continue }
                let words = NoteSearch.words(entry.text)
                let matched = candidates.filter { typed in words.contains { $0.hasPrefix(typed) } }
                guard !matched.isEmpty else { continue }
                remaining.subtract(matched)
                let field = Field(
                    text: entry.text, day: entry.day,
                    created: entry.created, tieBreaker: entry.id.uuidString
                )
                if newest.map({ field.order > $0.order }) ?? true {
                    newest = field
                }
                if remaining.isEmpty { break }
            }
            // A family member who is not a contact is searched by name and note; a contact is
            // found by their own name, so they are left out here.
            let familyTexts = person.family.filter { $0.personID == nil }.map { member in
                member.note.isEmpty ? member.name : "\(member.name), \(member.note)"
            }
            for text in [person.caresAbout, person.promised] + familyTexts {
                let candidates = candidateWords(remaining.isEmpty ? Set(typedWords) : remaining, needles: needles, in: text)
                guard !candidates.isEmpty else { continue }
                let words = NoteSearch.words(text)
                let matched = candidates.filter { typed in words.contains { $0.hasPrefix(typed) } }
                guard !matched.isEmpty else { continue }
                remaining.subtract(matched)
                let field = Field(
                    text: text,
                    day: CalendarDay(person.modified, in: TimeZone(secondsFromGMT: 0)!),
                    created: person.modified, tieBreaker: person.id.uuidString
                )
                if newest.map({ field.order > $0.order }) ?? true {
                    newest = field
                }
            }
            guard remaining.isEmpty, let newest,
                  let snippet = NoteSnippet.piece(text: newest.text, search: search)
            else { continue }
            matches.append(RankedResult(
                result: NoteSearchResult(person: person, snippet: snippet), field: newest
            ))
        }
        return matches.sorted { $0.field.order > $1.field.order }.map(\.result)
    }

    static func words(_ text: String) -> [String] {
        let split = Text.folded(text).split { !$0.isLetter && !$0.isNumber }.map(String.init)
        let apostrophes = text.split(whereSeparator: \.isWhitespace)
            .filter { $0.contains("'") || $0.contains("’") }
            .map { Text.folded(String($0)).filter { $0.isLetter || $0.isNumber } }
        return split + apostrophes
    }

    /// Only fold a note when a cheap substring test says it could contain a remaining word.
    private static func candidateWords(
        _ words: Set<String>, needles: [String: [UInt8]], in text: String
    ) -> Set<String> {
        var text = text
        return text.withUTF8 { bytes in
            // Non-ASCII folding can join or split letters; apostrophe-free words span punctuation.
            guard !bytes.contains(where: { $0 >= 128 || $0 == 39 }) else { return words }
            var result: Set<String> = []
            for word in words {
                guard let needle = needles[word], contains(needle, in: bytes) else { continue }
                result.insert(word)
            }
            return result
        }
    }

    private static func contains(_ needle: [UInt8], in bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        guard !needle.isEmpty, needle.count <= bytes.count else { return false }
        var start = 0
        while start <= bytes.count - needle.count {
            var offset = 0
            while offset < needle.count, lower(bytes[start + offset]) == needle[offset] {
                offset += 1
            }
            if offset == needle.count { return true }
            start += 1
        }
        return false
    }

    private static func lower(_ byte: UInt8) -> UInt8 {
        byte >= 65 && byte <= 90 ? byte + 32 : byte
    }

    private struct Field {
        let text: String
        let day: CalendarDay
        let created: Date
        let tieBreaker: String

        var order: (CalendarDay, Date, String) { (day, created, tieBreaker) }

        init(text: String, day: CalendarDay, created: Date, tieBreaker: String) {
            self.text = text
            self.day = day
            self.created = created
            self.tieBreaker = tieBreaker
        }
    }

    private struct RankedResult {
        let result: NoteSearchResult
        let field: Field
    }
}
