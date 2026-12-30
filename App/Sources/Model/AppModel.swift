import AppKit
import CramCore
import Foundation
import Observation
import UserNotifications

struct AppAlert: Identifiable {
    var id: UUID = UUID()
    var title: String
    var message: String
}

@Observable
@MainActor
final class AppModel {
    var filter: PeopleFilter
    var search: String
    var selection: Person.ID?
    private(set) var library: Library {
        didSet {
            guard library != oldValue else { return }
            rebuildList()
            Task { await reminderService?.libraryChanged(library.people, today: today) }
        }
    }
    private(set) var today: CalendarDay {
        didSet {
            guard today != oldValue else { return }
            rebuildList()
            Task { await reminderService?.libraryChanged(library.people, today: today) }
        }
    }
    private(set) var notice: String?
    var alert: AppAlert?
    private(set) var isReadOnly = false
    /// Settings uses this to explain how to turn reminders back on.
    private(set) var reminderStatus: String?

    var list: PeopleList {
        _ = library
        _ = today
        return cachedList
    }

    @ObservationIgnored
    var undoManager: UndoManager? = UndoManager()
    @ObservationIgnored
    private var cachedList: PeopleList
    @ObservationIgnored
    private let todayProvider: () -> CalendarDay
    @ObservationIgnored
    private var saver: LibrarySaver?
    @ObservationIgnored
    private var saveTask: Task<Void, Never>?
    @ObservationIgnored
    private var reminderService: ReminderService?
    @ObservationIgnored
    private var dayTimer: Timer?
    @ObservationIgnored
    private var wakeObserver: (any NSObjectProtocol)?

    init(library: Library, saver: LibrarySaver?, today: @escaping () -> CalendarDay) {
        let currentDay = today()
        self.library = library
        self.saver = saver
        self.todayProvider = today
        self.filter = .today
        self.search = ""
        self.selection = nil
        self.notice = nil
        self.alert = nil
        self.reminderStatus = nil
        self.today = currentDay
        self.cachedList = PeopleList(people: library.people, groups: library.groups, today: currentDay)
        startWatchingDay()
    }

