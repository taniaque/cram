import Foundation

/// When the app looks at the clock again.
public enum ReminderRefresh: Sendable {
    /// The delay until the next midnight check, when the day rolls over and the reminders are
    /// planned anew. Never in the past, so a timer always gets a positive interval.
    public static func secondsUntilNextCheck(
        today: CalendarDay, from now: Date, in timeZone: TimeZone = .current
    ) -> TimeInterval {
        max(1, today.adding(days: 1).date(hour: 0, in: timeZone).timeIntervalSince(now))
    }
}
