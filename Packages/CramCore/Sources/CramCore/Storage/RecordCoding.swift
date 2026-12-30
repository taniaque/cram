import Foundation

internal enum RecordCoding {
    private static let dateFormatter = UTCDateFormatter()

    /// One line for a whole backup: a third smaller, and still text that any editor opens.
    static var compactEncoder: JSONEncoder {
        let encoder = encoder
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(dateFormatter.string(from: date))
        }
        return encoder
    }

    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            return try RecordDate.parse(text)
        }
        return decoder
    }
}

private final class UTCDateFormatter: @unchecked Sendable {
    private let lock = NSLock()
    private let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    func string(from date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return formatter.string(from: date)
    }
}

// Parsing the writer's fixed UTC millisecond format directly keeps large loads fast.
private enum RecordDate {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    static func parse(_ text: String) throws -> Date {
        let bytes = Array(text.utf8)
        guard bytes.count == 20 || bytes.count == 24,
              bytes[4] == 45, bytes[7] == 45, bytes[13] == 58, bytes[16] == 58
        else { throw invalid(text) }

        func number(_ range: Range<Int>) -> Int? {
            var value = 0
            for index in range {
                let byte = bytes[index]
                guard (48...57).contains(byte) else { return nil }
                value = value * 10 + Int(byte - 48)
            }
            return value
        }
        guard let year = number(0..<4), let month = number(5..<7), let day = number(8..<10),
              let hour = number(11..<13), let minute = number(14..<16), let second = number(17..<19)
        else { throw invalid(text) }
        var milliseconds = 0
        if bytes.count == 24 {
            guard bytes[19] == 46, bytes[23] == 90, let value = number(20..<23) else { throw invalid(text) }
            milliseconds = value
        } else if bytes[19] != 90 {
            throw invalid(text)
        }

        let components = DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute, second: second
        )
        guard let date = calendar.date(from: components) else { throw invalid(text) }
        let parsed = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: date
        )
        guard parsed.year == year, parsed.month == month, parsed.day == day,
              parsed.hour == hour, parsed.minute == minute, parsed.second == second
        else { throw invalid(text) }
        return Date(timeIntervalSince1970: date.timeIntervalSince1970 + Double(milliseconds) / 1_000)
    }

    private static func invalid(_ text: String) -> DecodingError {
        return .dataCorrupted(.init(codingPath: [], debugDescription: "Not a date: \(text)"))
    }
}