    static func live() -> AppModel {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            let model = AppModel(library: Library(), saver: nil, today: CalendarDay.today)
            model.isReadOnly = true
            model.alert = AppAlert(
                title: "Your library could not be opened",
                message: "Cram could not find Application Support. Check that Cram has permission to write to your home folder, then reopen Cram."
            )
            return model
        }
        let folder = LibraryFolder(
            url: support.appendingPathComponent("Cram", isDirectory: true)
                .appendingPathComponent("Library", isDirectory: true)
        )
        do {
            let loaded = try folder.load()
            let model = AppModel(
                library: Library(people: loaded.people, groups: loaded.groups),
                saver: nil, today: CalendarDay.today
            )
            model.saver = LibrarySaver(folder: folder) { [weak model] message in
                model?.alert = AppAlert(title: "Your library was not saved", message: message)
            }
            model.reminderService = ReminderService(
                open: { [weak model] reminder in model?.openReminder(reminder) },
                permission: { [weak model] status in model?.remindersPermissionChanged(status) }
            )
            if !loaded.unreadable.isEmpty {
                model.alert = AppAlert(
                    title: "Some records could not be read",
                    message: "Cram has kept \(loaded.unreadable.count) unreadable \(loaded.unreadable.count == 1 ? "file" : "files") in the Unreadable folder without changing them: \(loaded.unreadable.sorted().joined(separator: ", ")). You can restore them from a backup."
                )
            }
            return model
        } catch {
            let model = AppModel(library: Library(), saver: nil, today: CalendarDay.today)
            model.isReadOnly = true
            model.alert = AppAlert(
                title: "Your library could not be opened",
                message: "\(error.localizedDescription) Check the Cram folder in Application Support, then reopen Cram. Cram has not changed your files."
            )
            return model
        }
    }

    static func sample() -> AppModel {
        AppModel(library: SampleData.library, saver: nil, today: { SampleData.day })
    }

    func gotInTouch(_ id: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        if change("Got in touch", { library in
            library.gotInTouch(id, today: today, now: now)
        }) {
            confirmFollowUp(for: id)
        }
    }

    func log(_ text: String, for id: Person.ID, kind: InteractionKind? = nil) {
        guard !isReadOnly else { refuseChange(); return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let followUp = FollowUpParser.parse(trimmed, today: today)?.day
        let now = Date()
        if change("Add history entry", { library in
            library.log(
                trimmed, for: id, today: today, followUp: followUp,
                kind: kind ?? KindDetector.detect(trimmed), now: now
            )
            if kind == nil,
               var person = library.person(id),
               let entry = person.history.first(where: {
                   $0.created == now && $0.day == today && $0.text == trimmed
               })
            {
                var updatedEntry = entry
                updatedEntry.kindIsChosen = false
                person.record(updatedEntry)
                library.put(person, now: now)
            }
        }) {
            confirmFollowUp(for: id)
        }
    }

    func setFollowUp(_ day: CalendarDay?, for id: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change("Change follow-up", { $0.setFollowUp(day, for: id, now: now) }) else { return }
        guard let day else {
            notice = "Follow-up cleared."
            return
        }
        notice = "Saved. Next follow-up \(DueText.date(day, today: today))"
    }

    func setKind(_ kind: InteractionKind, interaction: Interaction.ID, person: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change("Change history type", { library in
            guard var updated = library.person(person),
                  let entry = updated.history.first(where: { $0.id == interaction })
            else { return }
            var changed = entry
            changed.kind = kind
            changed.kindIsChosen = true
            updated.record(changed)
            library.put(updated, now: now)
        }) else { return }
        notice = "Saved as a \(kind.rawValue)."
    }

    func save(_ interaction: Interaction, person: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        var updatedEntry = interaction
        updatedEntry.text = updatedEntry.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !updatedEntry.text.isEmpty else { return }
        if !updatedEntry.kindIsChosen {
            updatedEntry.kind = KindDetector.detect(updatedEntry.text)
        }
        let now = Date()
        guard change("Edit history entry", { library in
            guard var updated = library.person(person),
                  updated.history.contains(where: { $0.id == updatedEntry.id })
            else { return }
            updated.record(updatedEntry)
            library.put(updated, now: now)
        }) else { return }
        notice = "Saved as a \(updatedEntry.kind.rawValue)."
    }

    func delete(interaction: Interaction.ID, person: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change("Delete history entry", { library in
            guard var updated = library.person(person),
                  updated.history.contains(where: { $0.id == interaction })
            else { return }
            updated.removeInteraction(interaction)
            library.put(updated, now: now)
        }) else { return }
        notice = "History entry deleted."
    }

    func save(_ person: Person) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        if change("Save person", { $0.put(person, now: now) }) { notice = "Saved." }
    }

    func save(_ group: PersonGroup) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        if change("Save group", { $0.put(group, now: now) }) { notice = "Saved." }
    }

    func delete(person: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change("Delete person", { $0.deletePerson(person, now: now) }) else { return }
        if selection == person { selection = nil }
        notice = "Person deleted."
    }

    func delete(group: PersonGroup.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change("Delete group", { $0.deleteGroup(group, now: now) }) else { return }
        if case .group(let id) = filter, id == group { filter = .everyone }
        notice = "Group deleted."
    }

    func moveGroups(_ ids: [PersonGroup.ID]) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        change("Move groups", { $0.moveGroups(ids, now: now) })
    }

    func apply(_ plan: ImportPlan, decisions: [Int: ImportPlan.Decision]) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        let existingIDs = Set(library.people.map(\.id))
        var imported = 0
        guard change("Import people", { library in
            for person in plan.apply(decisions, existing: library.people, now: now)
            where library.person(person.id) != person {
                library.put(person, now: now)
                if !existingIDs.contains(person.id) { imported += 1 }
            }
        }) else { return }
        notice = imported == 1 ? "Imported 1 person." : "Imported \(imported) people."
    }

    func restore(_ backup: Backup) {
        guard !isReadOnly else { refuseChange(); return }
        let merged = backup.merged(withPeople: library.allPeople, groups: library.allGroups)
        guard change("Restore backup", { library in
            let people = Dictionary(uniqueKeysWithValues: library.allPeople.map { ($0.id, $0) })
            let groups = Dictionary(uniqueKeysWithValues: library.allGroups.map { ($0.id, $0) })
            for person in merged.people where people[person.id] != person {
                library.put(person, now: person.modified)
            }
            for group in merged.groups where groups[group.id] != group {
                library.put(group, now: group.modified)
            }
        }) else { return }
        notice = "Backup restored."
    }

    func makeBackup() -> Backup {
        Backup(created: Date(), people: library.allPeople, groups: library.allGroups)
    }

    private func confirmFollowUp(for id: Person.ID) {
        guard let day = library.person(id)?.followUp else {
            notice = "Saved."
            return
        }
        notice = "Saved. Next follow-up \(DueText.date(day, today: today))"
    }

    @discardableResult
    private func change(_ action: String, _ mutation: (inout Library) -> Void) -> Bool {
        var updated = library
        mutation(&updated)
        guard updated != library else { return false }
        apply(updated, action: action)
        return true
    }

    private func apply(_ target: Library, action: String) {
        let before = library
        let now = Date()
        var updated = Library(people: before.allPeople, groups: before.allGroups)
        let currentPeople = Dictionary(uniqueKeysWithValues: updated.allPeople.map { ($0.id, $0) })
        let currentGroups = Dictionary(uniqueKeysWithValues: updated.allGroups.map { ($0.id, $0) })
        for person in before.allPeople where currentPeople[person.id] == nil && person.deleted == nil {
            updated.deletePerson(person.id, now: now)
        }
        for group in before.allGroups where currentGroups[group.id] == nil && group.deleted == nil {
            updated.deleteGroup(group.id, now: now)
        }
        for person in target.allPeople where currentPeople[person.id] != person {
            updated.put(person, now: now)
        }
        for group in target.allGroups where currentGroups[group.id] != group {
            updated.put(group, now: now)
        }
        let changes = updated.takeChanges()
        library = updated
        if let saver {
            let previous = saveTask
            let changesToSave = changes
            saveTask = Task {
                await previous?.value
                await saver.save(changesToSave)
            }
        }
        remember(action, before: before)
    }

    func finishSaving() async {
        await saveTask?.value
        await saver?.finish()
    }

    private func remember(_ action: String, before: Library) {
        guard let undoManager else { return }
        let ownsGroup = undoManager.groupingLevel == 0
        if ownsGroup { undoManager.beginUndoGrouping() }
        undoManager.registerUndo(withTarget: self) { [weak self] _ in
            guard let self else { return }
            MainActor.assumeIsolated {
                self.apply(before, action: action)
            }
        }
        undoManager.setActionName(action)
        if ownsGroup { undoManager.endUndoGrouping() }
    }

    private func refuseChange() {
        alert = AppAlert(
            title: "Your library could not be opened",
            message: "Your library is read-only until it can be opened safely. Check the Cram folder in Application Support, then reopen Cram. No changes were made."
        )
    }

    private func rebuildList() {
        cachedList = PeopleList(people: library.people, groups: library.groups, today: today)
    }

    private func startWatchingDay() {
        scheduleDayCheck()
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshDay() }
        }
    }

    private func scheduleDayCheck() {
        dayTimer?.invalidate()
        let nextMidnight = today.adding(days: 1).date(hour: 0)
        let interval = max(1, nextMidnight.timeIntervalSinceNow)
        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.refreshDay() }
        }
        RunLoop.main.add(timer, forMode: .common)
        dayTimer = timer
    }

    private func refreshDay() {
        let current = todayProvider()
        let dayChanged = current != today
        if dayChanged { today = current }
        scheduleDayCheck()
        if !dayChanged {
            Task { await reminderService?.libraryChanged(library.people, today: today) }
        }
    }

    private func openReminder(_ id: String) {
        refreshDay()
        filter = .today
        search = ""
        let prefix = "followup-"
        guard id.hasPrefix(prefix), let day = CalendarDay(String(id.dropFirst(prefix.count))) else { return }
        selection = ReminderPlanner.plan(library.people, today: day, currentHour: 0)
            .first(where: { $0.id == id })?.people.first
        NSRunningApplication.current.activate(options: [])
    }

    private func remindersPermissionChanged(_ status: UNAuthorizationStatus) {
        switch status {
        case .authorized, .provisional:
            reminderStatus = "Follow-up reminders are on."
        case .denied:
            reminderStatus = "Reminders are off. Turn on Cram in System Settings > Notifications to receive follow-up reminders."
            alert = AppAlert(
                title: "Reminders are off",
                message: "Cram will keep working without notifications. To turn them on, open System Settings > Notifications and allow Cram."
            )
        case .notDetermined:
            reminderStatus = "Reminders are off. Set a follow-up to turn them on."
        default:
            reminderStatus = "Reminders are unavailable in this version of macOS."
        }
    }
}
