import Foundation

extension ReminderPlanner {
    /// The day a reminder id names, such as "followup-2027-01-13" or "birthday-2027-01-09",
    /// the id formats `plan` makes. Nil for any other text.
    public static func day(named reminderID: String) -> CalendarDay? {
        for prefix in ["followup-", "birthday-"] where reminderID.hasPrefix(prefix) {
            return CalendarDay(String(reminderID.dropFirst(prefix.count)))
        }
        return nil
    }

    /// The first person to show when a reminder is opened. The whole day counts, so the hour
    /// does not hide anyone whose reminder has already fired. Nil when no reminder matches.
    public static func person(toShowFor reminderID: String, in people: [Person]) -> Person.ID? {
        guard let day = day(named: reminderID) else { return nil }
        return plan(people, today: day, currentHour: 0)
            .first(where: { $0.id == reminderID })?.people.first
    }
}
