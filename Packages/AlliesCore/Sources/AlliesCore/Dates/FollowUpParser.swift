import Foundation

public struct FollowUpMatch: Equatable, Sendable {
    public let day: CalendarDay
    public let range: Range<String.Index>
    /// The words understood as a date. Whoever ignores them ignores them wherever they stand in the
    /// note, until they change.
    public let phrase: String

    init(day: CalendarDay, range: Range<String.Index>, in text: String) {
        self.day = day
        self.range = range
        phrase = String(text[range])
    }
}

public enum FollowUpParser {
    public static func parse(_ text: String, today: CalendarDay) -> FollowUpMatch? {
        guard (1...9999).contains(today.year) else { return nil }
        let candidates = candidates(in: text)
        var passedOver: [Range<String.Index>] = []
        for cue in cues(in: text).reversed() {
            let candidate = candidate(for: cue, among: candidates, in: text)
            let refusal = refusal(of: cue, candidate: candidate, in: text)
            if refusal == .byOwner { return nil }
            guard let candidate else { continue }
            if refusal == nil, !isPastEvent(cue, candidate: candidate, in: text),
               let day = candidate.day(today), day > today {
                return FollowUpMatch(day: day, range: candidate.range, in: text)
            }
            passedOver.append(candidate.range)
        }
        guard let candidate = uncuedCandidate(in: text, among: candidates), !passedOver.contains(candidate.range),
              let day = candidate.day(today), day > today else { return nil }
        return FollowUpMatch(day: day, range: candidate.range, in: text)
    }

