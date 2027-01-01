import Foundation

/// The quiet words behind a family name.
public enum FamilyText {
    public static func details(
        _ entry: FamilyEntry, today: CalendarDay, locale: Locale = DueText.english
    ) -> String {
        var parts = [Self.relationText(entry)]
        guard let birthday = entry.member.birthday else {
            return parts.joined(separator: ", ")
        }
        if let year = birthday.year,
           let born = CalendarDay(year: year, month: birthday.month, day: birthday.day),
           born > today {
            parts.append("due on \(DueText.dateWithWeekday(born, today: today, locale: locale))")
            return parts.joined(separator: ", ")
        }
        let next = birthday.next(from: today)
        let days = today.days(until: next)
        if let year = birthday.year,
           let born = CalendarDay(year: year, month: birthday.month, day: birthday.day) {
            let months = Self.months(from: born, to: today)
            if months < 1 {
                parts.append("born \(Self.date(born, locale))")
                // A baby in the first month gets no second mention of the date.
                return parts.joined(separator: ", ")
            } else if days == 0 {
                // On the day "turns 2 today" below says it.
            } else if months < 24 {
                parts.append(months == 1 ? "1 month" : "\(months) months")
            } else if let age = birthday.turning(on: today) {
                parts.append("\(age) years old")
            }
        }
        if days <= 30 {
            let when: String
            if days == 0 { when = "today" }
            else if days == 1 { when = "tomorrow" }
            else { when = "on \(DueText.dateWithWeekday(next, today: today, locale: locale))" }
            if let age = birthday.turning(on: next) {
                parts.append("turns \(age) \(when)")
            } else {
                parts.append("birthday \(when)")
            }
        } else {
            parts.append("birthday \(Self.date(next, locale))")
        }
        return parts.joined(separator: ", ")
    }

    /// The relation in lower case, or "Amina's child" for a child through a partner. A name that
    /// ends in s gets only the apostrophe.
    private static func relationText(_ entry: FamilyEntry) -> String {
        guard let through = entry.through else { return entry.relation.rawValue }
        let first = through.firstName
        let apostrophe = first.lowercased().hasSuffix("s") ? "'" : "'s"
        return "\(first)\(apostrophe) child"
    }

    /// Complete months from `birth` to `today`.
    private static func months(from birth: CalendarDay, to today: CalendarDay) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        let utc = TimeZone(identifier: "UTC")!
        calendar.timeZone = utc
        let from = birth.date(hour: 0, in: utc)
        let to = today.date(hour: 0, in: utc)
        return calendar.dateComponents([.month], from: from, to: to).month ?? 0
    }

    /// "12 December", without a weekday.
    static func date(_ day: CalendarDay, _ locale: Locale) -> String {
        let utc = TimeZone(identifier: "UTC")!
        let formatter = DateFormatter()
        formatter.locale = locale
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        formatter.calendar = calendar
        formatter.timeZone = utc
        formatter.setLocalizedDateFormatFromTemplate("d MMMM")
        return formatter.string(from: day.date(hour: 0, in: utc))
    }
}
