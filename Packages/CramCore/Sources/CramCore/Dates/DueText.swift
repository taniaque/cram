import Foundation

public enum DueText {
    public static func short(_ due: CalendarDay, today: CalendarDay) -> String {
        let days = today.days(until: due)
        if days < 0 { return "\(amount(-days)) late" }
        if days == 0 { return "Today" }
        if days == 1 { return "Tomorrow" }
        return amount(days)
    }

    public static func long(_ due: CalendarDay?, today: CalendarDay, locale: Locale = .current) -> String {
        guard let due else { return "No follow-up set" }
        let days = today.days(until: due)
        if days < 0 { return "Follow-up is \(amount(-days)) late" }
        if days == 0 { return "Follow up today" }
        if days == 1 { return "Follow up tomorrow" }
        return "Follow up on \(dateWithWeekday(due, today: today, locale: locale))"
    }

    public static func date(_ day: CalendarDay, today: CalendarDay, locale: Locale = .current) -> String {
        let template = abs(day.days(until: today)) > 300 ? "d MMM yyyy" : "d MMM"
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC")!
            return calendar
        }()
        formatter.timeZone = TimeZone(identifier: "UTC")!
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: day.date(hour: 0, in: TimeZone(identifier: "UTC")!))
    }

    private static func dateWithWeekday(
        _ day: CalendarDay, today: CalendarDay, locale: Locale
    ) -> String {
        let template = abs(day.days(until: today)) > 300 ? "EEEE, d MMMM yyyy" : "EEEE, d MMMM"
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC")!
            return calendar
        }()
        formatter.timeZone = TimeZone(identifier: "UTC")!
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: day.date(hour: 0, in: TimeZone(identifier: "UTC")!))
            .replacingOccurrences(of: ", ", with: " ")
    }

    private static func amount(_ days: Int) -> String {
        switch days {
        case 1: return "1 day"
        case 2...13: return "\(days) days"
        case 14...59: return "\(rounded(days, by: 7)) weeks"
        case 60..<345: return "\(rounded(days, by: 30)) months"
        default:
            let years = max(1, rounded(days, by: 365))
            return "\(years) \(years == 1 ? "year" : "years")"
        }
    }

    private static func rounded(_ days: Int, by unit: Int) -> Int {
        (days + unit / 2) / unit
    }
}