    /// The text without its last cue and that cue's date, and without the words of any other cue: a
    /// plan to "call back" is no call.
    internal static func withoutFollowUp(_ text: String) -> String {
        var spans = cues(in: text)
        let candidates = candidates(in: text)
        for cue in spans.reversed() {
            guard let date = candidate(for: cue, among: candidates, in: text)?.range else { continue }
            let plan = min(cue.lowerBound, date.lowerBound)..<max(cue.upperBound, date.upperBound)
            spans = spans.filter { !$0.overlaps(plan) } + [plan]
            break
        }
        var result = ""
        var start = text.startIndex
        for span in spans.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            result += text[start..<span.lowerBound]
            start = span.upperBound
        }
        return result + text[start...]
    }

    /// The first date phrase after the cue in the same sentence, else an opening date before it.
    private static func candidate(
        for cue: Range<String.Index>, among candidates: [Candidate], in text: String
    ) -> Candidate? {
        let sentenceEnd = text.sentenceEnd(after: cue.upperBound)
        if let after = candidates.first(where: {
            $0.range.lowerBound >= cue.upperBound && $0.range.upperBound <= sentenceEnd
        }) {
            return after
        }
        guard !isPastCue(cue, in: text) else { return nil }
        return candidates.first {
            $0.range.upperBound <= cue.lowerBound && isOpeningDate($0, before: cue, in: text)
        }
    }

    private static func isOpeningDate(_ candidate: Candidate, before cue: Range<String.Index>, in text: String) -> Bool {
        let start = text.sentenceStart(before: candidate.range.lowerBound)
        guard text[start..<candidate.range.lowerBound].allSatisfy(\.isWhitespace) else { return false }
        return isDateSeparator(text[candidate.range.upperBound..<cue.lowerBound])
    }

    private static func isDateSeparator(_ text: Substring) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty || trimmed == ","
    }

    private static func isPastCue(_ cue: Range<String.Index>, in text: String) -> Bool {
        let rest = text[cue.upperBound..<text.sentenceEnd(after: cue.upperBound)]
        guard let first = rest.split(whereSeparator: \.isWhitespace).first else { return false }
        return ["went", "was", "were", "happened"].contains(first.lowercased())
    }

    /// "Had a long overdue catch up on Monday" tells of the past; "had lunch, catch up on Monday" does not.
    /// A past word before a lone "again" does the same, while a plan word keeps the date.
    private static func isPastEvent(_ cue: Range<String.Index>, candidate: Candidate, in text: String) -> Bool {
        guard !candidate.relative else { return false }
        let cueText = words(text[cue]).joined(separator: " ")
        if ["catch up", "check in"].contains(cueText) {
            let before = words(text[text.clauseStart(before: cue.lowerBound)..<cue.lowerBound]).suffix(5)
            guard let had = before.lastIndex(of: "had"), had + 1 < before.endIndex else { return false }
            return ["a", "an", "another", "our", "my", "the"].contains(before[had + 1])
        }
        guard ["again", "talk again", "speak again"].contains(cueText) else { return false }
        let before = words(text[text.clauseStart(before: cue.lowerBound)..<cue.lowerBound])
        // What stands before "and" is told already: "great to see her and want to meet again on Monday".
        let joins: Set = ["and", "then", "but", "so", "or"]
        let after = before.lastIndex(where: joins.contains).map { Array(before[($0 + 1)...]) } ?? before
        if isPastGoodTo(after) { return true }
        guard cueText == "again" else { return false }
        for word in after.reversed() {
            if pastEventWords.contains(word) { return true }
            if planEventWords.contains(word) || word.hasSuffix("'ll") || word.hasSuffix("'d") || word.hasSuffix("ing") {
                return false
            }
        }
        return false
    }

    /// "Good to see her again" looks back, unless "would be good" makes it a plan.
    private static func isPastGoodTo(_ words: [String]) -> Bool {
        for index in words.indices {
            guard ["good", "great", "lovely", "nice", "fun"].contains(words[index]),
                  index + 1 < words.endIndex, words[index + 1] == "to"
            else { continue }
            let start = max(words.startIndex, index - 2)
            let before = words[start..<index]
            if !before.contains(where: { $0 == "be" || $0.hasSuffix("'d") }) { return true }
        }
        return false
    }

    private static let pastEventWords: Set<String> = [
        "met", "saw", "seen", "spoke", "spoken", "talked", "had", "called", "phoned", "rang",
        "wrote", "emailed", "texted", "messaged", "asked", "ran", "bumped", "came", "went",
        "was", "were", "been", "heard", "visited", "chatted", "dined", "ate", "bought", "gave",
        "joined", "caught"
    ]
    private static let planEventWords: Set<String> = [
        "will", "would", "should", "shall", "could", "can", "may", "might", "must", "to",
        "let's", "lets", "meet", "see", "talk", "speak", "call", "try", "write", "email",
        "visit", "ask", "chat", "have", "go", "want", "wants", "plan", "plans"
    ]

    /// "Don't call back" takes back a date before it. "She didn't call back" only passes its own date over.
    private enum Refusal { case byOwner, didNotHappen }

    private static func refusal(
        of cue: Range<String.Index>, candidate: Candidate?, in text: String
    ) -> Refusal? {
        var before = words(text[text.sentenceStart(before: cue.lowerBound)..<cue.lowerBound])
        while let last = before.last, cueWords.contains(last) { before.removeLast() }
        if before.count >= 3, before.last == "to", ["need", "have", "want", "plan"].contains(before[before.count - 2]) {
            before.removeLast(2)
        }
        if let last = before.last, ["not", "never", "cannot", "no"].contains(last) || last.hasSuffix("n't") {
            return tellsWhatDidNotHappen(before[...]) ? .didNotHappen : .byOwner
        }
        guard let candidate, candidate.range.lowerBound >= cue.upperBound else { return nil }
        return [["not"], ["never"]].contains(words(text[cue.upperBound..<candidate.range.lowerBound])) ? .byOwner : nil
    }

    private static let negated = Set(
        ["did", "has", "have", "had", "was", "were", "could", "does", "is"].flatMap { ["\($0)n't", "\($0) not"] }
    )

    /// Whether the words end in "didn't", "has not" and the like.
    private static func tellsWhatDidNotHappen(_ words: ArraySlice<String>) -> Bool {
        negated.contains(words.last ?? "") || negated.contains(words.suffix(2).joined(separator: " "))
    }

    private static func words(_ text: Substring) -> [String] {
        text.lowercased().replacingOccurrences(of: "’", with: "'").split(whereSeparator: \.isWhitespace).map(String.init)
    }

    private static let cueWords: Set<String> = [
        "follow", "up", "followup", "follow-up", "remind", "me", "check", "in", "back",
        "catch", "ping", "call", "get", "talk", "speak", "circle", "touch", "base",
        "reconnect", "chase", "nudge", "f/u", "fu", "again"
    ]

    /// Uncued text only sets a date when it ends in a relative phrase, such as "in 2 weeks". "We
    /// haven't spoken in 2 years" ends in one too, but tells of the past.
    private static func uncuedCandidate(in text: String, among candidates: [Candidate]) -> Candidate? {
        guard let last = text.indices.reversed().first(where: {
            let character = text[$0]
            return !character.isWhitespace && !character.isPunctuation
        }) else { return nil }
        let end = text.index(after: last)
        guard let candidate = candidates.last, candidate.range.upperBound == end, candidate.relative else { return nil }
        let start = candidate.range.lowerBound
        let clause = words(text[text.clauseStart(before: start)..<start])
        guard !clause.indices.contains(where: { clause[$0] == "never" || tellsWhatDidNotHappen(clause[...$0]) }) else {
            return nil
        }
        return candidate
    }

    /// A date phrase found in the text, and the rule that turns it into a day.
    private struct Candidate {
        let range: Range<String.Index>
        let phrase: Phrase

        var relative: Bool {
            switch phrase {
            case .relative: true
            case .weekday(_, let relative): relative
            case .absolute, .marker: false
            }
        }

        func day(_ today: CalendarDay) -> CalendarDay? {
            switch phrase {
            case .relative(let text): return relativeDay(text, today: today)
            case .weekday(let number, _): return weekdayDay(number, today: today)
            case .absolute(let text): return absoluteDay(text, today: today)
            case .marker(let marker, let target): return markerDay(marker, target: target, today: today)
            }
        }
    }

    private enum Phrase {
        case relative(String)
        case weekday(number: Int, relative: Bool)
        case absolute(String)
        case marker(String, target: String)
    }

    // [^\S\r\n] is any space, also a no-break one, but no line break: a date never runs on into the next line.
    // A single "m" or "y" can be money or metres, so it counts only where the phrase plainly ends.
    private static let month = #"(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t(?:ember)?)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\.?"#
    private static let amount = #"(?:[1-9][0-9]{0,2}-[1-9][0-9]{0,2}|[1-9][0-9]{0,2}|an?|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|a[^\S\r\n]+couple(?:[^\S\r\n]+of)?|couple(?:[^\S\r\n]+of)?|a[^\S\r\n]+few)"#
    private static let unit = #"(?:months?|years?|weeks?|days?|mths?|wks?|mth|wk|[dw]|[my](?=\s*(?:$|[\p{P}\r\n]|(?:about|after|and|at|for|from|if|on|or|please|then|time|to|when|with)\b)))"#
    private static let cueRegex = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:follow(?:[^\S\r\n]|-)*up|remind[^\S\r\n]+me|check[^\S\r\n]+in|check[^\S\r\n]+back|catch[^\S\r\n]+up|ping|call[^\S\r\n]+back|get[^\S\r\n]+back|talk[^\S\r\n]+again|speak[^\S\r\n]+again|circle[^\S\r\n]+back|touch[^\S\r\n]+base|reconnect|chase|nudge|f/u|fu|again)(?![\p{L}\p{N}-])"#, options: [.caseInsensitive])
    private static let relativeRegex = try! NSRegularExpression(pattern:
        #"(?<![\p{L}\p{N}])(?:tomorrow|next[^\S\r\n]+(?:week|month|year)|the[^\S\r\n]+week[^\S\r\n]+after[^\S\r\n]+next|in[^\S\r\n]+a[^\S\r\n]+fortnight|in[^\S\r\n]+half[^\S\r\n]+a[^\S\r\n]+year|in[^\S\r\n]+"# + amount + #"[^\S\r\n]*"# + unit + #"(?:'s?)?[^\S\r\n]+time|in[^\S\r\n]+"# + amount + #"[^\S\r\n]*"# + unit + #"|"# + amount + #"[^\S\r\n]+"# + unit + #"[^\S\r\n]+from[^\S\r\n]+now)(?![\p{L}\p{N}])"#, options: [.caseInsensitive])
    private static let weekdayRegex = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:(?:on|next|this|last|since)[^\S\r\n]+)?(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday|Mon|Tues?|Wed|Thurs?|Fri|Sat|Sun)(?![\p{L}\p{N}])"#, options: [.caseInsensitive])
    private static let absoluteRegex = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:(?:on[^\S\r\n]+)?(?:(?:[0-9]{1,2})(?:st|nd|rd|th)?[^\S\r\n]+(?:of[^\S\r\n]+)?"# + month + #"(?:[^\S\r\n]*,?[^\S\r\n]+[0-9]{4})?|"# + month + #"[^\S\r\n]+(?:[0-9]{1,2})(?:st|nd|rd|th)?(?:[^\S\r\n]*,?[^\S\r\n]+[0-9]{4})?|[0-9]{4}-[0-9]{2}-[0-9]{2}|[0-9]{1,2}[./][0-9]{1,2}[./][0-9]{4}|[0-9]{4}[./][0-9]{1,2}[./][0-9]{1,2}))(?![\p{L}\p{N}])"#, options: [.caseInsensitive])
    private static let markerRegex = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:(end|start|beginning|early|mid|middle)(?:[^\S\r\n]|-)*(?:of[^\S\r\n]+)?(the[^\S\r\n]+month|next[^\S\r\n]+month|the[^\S\r\n]+year|next[^\S\r\n]+"# + month + #"|"# + month + #")|(eom|eow|eoy))(?![\p{L}\p{N}])"#, options: [.caseInsensitive])
    private static let unitAtEndRegex = try! NSRegularExpression(pattern: #"(months?|years?|weeks?|days?|mths?|wks?|mth|wk|[dwmy])$"#, options: [.caseInsensitive])

    private static let weekdayNumbers = ["sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4,
                                        "thursday": 5, "friday": 6, "saturday": 7,
                                        "sun": 1, "mon": 2, "tue": 3, "tues": 3, "wed": 4,
                                        "thu": 5, "thur": 5, "thurs": 5, "fri": 6, "sat": 7]
    private static let numberWords = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4,
                                     "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
                                     "ten": 10, "eleven": 11, "twelve": 12,
                                     "a couple": 2, "a couple of": 2, "couple": 2,
                                     "couple of": 2, "a few": 3]
    private static let monthNumbers = ["jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
                                      "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12]

    private static func cues(in text: String) -> [Range<String.Index>] {
        matches(cueRegex, in: text).compactMap { Range($0.range, in: text) }
    }

    private static func candidates(in text: String) -> [Candidate] {
        var result: [Candidate] = []
        for match in matches(relativeRegex, in: text) {
            guard let range = Range(match.range, in: text) else { continue }
            result.append(Candidate(range: range, phrase: .relative(String(text[range]))))
        }
        for match in matches(weekdayRegex, in: text) {
            guard let range = Range(match.range, in: text) else { continue }
            let phraseWords = text[range].lowercased().split(whereSeparator: \.isWhitespace)
            guard let last = phraseWords.last, let number = weekdayNumbers[String(last)],
                  !phraseWords.contains(where: { $0 == "last" || $0 == "since" }) else { continue }
            let relative = phraseWords.first == "next"
            result.append(Candidate(range: range, phrase: .weekday(number: number, relative: relative)))
        }
        for match in matches(absoluteRegex, in: text) {
            guard let range = Range(match.range, in: text) else { continue }
            result.append(Candidate(range: range, phrase: .absolute(String(text[range]))))
        }
        for match in matches(markerRegex, in: text) {
            guard let range = Range(match.range, in: text) else { continue }
            if let shortRange = Range(match.range(at: 3), in: text) {
                let target: String
                switch text[shortRange].lowercased() {
                case "eom": target = "the month"
                case "eow": target = "eow"
                default: target = "the year"
                }
                result.append(Candidate(range: range, phrase: .marker("end", target: target)))
                continue
            }
            guard let markerRange = Range(match.range(at: 1), in: text),
                  let targetRange = Range(match.range(at: 2), in: text) else { continue }
            let marker = text[markerRange].lowercased()
            let target = text[targetRange].lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
            result.append(Candidate(range: range, phrase: .marker(marker, target: target)))
        }
        var combined = result
        for candidate in result {
            guard case .weekday = candidate.phrase,
                  let date = result.first(where: { other in
                      guard case .absolute = other.phrase else { return false }
                      return other.range.lowerBound >= candidate.range.upperBound
                          && isDateSeparator(text[candidate.range.upperBound..<other.range.lowerBound])
                  }) else { continue }
            let range = candidate.range.lowerBound..<date.range.upperBound
            combined.removeAll {
                $0.range.lowerBound == candidate.range.lowerBound || $0.range.lowerBound == date.range.lowerBound
            }
            combined.append(Candidate(range: range, phrase: .absolute(String(text[range]))))
        }
        return combined.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// "tomorrow", "next week", "in 2 weeks", "in a couple of days" and the like.
    private static func relativeDay(_ phrase: String, today: CalendarDay) -> CalendarDay? {
        var words = phrase.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard var first = words.first else { return nil }
        if first == "in" { words.removeFirst(); first = words.first ?? "" }
        switch first {
        case "tomorrow": return today.adding(days: 1)
        case "next":
            guard words.count > 1 else { return nil }
            switch words[1] {
            case "week": return today.adding(days: 7)
            case "month": return today.adding(months: 1)
            default: return today.adding(months: 12)
            }
        case "the": return today.adding(days: 14)
        default: break
        }
        if words == ["a", "fortnight"] { return today.adding(days: 14) }
        if words == ["half", "a", "year"] { return today.adding(months: 6) }
        if words.count >= 2, words.suffix(2) == ["from", "now"] { words.removeLast(2) }
        if words.last == "time" { words.removeLast() }
        var body = words.joined(separator: " ")
        if body.hasSuffix("'s") { body = String(body.dropLast(2)) }
        else if body.hasSuffix("'") { body = String(body.dropLast()) }
        let bodyRange = NSRange(body.startIndex..., in: body)
        guard let unitMatch = unitAtEndRegex.matches(in: body, range: bodyRange).first,
              let unitRange = Range(unitMatch.range, in: body) else { return nil }
        let unit = String(body[unitRange])
        let amount = body[..<unitRange.lowerBound].split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let number: Int
        if let value = numberWords[amount] {
            number = value
        } else if let value = Int(amount.split(separator: "-").first.map(String.init) ?? "") {
            number = value
        } else {
            return nil
        }
        switch unit.hasSuffix("s") ? unit.dropLast() : Substring(unit) {
        case "d", "day": return today.adding(days: number)
        case "w", "wk", "week": return today.adding(days: number * 7)
        case "m", "mth", "month": return today.adding(months: number)
        default: return today.adding(months: number * 12)
        }
    }

    /// The next such weekday after today, never today itself. 1 is Sunday, as in Foundation.
    private static func weekdayDay(_ number: Int, today: CalendarDay) -> CalendarDay {
        let days = (number - today.weekday + 7) % 7
        return today.adding(days: days == 0 ? 7 : days)
    }

    /// "14 March", "March 14, 2027", "2027-03-14". Without a year, the next occurrence after today.
    private static func absoluteDay(_ phrase: String, today: CalendarDay) -> CalendarDay? {
        var phrase = phrase.lowercased()
        if phrase.hasPrefix("on ") { phrase = String(phrase.dropFirst(3)) }
        if let day = CalendarDay(phrase.split(whereSeparator: \.isWhitespace).last.map(String.init) ?? "") {
            return day
        }
        let numericParts = (phrase.split(whereSeparator: \.isWhitespace).last ?? "")
            .split(whereSeparator: { $0 == "/" || $0 == "." }).map(String.init)
        if numericParts.count == 3, let first = Int(numericParts[0]),
           let second = Int(numericParts[1]), let third = Int(numericParts[2]) {
            if numericParts[0].count == 4 {
                return CalendarDay(year: first, month: second, day: third)
            }
            let month: Int, day: Int
            if first > 12, second <= 12 {
                day = first; month = second
            } else if second > 12, first <= 12 {
                day = second; month = first
            } else {
                return nil
            }
            return CalendarDay(year: third, month: month, day: day)
        }
        let words = phrase.split(whereSeparator: \.isWhitespace).map(String.init)
        var month = 0, day = 0, year: Int?
        for word in words {
            let numberWord = word.replacingOccurrences(of: #"(?:st|nd|rd|th)$"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: ","))
            if let value = Int(numberWord), value > 0, value < 32 {
                day = value
            } else if let value = monthNumbers[String(word.prefix(3))] {
                month = value
            } else if word.count == 4, let value = Int(word) {
                year = value
            }
        }
        guard let year else { return next(month: month, day: day, after: today) }
        return CalendarDay(year: year, month: month, day: day)
    }

    /// "end of March" is the last day of it, "start of March" and "early March" the first, "mid March" the 15th.
    private static func markerDay(_ marker: String, target: String, today: CalendarDay) -> CalendarDay? {
        let part: Int
        switch marker {
        case "end": part = -1
        case "mid", "middle": part = 15
        default: part = 1
        }
        if target == "the year" || target == "eow" {
            if target == "eow" { return weekdayDay(6, today: today) }
            if part == 15 { return nil }
            let month = part == 1 ? 1 : 12
            let day = part == 1 ? 1 : 31
            return next(month: month, day: day, after: today)
        }
        let offset: Int
        if target == "the month" { offset = 0 }
        else if target == "next month" { offset = 1 }
        else if target.hasPrefix("next "), let month = monthNumbers[String(target.dropFirst(5).prefix(3))] {
            return part == -1
                ? nextLastDay(ofMonth: month, after: today)
                : next(month: month, day: part, after: today)
        } else if let month = monthNumbers[String(target.prefix(3))] {
            return part == -1
                ? nextLastDay(ofMonth: month, after: today)
                : next(month: month, day: part, after: today)
        } else { return nil }
        var total = today.year * 12 + (today.month - 1) + offset
        var year = total / 12, month = total % 12 + 1
        if part == -1, let last = lastDay(year: year, month: month) {
            if last > today { return last }
            total += 1
            year = total / 12
            month = total % 12 + 1
            return lastDay(year: year, month: month)
        }
        if let day = CalendarDay(year: year, month: month, day: part), day > today { return day }
        let nextTotal = total + 1
        return CalendarDay(year: nextTotal / 12, month: nextTotal % 12 + 1, day: part)
    }

    /// The first `month`/`day` after today, in this year or a later one.
    private static func next(month: Int, day: Int, after today: CalendarDay) -> CalendarDay? {
        for year in today.year...(today.year + 8) {
            if let candidate = CalendarDay(year: year, month: month, day: day), candidate > today {
                return candidate
            }
        }
        return nil
    }

    /// The first last day of `month` after today, in this year or a later one.
    private static func nextLastDay(ofMonth month: Int, after today: CalendarDay) -> CalendarDay? {
        for year in today.year...(today.year + 8) {
            if let candidate = lastDay(year: year, month: month), candidate > today { return candidate }
        }
        return nil
    }

    private static func lastDay(year: Int, month: Int) -> CalendarDay? {
        guard let first = CalendarDay(year: month == 12 ? year + 1 : year, month: month == 12 ? 1 : month + 1, day: 1) else {
            return nil
        }
        return first.adding(days: -1)
    }

    private static func matches(_ regex: NSRegularExpression, in text: String) -> [NSTextCheckingResult] {
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
    }
}

extension String {
    /// After the last comma, semicolon or end of a sentence before `end`.
    fileprivate func clauseStart(before end: Index) -> Index {
        indices[..<end].last { ",;".contains(self[$0]) || isSentenceBreak(at: $0) }.map(index(after:)) ?? startIndex
    }

    func sentenceStart(before end: Index) -> Index {
        indices[..<end].last(where: isSentenceBreak).map(index(after:)) ?? startIndex
    }

    func sentenceEnd(after start: Index) -> Index {
        indices[start...].first(where: isSentenceBreak).map(index(after:)) ?? endIndex
    }

    private func isSentenceBreak(at index: Index) -> Bool {
        let character = self[index]
        if character == "\r" || character == "\n" || character == "!" || character == "?" { return true }
        guard character == "." else { return false }
        let next = self.index(after: index)
        if index > startIndex, next < endIndex, self[self.index(before: index)].isNumber, self[next].isNumber {
            return false
        }
        var wordStart = index
        while wordStart > startIndex {
            let previous = self.index(before: wordStart)
            guard self[previous].isLetter else { break }
            wordStart = previous
        }
        let word = self[wordStart..<index].lowercased()
        let shortMonths: Set<String> = ["jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec"]
        if shortMonths.contains(word) {
            var following = next
            while following < endIndex, self[following].isWhitespace { following = self.index(after: following) }
            return !(following < endIndex && self[following].isNumber)
        }
        return true
    }
}
