import Foundation

/// A date without a time or time zone, so a follow-up on 14 March stays on 14 March when you travel.
/// Stored as "2027-03-14".
public struct CalendarDay: Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Returns nil when the date does not exist, such as 30 February.
    public init?(year: Int, month: Int, day: Int) {
        let parts = DateComponents(year: year, month: month, day: day)
        guard let date = Self.gregorian.date(from: parts),
              Self.gregorian.dateComponents([.year, .month, .day], from: date) == parts
        else { return nil }
        (self.year, self.month, self.day) = (year, month, day)
    }

    /// The day it is at `date` for someone in `timeZone`.
    public init(_ date: Date, in timeZone: TimeZone = .current) {
        var calendar = Self.gregorian
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        (year, month, day) = (parts.year!, parts.month!, parts.day!)
    }

    public static func today(in timeZone: TimeZone = .current) -> CalendarDay { CalendarDay(Date(), in: timeZone) }

    public func adding(days: Int) -> CalendarDay { shifted(.day, by: days) }

    /// Keeps the day of the month where it can: 31 January plus one month is the last day of February.
    public func adding(months: Int) -> CalendarDay { shifted(.month, by: months) }

    /// Days from this day to `other`. Negative when `other` is earlier.
    public func days(until other: CalendarDay) -> Int {
        Self.gregorian.dateComponents([.day], from: utcMidnight, to: other.utcMidnight).day!
    }

    /// 1 is Sunday, 7 is Saturday, as in Foundation.
    public var weekday: Int { Self.gregorian.component(.weekday, from: utcMidnight) }

    /// The moment this day reaches `hour` in `timeZone`.
    public func date(hour: Int = 0, in timeZone: TimeZone = .current) -> Date {
        var calendar = Self.gregorian
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    public static func < (a: CalendarDay, b: CalendarDay) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    private static let gregorian: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private var utcMidnight: Date {
        Self.gregorian.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func shifted(_ unit: Calendar.Component, by amount: Int) -> CalendarDay {
        let date = Self.gregorian.date(byAdding: unit, value: amount, to: utcMidnight)!
        return CalendarDay(date, in: TimeZone(identifier: "UTC")!)
    }
}

extension CalendarDay: Codable, CustomStringConvertible {
    public var description: String {
        func pad(_ n: Int, _ width: Int) -> String {
            let text = String(n)
            return String(repeating: "0", count: max(0, width - text.count)) + text
        }
        return "\(pad(year, 4))-\(pad(month, 2))-\(pad(day, 2))"
    }

    public init?(_ text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 3, let y = parts[0], let m = parts[1], let d = parts[2] else { return nil }
        self.init(year: y, month: m, day: d)
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.singleValueContainer()
        let text = try box.decode(String.self)
        guard let day = CalendarDay(text) else {
            throw DecodingError.dataCorruptedError(in: box, debugDescription: "Not a date: \(text)")
        }
        self = day
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.singleValueContainer()
        try box.encode(description)
    }
}
