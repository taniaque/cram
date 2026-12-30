import Foundation

public struct FollowUpMatch: Equatable, Sendable {
    public let day: CalendarDay
    public let range: Range<String.Index>
}

public enum FollowUpParser {
    public static func parse(_ text: String, today: CalendarDay) -> FollowUpMatch? {
        guard (1...9999).contains(today.year) else { return nil }
        if let cue = cues(in: text).last {
            let sentenceEnd = text.sentenceEnd(after: cue.range.upperBound)
            guard let candidate = candidates(in: text).first(where: {
                $0.range.lowerBound >= cue.range.upperBound && $0.range.upperBound <= sentenceEnd
            }), let day = candidate.day(today), day > today else { return nil }
            return FollowUpMatch(day: day, range: candidate.range)
        }

        guard let last = text.indices.reversed().first(where: {
            let character = text[$0]
            return !character.isWhitespace && !character.isPunctuation
        }) else { return nil }
        let end = text.index(after: last)
        guard let candidate = candidates(in: text).last,
              candidate.range.upperBound == end,
              candidate.relative,
              let day = candidate.day(today), day > today else { return nil }
        return FollowUpMatch(day: day, range: candidate.range)
    }

    internal static func withoutFollowUp(_ text: String) -> String {
        guard let cue = cues(in: text).last else { return text }
        let sentenceEnd = text.sentenceEnd(after: cue.range.upperBound)
        let end: String.Index
        if let candidate = candidates(in: text).first(where: {
            $0.range.lowerBound >= cue.range.upperBound && $0.range.upperBound <= sentenceEnd
        }) {
            end = candidate.range.upperBound
        } else {
            end = cue.range.upperBound
        }
        var result = text
        result.removeSubrange(cue.range.lowerBound..<end)
        return result
    }

    private struct Cue {
        let range: Range<String.Index>
    }

    private struct Candidate {
        let range: Range<String.Index>
        let relative: Bool
        let day: (CalendarDay) -> CalendarDay?
    }

