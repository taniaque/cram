import CramCore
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
        Task { await self.refreshPermission() }
    }

    func libraryChanged(_ people: [Person], today: CalendarDay, enabled: Bool, hour: Int) {
        guard enabled else {
            wanted = nil
            center.removeAllPendingNotificationRequests()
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
        schedule()
        await refreshPermission()
    }

    private func askAndSchedule() async {
        guard let wanted else { return }
        if !requested, wanted.people.contains(where: { $0.followUp != nil }) {
            requested = true
            do {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                requested = false
            }
        }
        await refreshPermission()
        schedule()
    }

    private func refreshPermission() async {
        let current = await center.notificationSettings().authorizationStatus
        guard current != status else { return }
        status = current
        onPermission(current)
    }

    /// Replaces the waiting notifications with a plan for the newest state of the library.
    private func schedule() {
        guard let wanted, let status else { return }
        center.removeAllPendingNotificationRequests()
        guard status == .authorized || status == .provisional else { return }
        let plan = ReminderPlanner.plan(
            wanted.people, today: wanted.today,
            currentHour: Calendar.current.component(.hour, from: Date()), hour: wanted.hour
        )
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
            center.add(request)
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

    /// Without this a reminder stays silent while Cram is the active app.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [.banner, .sound] }
}
