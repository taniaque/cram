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
    private var authorised = false
    private var lastStatus: UNAuthorizationStatus?
    private var pending: Task<Void, Never>?
    private var revision = 0
    private var permissionPending = false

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
        pending?.cancel()
        revision += 1
        let currentRevision = revision
        center.removeAllPendingNotificationRequests()
        guard enabled else {
            permissionPending = false
            return
        }
        if people.contains(where: { $0.followUp != nil }), !requested {
            permissionPending = true
        } else if !people.contains(where: { $0.followUp != nil }) {
            permissionPending = false
        }
        let requestPermission = permissionPending
        pending = Task { [weak self] in
            await self?.replaceNotifications(
                people: people, today: today, enabled: enabled, hour: hour,
                requestPermission: requestPermission, revision: currentRevision
            )
        }
    }

    func refreshPermission() async {
        let settings = await center.notificationSettings()
        updatePermission(settings.authorizationStatus)
    }

    private func updatePermission(_ status: UNAuthorizationStatus) {
        authorised = status == .authorized || status == .provisional
        guard status != lastStatus else { return }
        lastStatus = status
        onPermission(status)
    }

    private func replaceNotifications(
        people: [Person], today: CalendarDay, enabled: Bool, hour: Int,
        requestPermission: Bool, revision: Int
    ) async {
        guard enabled, revision == self.revision else { return }
        if requestPermission {
            permissionPending = false
            if !requested {
                requested = true
                do {
                    _ = try await center.requestAuthorization(options: [.alert, .sound])
                } catch {
                    requested = false
                    if revision == self.revision { permissionPending = true }
                }
            }
        }
        await refreshPermission()
        guard enabled, revision == self.revision else { return }
        let currentHour = Calendar.current.component(.hour, from: Date())
        let plan = ReminderPlanner.plan(people, today: today, currentHour: currentHour, hour: hour)
        replaceWaitingNotifications(with: plan)
    }

    private func replaceWaitingNotifications(with plan: [Reminder]) {
        center.removeAllPendingNotificationRequests()
        guard authorised else { return }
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