    private static let month = #"(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t(?:ember)?)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)"#
    private static let amount = #"(?:[1-9][0-9]{0,2}-[1-9][0-9]{0,2}|[1-9][0-9]{0,2}|an?|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|a[ \t]+couple[ \t]+of|couple[ \t]+of|a[ \t]+few)"#
    private static let unit = #"(?:months?|years?|weeks?|days?|mths?|wks?|mth|wk|[dwmy])"#
    private static let cueRegex = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:follow[ \t-]?up|remind[ \t]+me|check[ \t]+in|check[ \t]+back|catch[ \t]+up|ping|call[ \t]+back|get[ \t]+back|talk[ \t]+again|speak[ \t]+again|circle[ \t]+back|touch[ \t]+base|reconnect|chase|nudge|f/u|fu|again)(?![\p{L}\p{N}])"#, options: [.caseInsensitive])
    private static let relativeRegex = try! NSRegularExpression(pattern:
        #"(?<![\p{L}\p{N}])(?:tomorrow|next[ \t]+(?:week|month|year)|the[ \t]+week[ \t]+after[ \t]+next|in[ \t]+a[ \t]+fortnight|in[ \t]+half[ \t]+a[ \t]+year|in[ \t]+"# + amount + #"[ \t]*"# + unit + #"(?:'s?)?[ \t]+time|in[ \t]+"# + amount + #"[ \t]*"# + unit + #"|"# + amount + #"[ \t]+"# + unit + #"[ \t]+from[ \t]+now)(?![\p{L}\p{N}])"#, options: [.caseInsensitive])
    private static let weekdayRegex = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:(?:on|next|this)[ \t]+)?(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday|Mon|Tues?|Wed|Thurs?|Fri|Sat|Sun)(?![\p{L}\p{N}])"#, options: [.caseInsensitive])
    private static let absoluteRegex = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:(?:on[ \t]+)?(?:(?:[0-9]{1,2})(?:st|nd|rd|th)?[ \t]+(?:of[ \t]+)?"# + month + #"(?:[ \t]*,?[ \t]+[0-9]{4})?|"# + month + #"[ \t]+(?:[0-9]{1,2})(?:st|nd|rd|th)?(?:[ \t]*,?[ \t]+[0-9]{4})?|[0-9]{4}-[0-9]{2}-[0-9]{2}))(?![\p{L}\p{N}])"#, options: [.caseInsensitive])
    private static let markerRegex = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(end|start|beginning|early|mid|middle)[ \t-]*(?:of[ \t]+)?(the[ \t]+month|next[ \t]+month|the[ \t]+year|"# + month + #")(?![\p{L}\p{N}])"#, options: [.caseInsensitive])
    private static let unitAtEndRegex = try! NSRegularExpression(pattern: #"(months?|years?|weeks?|days?|mths?|wks?|mth|wk|[dwmy])$"#, options: [.caseInsensitive])

    private static let weekdayNumbers = ["sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4,
                                        "thursday": 5, "friday": 6, "saturday": 7,
                                        "sun": 1, "mon": 2, "tue": 3, "tues": 3, "wed": 4,
                                        "thu": 5, "thur": 5, "thurs": 5, "fri": 6, "sat": 7]
    private static let numberWords = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4,
                                     "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
                                     "ten": 10, "eleven": 11, "twelve": 12,
                                     "a couple of": 2, "couple of": 2, "a few": 3]
    private static let monthNumbers = ["jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
                                      "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12]

    private static func cues(in text: String) -> [Cue] {
        matches(cueRegex, in: text).compactMap { match in
            guard let range = range(match.range, in: text) else { return nil }
            return Cue(range: range)
        }
    }

    private static func candidates(in text: String) -> [Candidate] {
        var result: [Candidate] = []
        for match in matches(relativeRegex, in: text) {
            if let candidate = relative(match.range, in: text) {
                result.append(candidate)
            }
        }
        for match in matches(weekdayRegex, in: text) {
            guard let range = range(match.range, in: text),
                  let last = text[range].lowercased().split(whereSeparator: \.isWhitespace).last,
                  let weekday = weekdayNumbers[String(last)] else { continue }
            let relative = text[range].lowercased().hasPrefix("next")
            result.append(Candidate(range: range, relative: relative) { today in
                let days = (weekday - today.weekday + 7) % 7
                return today.adding(days: days == 0 ? 7 : days)
            })
        }
        for match in matches(absoluteRegex, in: text) {
            if let candidate = absolute(match.range, in: text) {
                result.append(candidate)
            }
        }
        for match in matches(markerRegex, in: text) {
            if let candidate = marker(match, in: text) {
                result.append(candidate)
            }
        }
        return result.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private static func relative(_ nsRange: NSRange, in text: String) -> Candidate? {
        guard let range = range(nsRange, in: text) else { return nil }
        return Candidate(range: range, relative: true) { today in
            var words = text[range].lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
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
            switch unit {
            case "d": return today.adding(days: number)
            case "w", "wk", "wks": return today.adding(days: number * 7)
            case "m", "mth", "mths": return today.adding(months: number)
            case "y": return today.adding(months: number * 12)
            default:
                switch unit.hasSuffix("s") ? unit.dropLast() : Substring(unit) {
                case "day": return today.adding(days: number)
                case "week": return today.adding(days: number * 7)
                case "month": return today.adding(months: number)
                default: return today.adding(months: number * 12)
                }
            }
        }
    }

    private static func absolute(_ nsRange: NSRange, in text: String) -> Candidate? {
        guard let range = range(nsRange, in: text) else { return nil }
        return Candidate(range: range, relative: false) { today in
            let phrase = text[range].lowercased()
            if let day = CalendarDay(phrase.split(whereSeparator: \.isWhitespace).last.map(String.init) ?? "") {
                return day
            }
            let words = phrase.split(whereSeparator: \.isWhitespace).map(String.init)
            let iso = words.last?.split(separator: "-") ?? []
            if iso.count == 3, iso[0].count == 4,
               let year = Int(iso[0]), let month = Int(iso[1]), let day = Int(iso[2]) {
                return CalendarDay(year: year, month: month, day: day)
            }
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
            guard let year else {
                for year in today.year...(today.year + 8) {
                    if let result = CalendarDay(year: year, month: month, day: day), result > today {
                        return result
                    }
                }
                return nil
            }
            return CalendarDay(year: year, month: month, day: day)
        }
    }

    /// "end of March" is the last day of it, "start of March" and "early March" the first, "mid March" the 15th.
    private static func marker(_ match: NSTextCheckingResult, in text: String) -> Candidate? {
        guard let range = range(match.range, in: text),
              let markerRange = group(1, of: match, in: text),
              let targetRange = group(2, of: match, in: text) else { return nil }
        let marker = text[markerRange].lowercased()
        let target = text[targetRange].lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return Candidate(range: range, relative: false) { today in
            let part: Int
            switch marker {
            case "end": part = -1
            case "mid", "middle": part = 15
            default: part = 1
            }
            if target == "the year" {
                if part == 15 { return nil }
                let month = part == 1 ? 1 : 12
                let day = part == 1 ? 1 : 31
                return Self.next(month: month, day: day, after: today)
            }
            let offset: Int
            if target == "the month" { offset = 0 }
            else if target == "next month" { offset = 1 }
            else if let month = monthNumbers[String(target.prefix(3))] {
                return Self.next(month: month, day: part == -1 ? 31 : part, after: today, lastDay: part == -1)
            } else { return nil }
            var total = today.year * 12 + (today.month - 1) + offset
            var year = total / 12, month = total % 12 + 1
            if part == -1, let last = Self.lastDay(year: year, month: month) {
                if last > today { return last }
                total += 1
                year = total / 12
                month = total % 12 + 1
                return Self.lastDay(year: year, month: month)
            }
            if let day = CalendarDay(year: year, month: month, day: part), day > today { return day }
            let nextTotal = total + 1
            return CalendarDay(year: nextTotal / 12, month: nextTotal % 12 + 1, day: part)
        }
    }

    /// The first day of `month`/`day` (or its last, when `lastDay`) that is after `today`.
    private static func next(month: Int, day: Int, after today: CalendarDay, lastDay: Bool = false) -> CalendarDay? {
        for year in today.year...(today.year + 8) {
            let candidate = lastDay ? Self.lastDay(year: year, month: month) : CalendarDay(year: year, month: month, day: day)
            if let candidate, candidate > today { return candidate }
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

    private static func range(_ nsRange: NSRange, in text: String) -> Range<String.Index>? {
        Range(nsRange, in: text)
    }

    private static func group(_ index: Int, of match: NSTextCheckingResult, in text: String) -> Range<String.Index>? {
        Range(match.range(at: index), in: text)
    }
}

private extension String {
    func sentenceEnd(after start: Index) -> Index {
        guard let index = rangeOfCharacter(from: CharacterSet(charactersIn: ".!?\r\n"), range: start..<endIndex)?.lowerBound else { return endIndex }
        return self.index(after: index)
    }
}
