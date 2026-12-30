import Foundation

/// How often the owner wants to hear from someone: a count of weeks or months.
/// Stored as one ISO 8601 duration string, such as "P2W" or "P3M".
public struct Rhythm: Hashable, Codable, Sendable {
    enum Unit: String, Hashable, Sendable {
        case weeks, months
    }

    let count: Int
    let unit: Unit

    init(count: Int, unit: Unit) {
        self.count = count
        self.unit = unit
    }

    /// "Every week", "Every 6 weeks", "Every month", "Every 3 months", "Every year".
    public var title: String {
        if unit == .months && count == 12 { return "Every year" }
        let noun = unit == .weeks ? "week" : "month"
        return count == 1 ? "Every \(noun)" : "Every \(count) \(noun)s"
    }

    /// The next follow-up after `day`, keeping the day of the month where the calendar can.
    public func next(after day: CalendarDay) -> CalendarDay {
        switch unit {
        case .weeks: return day.adding(days: count * 7)
        case .months: return day.adding(months: count)
        }
    }

    public static let choices: [Rhythm] = [
        Rhythm(count: 2, unit: .weeks),
        Rhythm(count: 1, unit: .months),
        Rhythm(count: 6, unit: .weeks),
        Rhythm(count: 3, unit: .months),
        Rhythm(count: 6, unit: .months),
        Rhythm(count: 12, unit: .months),
    ]

    /// The stored string, such as "P3M".
    var text: String { "P\(count)\(unit == .weeks ? "W" : "M")" }

    /// Reads "P2W" and "P3M". Anything else is no rhythm, and so are zero, negative and
    /// absurdly large counts; the bound keeps the date arithmetic far from overflow.
    init?(_ text: String) {
        guard text.count > 2, text.first == "P", let last = text.last else { return nil }
        let unit: Unit
        switch last {
        case "W": unit = .weeks
        case "M": unit = .months
        default: return nil
        }
        let digits = text.dropFirst().dropLast()
        guard digits.allSatisfy({ $0.isASCII && $0.isNumber }),
              let count = Int(digits), (1...1000).contains(count)
        else { return nil }
        self.init(count: count, unit: unit)
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.singleValueContainer()
        let text = try box.decode(String.self)
        guard let rhythm = Rhythm(text) else {
            throw DecodingError.dataCorruptedError(in: box, debugDescription: "Not a rhythm: \(text)")
        }
        self = rhythm
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.singleValueContainer()
        try box.encode(text)
    }
}
