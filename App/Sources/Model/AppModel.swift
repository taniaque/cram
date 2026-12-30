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
            replanReminders(libraryChanged: true)
        }
    }
    private(set) var today: CalendarDay {
        didSet {
            guard today != oldValue else { return }
            rebuildList()
            replanReminders(dayChanged: true)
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
            let model = AppModel(library: Library(), saver: nil, today: { CalendarDay.today() })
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
                saver: nil, today: { CalendarDay.today() }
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
            let model = AppModel(library: Library(), saver: nil, today: { CalendarDay.today() })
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
        if change(.gotInTouch, { library in
            library.gotInTouch(id, today: today, now: now)
        }) {
            say(.gotInTouch, followUp: library.person(id)?.followUp)
        }
    }

    func log(_ text: String, for id: Person.ID, kind: InteractionKind? = nil) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(.addEntry, { library in
            library.log(note: text, for: id, today: today, kind: kind, now: now)
        }) else { return }
        say(.addEntry, followUp: library.person(id)?.followUp)
    }

    func setFollowUp(_ day: CalendarDay?, for id: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(.changeFollowUp, { $0.setFollowUp(day, for: id, now: now) }) else { return }
        say(.changeFollowUp, followUp: day)
    }

    func setKind(_ kind: InteractionKind, interaction: Interaction.ID, person: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(.changeEntryKind, {
            $0.setKind(kind, interaction: interaction, for: person, now: now)
        }) else { return }
        say(.changeEntryKind, kind: kind)
    }

    func save(_ interaction: Interaction, person: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        guard let prepared = interaction.preparedForSave() else { return }
        let now = Date()
        guard change(.editEntry, { $0.save(prepared, for: person, now: now) }) else { return }
        say(.editEntry, kind: prepared.kind)
    }

    func delete(interaction: Interaction.ID, person: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(.deleteEntry, { $0.deleteInteraction(interaction, for: person, now: now) }) else { return }
        say(.deleteEntry)
    }

    func save(_ person: Person) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        if change(.savePerson, { $0.put(person, now: now) }) { say(.savePerson) }
    }

    func save(_ group: PersonGroup) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        if change(.saveGroup, { $0.put(group, now: now) }) { say(.saveGroup) }
    }

    func delete(person: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(.deletePerson, { $0.deletePerson(person, now: now) }) else { return }
        if selection == person { selection = nil }
        say(.deletePerson)
    }

    func delete(group: PersonGroup.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(.deleteGroup, { $0.deleteGroup(group, now: now) }) else { return }
        if case .group(let id) = filter, id == group { filter = .everyone }
        say(.deleteGroup)
    }

    func moveGroups(_ ids: [PersonGroup.ID]) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        change(.moveGroups, { $0.moveGroups(ids, now: now) })
    }

    /// New people join `group`. The whole import is one change, so one undo takes it back.
    func apply(_ plan: ImportPlan, decisions: [Int: ImportPlan.Decision], group: PersonGroup.ID? = nil) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        var imported = 0
        guard change(.importPeople, { library in
            imported = library.apply(plan, decisions: decisions, group: group, now: now)
        }) else { return }
        say(.importPeople, imported: imported)
    }

    func restore(_ backup: Backup) {
        guard !isReadOnly else { refuseChange(); return }
        guard change(.restoreBackup, { $0.restore(backup) }) else { return }
        say(.restoreBackup)
    }

    func makeBackup() -> Backup {
        Backup(created: Date(), people: library.allPeople, groups: library.allGroups)
    }

    /// The words a change leaves behind, when it has any.
    private func say(_ action: Change, followUp: CalendarDay? = nil, kind: InteractionKind? = nil, imported: Int = 0) {
        if let text = action.notice(today: today, followUp: followUp, kind: kind, imported: imported) {
            notice = text
        }
    }

    @discardableResult
    private func change(_ action: Change, _ mutation: (inout Library) -> Void) -> Bool {
        var updated = library
        mutation(&updated)
        guard updated != library else { return false }
        apply(updated, action: action)
        return true
    }

    private func apply(_ target: Library, action: Change) {
        let before = library
        var updated = before
        updated.change(to: target, now: Date())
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

    private func remember(_ action: Change, before: Library) {
        guard let undoManager else { return }
        let ownsGroup = undoManager.groupingLevel == 0
        if ownsGroup { undoManager.beginUndoGrouping() }
        undoManager.registerUndo(withTarget: self) { [weak self] _ in
            guard let self else { return }
            MainActor.assumeIsolated {
                self.apply(before, action: action)
            }
        }
        undoManager.setActionName(action.actionName)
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

    /// Plans the reminders anew when the change calls for it.
    private func replanReminders(libraryChanged: Bool = false, dayChanged: Bool = false, timePassed: Bool = false) {
        guard ReminderRefresh.needed(libraryChanged: libraryChanged, dayChanged: dayChanged, timePassed: timePassed) else { return }
        Task { await reminderService?.libraryChanged(library.people, today: today) }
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
        let interval = ReminderRefresh.secondsUntilNextCheck(today: today, from: Date())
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
            replanReminders(timePassed: true)
        }
    }

    private func openReminder(_ id: String) {
        refreshDay()
        filter = .today
        search = ""
        guard ReminderPlanner.day(named: id) != nil else { return }
        selection = ReminderPlanner.person(toShowFor: id, in: library.people)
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
