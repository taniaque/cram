import AlliesCore
import Foundation
import UserNotifications

@MainActor
final class ReminderService {
    private let center: UNUserNotificationCenter
    private let onOpen: @Sendable @MainActor (String) -> Void
    private let onPermission: @Sendable @MainActor (UNAuthorizationStatus) -> Void
    private let delegate: NotificationDelegate
    private var requested = false
    private var status: UNAuthorizationStatus?
    private var wanted: (people: [Person], today: CalendarDay, hour: Int)?
    private var planning: Task<Void, Never>?

    init(
        center: UNUserNotificationCenter = .current(),
        open: @escaping @Sendable @MainActor (String) -> Void,
        permission: @escaping @Sendable @MainActor (UNAuthorizationStatus) -> Void
    ) {
        self.center = center
        self.onOpen = open
        self.onPermission = permission
        self.delegate = NotificationDelegate(open: open)
        center.delegate = delegate
        Task { _ = await self.refreshPermission() }
    }

    func libraryChanged(_ people: [Person], today: CalendarDay, enabled: Bool, hour: Int) {
        guard enabled else {
            wanted = nil
            center.removeAllPendingNotificationRequests()
            let previous = planning
            planning = Task { [weak self] in
                await previous?.value
                await self?.removeDelivered(enabled: false, people: [], today: today)
            }
            return
        }
        wanted = (people, today, hour)
        // One at a time: a change made while macOS asks for permission is planned after the answer.
        let previous = planning
        planning = Task { [weak self] in
            await previous?.value
            await self?.askAndSchedule()
        }
    }

    /// Used when the app closes. Does not wait for an unanswered permission question.
    func finish() async {
        _ = await refreshPermission()
        await schedule()
    }

    private func askAndSchedule() async {
        guard let wanted else { return }
        if !requested, ReminderPlanner.hasSomethingToRemember(wanted.people) {
            requested = true
            do {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                requested = false
            }
        }
        _ = await refreshPermission()
        await schedule()
    }

    /// Returns true when System Settings changed the answer.
    func refreshPermission() async -> Bool {
        let current = await center.notificationSettings().authorizationStatus
        guard current != status else { return false }
        status = current
        onPermission(current)
        return true
    }

    private func deliveredNotifications() async -> [DeliveredReminder] {
        await withCheckedContinuation { continuation in
            center.getDeliveredNotifications { @Sendable notifications in
                continuation.resume(returning: notifications.map {
                    DeliveredReminder(
                        id: $0.request.identifier,
                        title: $0.request.content.title,
                        body: $0.request.content.body
                    )
                })
            }
        }
    }

    private func removeDelivered(enabled: Bool, people: [Person], today: CalendarDay) async {
        let delivered = await deliveredNotifications()
        let obsolete = ReminderPlanner.deliveredToRemove(
            delivered, people: people, today: today, enabled: enabled
        )
        if !obsolete.isEmpty { center.removeDeliveredNotifications(withIdentifiers: obsolete) }
    }

    /// Replaces the waiting notifications with a plan for the newest state of the library.
    private func schedule() async {
        guard let status else { return }
        let delivered = await deliveredNotifications()
        guard let state = wanted else { return }
        center.removeAllPendingNotificationRequests()
        guard status == .authorized || status == .provisional else {
            let obsolete = ReminderPlanner.deliveredToRemove(
                delivered, people: state.people, today: state.today, enabled: false
            )
            if !obsolete.isEmpty { center.removeDeliveredNotifications(withIdentifiers: obsolete) }
            return
        }
        let plan = ReminderPlanner.plan(
            state.people, today: state.today,
            currentHour: Calendar.current.component(.hour, from: Date()), hour: state.hour
        )
        let obsolete = ReminderPlanner.deliveredToRemove(
            delivered, people: state.people, today: state.today, enabled: true
        )
        if !obsolete.isEmpty { center.removeDeliveredNotifications(withIdentifiers: obsolete) }
        for reminder in plan {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.userInfo = ["reminder": reminder.id]
            content.sound = .default
            let components = DateComponents(
                calendar: Calendar(identifier: .gregorian),
                year: reminder.day.year, month: reminder.day.month, day: reminder.day.day,
                hour: reminder.hour
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger)
            center.add(request, withCompletionHandler: nil)
        }
    }
}

private nonisolated final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let onOpen: @Sendable @MainActor (String) -> Void

    init(open: @escaping @Sendable @MainActor (String) -> Void) {
        self.onOpen = open
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let id = response.notification.request.content.userInfo["reminder"] as? String else { return }
        await onOpen(id)
    }

    /// Without this a reminder stays silent while Allies is the active app.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [.banner, .sound] }
}
