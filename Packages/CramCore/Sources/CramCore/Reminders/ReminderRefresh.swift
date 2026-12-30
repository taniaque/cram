import Foundation

/// When the follow-up reminders are planned anew.
public enum ReminderRefresh: Sendable {
    /// A changed library or a changed day always plans anew. So does a look at the clock (a
    /// wake, the midnight timer, an opened reminder) even when nothing has changed: the hour
    /// may have passed the reminder hour, so today's reminder can appear or disappear.
    public static func needed(libraryChanged: Bool, dayChanged: Bool, timePassed: Bool) -> Bool {
        libraryChanged || dayChanged || timePassed
    }

    /// The delay until the next midnight check, when the day rolls over and the reminders are
    /// planned anew. Never in the past, so a timer always gets a positive interval.
    public static func secondsUntilNextCheck(
        today: CalendarDay, from now: Date, in timeZone: TimeZone = .current
    ) -> TimeInterval {
        max(1, today.adding(days: 1).date(hour: 0, in: timeZone).timeIntervalSince(now))
    }
}
