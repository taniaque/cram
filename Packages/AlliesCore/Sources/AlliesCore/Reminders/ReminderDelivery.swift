import Foundation

/// A delivered Allies notification, without the framework objects that own it.
public struct DeliveredReminder: Hashable, Sendable {
    public let id: String
    public let title: String
    public let body: String

    public init(id: String, title: String, body: String) {
        self.id = id
        self.title = title
        self.body = body
    }
}

extension ReminderPlanner {
    /// Delivered notifications that no longer describe the people waiting on their day.
    /// Identifiers Allies does not recognise are left alone.
    public static func deliveredToRemove(
        _ delivered: [DeliveredReminder], people: [Person], today: CalendarDay, enabled: Bool
    ) -> [String] {
        delivered.compactMap { notification in
            guard let day = day(named: notification.id) else { return nil }
            guard enabled else { return notification.id }
            // Only those waiting on that very day, so the count of the others stays out of `current`.
            let relevant = notification.id.hasPrefix("followup-") ? people.filter { $0.followUp == day } : people
            guard let current = plan(relevant, today: day, currentHour: 0)
                .first(where: { $0.id == notification.id }),
                  current.title == notification.title, tells(current.body, notification.body)
            else { return notification.id }
            return nil
        }
    }

    /// The first notification of a plan also says how many others are still waiting. That count belongs
    /// to the moment it was planned, so it does not make the notification untrue.
    private static func tells(_ current: String, _ delivered: String) -> Bool {
        guard delivered.hasPrefix(current) else { return false }
        let rest = delivered.dropFirst(current.count)
        return rest.isEmpty || rest.hasSuffix(" is still waiting.") || rest.hasSuffix(" are still waiting.")
    }
}
