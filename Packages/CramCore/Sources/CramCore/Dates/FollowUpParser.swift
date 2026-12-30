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
    private static let cueRegex = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:follow[ \t-]?up|remind[ \t]+me|check[ \t]+in|check[ \t]+back|catch[ \t]+up|ping|call[ \t]+back|get[ \t]+back|talk[ \t]+again|speak[ \t]+again|again)(?![\p{L}\p{N}])"#, options: [.caseInsensitive])
    private static let relativeRegex = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:tomorrow|in\s+(?:[1-9][0-9]{0,2}|an?|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)\s+(?:days?|weeks?|months?|years?)|next\s+(?:week|month|year))(?![\p{L}\p{N}])"#, options: [.caseInsensitive])
    private static let weekdayRegex = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:on|next|this)[ \t]+(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)(?![\p{L}\p{N}])"#, options: [.caseInsensitive])
    private static let absoluteRegex = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:(?:on[ \t]+)?(?:(?:[0-9]{1,2})(?:st|nd|rd|th)?[ \t]+(?:of[ \t]+)?"# + month + #"(?:[ \t]*,?[ \t]+[0-9]{4})?|"# + month + #"[ \t]+(?:[0-9]{1,2})(?:st|nd|rd|th)?(?:[ \t]*,?[ \t]+[0-9]{4})?|[0-9]{4}-[0-9]{2}-[0-9]{2}))(?![\p{L}\p{N}])"#, options: [.caseInsensitive])

    private static let weekdayNumbers = ["sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4,
                                        "thursday": 5, "friday": 6, "saturday": 7]
    private static let numberWords = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4,
                                     "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
                                     "ten": 10, "eleven": 11, "twelve": 12]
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
        return result.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private static func relative(_ nsRange: NSRange, in text: String) -> Candidate? {
        guard let range = range(nsRange, in: text) else { return nil }
        let phrase = text[range].lowercased().split(whereSeparator: \.isWhitespace)
        let relative = phrase.first == "tomorrow" || phrase.first == "in" || phrase.first == "next"
        return Candidate(range: range, relative: relative) { today in
            if phrase.first == "tomorrow" { return today.adding(days: 1) }
            if phrase.first == "next" {
                switch phrase[1] {
                case "week": return today.adding(days: 7)
                case "month": return today.adding(months: 1)
                default: return today.adding(months: 12)
                }
            }
            let number = numberWords[String(phrase[1])] ?? Int(phrase[1]) ?? 0
            let unit = phrase[2].hasSuffix("s") ? phrase[2].dropLast() : phrase[2]
            switch unit {
            case "day": return today.adding(days: number)
            case "week": return today.adding(days: number * 7)
            case "month": return today.adding(months: number)
            default: return today.adding(months: number * 12)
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

    private static func matches(_ regex: NSRegularExpression, in text: String) -> [NSTextCheckingResult] {
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private static func range(_ nsRange: NSRange, in text: String) -> Range<String.Index>? {
        Range(nsRange, in: text)
    }
}

private extension String {
    func sentenceEnd(after start: Index) -> Index {
        guard let index = rangeOfCharacter(from: CharacterSet(charactersIn: ".!?\r\n"), range: start..<endIndex)?.lowerBound else { return endIndex }
        return self.index(after: index)
    }
}
