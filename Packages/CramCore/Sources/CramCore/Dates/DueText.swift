import Foundation

public enum DueText {
    /// Cram speaks British English everywhere, whatever the Mac is set to.
    public static let english = Locale(identifier: "en_GB")

    public static func short(_ due: CalendarDay, today: CalendarDay) -> String {
        let days = today.days(until: due)
        if days < 0 { return "\(amount(-days)) late" }
        if days == 0 { return "Today" }
        if days == 1 { return "Tomorrow" }
        return amount(days)
    }

    public static func long(_ due: CalendarDay?, today: CalendarDay, locale: Locale = english) -> String {
        guard let due else { return "No follow-up set" }
        let days = today.days(until: due)
        if days < 0 { return "Follow-up is \(amount(-days)) late" }
        if days == 0 { return "Follow up today" }
        if days == 1 { return "Follow up tomorrow" }
        return "Follow up on \(dateWithWeekday(due, today: today, locale: locale))"
    }

    /// "6 Jan", with the year only when the day is far enough away to be mistaken.
    public static func date(_ day: CalendarDay, today: CalendarDay, locale: Locale = english) -> String {
        format(day, far(day, today) ? "d MMM yyyy" : "d MMM", locale)
    }

    /// "Wednesday 6 January", for the places with room to say it in full.
    public static func dateWithWeekday(
        _ day: CalendarDay, today: CalendarDay, locale: Locale = english
    ) -> String {
        format(day, far(day, today) ? "EEEE d MMMM yyyy" : "EEEE d MMMM", locale)
            .replacingOccurrences(of: ", ", with: " ")
    }

    private static func far(_ day: CalendarDay, _ today: CalendarDay) -> Bool {
        abs(day.days(until: today)) > 300
    }

    private static func format(_ day: CalendarDay, _ template: String, _ locale: Locale) -> String {
        let utc = TimeZone(identifier: "UTC")!
        let formatter = DateFormatter()
        formatter.locale = locale
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        formatter.calendar = calendar
        formatter.timeZone = utc
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: day.date(hour: 0, in: utc))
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
