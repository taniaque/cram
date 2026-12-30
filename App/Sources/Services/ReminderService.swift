import CramCore
import Foundation
import UserNotifications

actor ReminderService {
    private let center: UNUserNotificationCenter
    private let onOpen: @Sendable @MainActor (String) -> Void
    private let onPermission: @Sendable @MainActor (UNAuthorizationStatus) -> Void
    private let delegate: NotificationDelegate
    private var requested = false
    private var authorised = false
    private var lastStatus: UNAuthorizationStatus?
    private var pending: Task<Void, Never>?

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
        let hasFollowUp = people.contains { $0.followUp != nil }
        pending = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            await self?.replaceNotifications(people: people, today: today, requestPermission: hasFollowUp)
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
        await onPermission(status)
    }

    private func replaceNotifications(people: [Person], today: CalendarDay, requestPermission: Bool) async {
        if requestPermission && !requested {
            requested = true
            do {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                // The permission callback reports the current status in plain words.
            }
        }
        await refreshPermission()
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

private final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    private let onOpen: @Sendable @MainActor (String) -> Void

    init(open: @escaping @Sendable @MainActor (String) -> Void) {
        self.onOpen = open
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let id = response.notification.request.content.userInfo["reminder"] as? String
        Task { @MainActor in
            if let id { onOpen(id) }
            completionHandler()
        }
    }
}
