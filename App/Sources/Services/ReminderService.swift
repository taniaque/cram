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

    func libraryChanged(_ people: [Person], today: CalendarDay) {
        pending?.cancel()
        revision += 1
        let currentRevision = revision
        if people.contains(where: { $0.followUp != nil }), !requested {
            permissionPending = true
        } else if !people.contains(where: { $0.followUp != nil }) {
            permissionPending = false
        }
        let requestPermission = permissionPending
        pending = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            await self?.replaceNotifications(
                people: people, today: today, requestPermission: requestPermission, revision: currentRevision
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
        people: [Person], today: CalendarDay, requestPermission: Bool, revision: Int
    ) async {
        if requestPermission {
            permissionPending = false
            if !requested {
                requested = true
                do {
                    _ = try await center.requestAuthorization(options: [.alert, .sound])
                } catch {
                    requested = false
                    permissionPending = true
                }
            }
        }
        await refreshPermission()
        guard revision == self.revision else { return }
        let hour = Calendar.current.component(.hour, from: Date())
        let plan = ReminderPlanner.plan(people, today: today, currentHour: hour)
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

private nonisolated final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    private let onOpen: @Sendable @MainActor (String) -> Void

    init(open: @escaping @Sendable @MainActor (String) -> Void) {
        self.onOpen = open
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) async {
        let id = response.notification.request.content.userInfo["reminder"] as? String
        if let id { await onOpen(id) }
        completionHandler()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) async {
        completionHandler([.banner, .sound])
    }
}
