import Foundation

public enum DueText {
    /// Allies speaks British English everywhere, whatever the Mac is set to.
    public static let english = Locale(identifier: "en_GB")

    /// How long ago something happened, in the largest useful whole unit.
    public static func ago(_ day: CalendarDay, today: CalendarDay) -> String {
        let days = day.days(until: today)
        if days <= 0 { return "Today" }
        if days == 1 { return "Yesterday" }
        if days < 14 { return "\(days) days ago" }
        if days < 60 { return "\(days / 7) weeks ago" }
        var months = (today.year - day.year) * 12 + today.month - day.month
        // The last month only counts once it is over.
        if today.adding(months: -months) < day { months -= 1 }
        if months < 12 { return "\(max(2, months)) months ago" }
        return months < 24 ? "A year ago" : "\(months / 12) years ago"
    }

    public static func short(_ due: CalendarDay, today: CalendarDay) -> String {
        let days = today.days(until: due)
        if days < 0 { return date(due, today: today) }
        if days == 0 { return "Today" }
        if days == 1 { return "Tomorrow" }
        return amount(days)
    }

    /// The words for a person: when the day has passed and there is history, how long ago you
    /// were last in touch, rather than the day itself.
    public static func short(for person: Person, today: CalendarDay) -> String? {
        guard let due = person.followUp else { return nil }
        if due < today, let newest = person.history.first {
            return ago(newest.day, today: today)
        }
        return short(due, today: today)
    }

    public static func long(_ due: CalendarDay?, today: CalendarDay, locale: Locale = english) -> String {
        guard let due else { return "No follow-up set" }
        let days = today.days(until: due)
        if days < 0 { return "Planned for \(dateWithWeekday(due, today: today, locale: locale))" }
        if days == 0 { return "Follow up today" }
        if days == 1 { return "Follow up tomorrow" }
        return "Follow up on \(dateWithWeekday(due, today: today, locale: locale))"
    }

    /// The words for a person, with their history: "Last in touch 3 weeks ago", or the day an
    /// unanswered entry stands since. A day that has passed without history keeps its own words.
    public static func long(for person: Person, today: CalendarDay, locale: Locale = english) -> String {
        guard let due = person.followUp else { return "No follow-up set" }
        guard due < today, let newest = person.history.first else {
            return long(due, today: today, locale: locale)
        }
        if let noReply = person.noReplySince {
            return "No reply since \(fullDate(noReply, today: today, locale: locale))"
        }
        return "Last in touch \(lowerFirst(ago(newest.day, today: today)))"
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

    /// "6 December", with the year only when `date` would show it.
    private static func fullDate(_ day: CalendarDay, today: CalendarDay, locale: Locale) -> String {
        format(day, far(day, today) ? "d MMMM yyyy" : "d MMMM", locale)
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

    /// "Yesterday" and "A year ago" read as small words after "Last in touch".
    private static func lowerFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).lowercased() + String(text.dropFirst())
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
