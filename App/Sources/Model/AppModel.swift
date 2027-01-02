import Accessibility
import AppKit
import AlliesCore
import Foundation
import Observation
import UserNotifications

struct AppAlert: Identifiable {
    var id: UUID = UUID()
    var title: String
    var message: String
}

/// An assistant that asked to work with Allies and is waiting for the owner's yes.
struct AssistantQuestion: Identifiable, Equatable {
    let assistant: String
    var id: String { assistant }
}

/// The words a change leaves behind. A fresh identity each time, so the same words again still show.
struct Notice: Identifiable, Equatable {
    let id = UUID()
    let text: String
    /// False when the change is confirmed where it was made, as a saved note is in the note box.
    let showsInWindow: Bool

    init(text: String, showsInWindow: Bool = true) {
        self.text = text
        self.showsInWindow = showsInWindow
    }
}

@Observable
@MainActor
final class AppModel {
    var filter: PeopleFilter {
        didSet {
            guard filter != oldValue else { return }
            placeInToday = nil
            openInToday = nil
            pageInToday = nil
            // On Today nobody is selected until the keyboard or a click chooses someone.
            if filter == .today { selection = nil }
        }
    }
    var search: String {
        didSet {
            guard search != oldValue else { return }
            searchChanged()
        }
    }
    var selection: Person.ID? {
        didSet { if selection != nil { placeInToday = nil } }
    }
    /// Where the chosen line of Today stood before it left, so the arrows go on from there.
    private(set) var placeInToday: Int?
    /// The person whose line is unfolded on the Today screen.
    var openInToday: Person.ID? {
        didSet { if let openInToday { selection = openInToday } }
    }
    /// The person whose whole page is shown instead of the Today screen.
    var todayPage: Person? { filter == .today ? pageInToday.flatMap { library.person($0) } : nil }
    var pageInToday: Person.ID? {
        didSet {
            if let pageInToday { selection = pageInToday }
            settleToday()
        }
    }
    private(set) var noteResults: [NoteSearchResult] = []
    private(set) var isSearchingNotes = false
    private(set) var library: Library {
        didSet {
            guard library != oldValue else { return }
            // Deleting a group, undo and redo can all take away the one in view.
            if case .group(let id) = filter, library.group(id) == nil { filter = .everyone }
            rebuildList()
            replanReminders()
            libraryChangedDuringSearch()
        }
    }
    private(set) var today: CalendarDay {
        didSet {
            guard today != oldValue else { return }
            rebuildList()
            replanReminders()
        }
    }
    private(set) var notice: Notice?
    var alert: AppAlert?
    private(set) var isReadOnly = false
    var remindersEnabled: Bool {
        didSet {
            defaults?.set(remindersEnabled, forKey: Self.enabledKey)
            replanReminders()
        }
    }
    var reminderHour: Int {
        didSet {
            defaults?.set(reminderHour, forKey: Self.hourKey)
            replanReminders()
        }
    }
    /// Settings uses this to explain how to turn reminders back on.
    var reminderStatus: String {
        guard remindersEnabled else {
            return "Reminders are off in Allies. Turn them on to choose an hour."
        }
        guard let permissionStatus else { return "Allies asks for permission with your first follow-up or birthday." }
        switch permissionStatus {
        case .authorized, .provisional: return "Reminders are on."
        case .denied: return "Reminders are off. Turn on Allies in System Settings › Notifications."
        case .notDetermined: return "Allies asks for permission with your first follow-up or birthday."
        default: return "Reminders are unavailable in this version of macOS."
        }
    }
    private var permissionStatus: UNAuthorizationStatus?
    private static let enabledKey = "allies.remindersEnabled"
    private static let hourKey = "allies.reminderHour"

    /// What assistants did and the pictures waiting. Kept in memory only for the sample and the
    /// snapshots, which have no defaults and so never write it.
    private(set) var assistants = AssistantRecord()
    var assistantsEnabled: Bool {
        didSet {
            defaults?.set(assistantsEnabled, forKey: AssistantService.onKey)
            onAssistantsToggle?()
        }
    }
    private(set) var allowedAssistants: [String]
    /// Every assistant that has asked since Allies opened, whether allowed yet or not.
    private(set) var askedAssistants: [String] = []
    /// The assistant whose question stands in the main window, if any.
    var assistantQuestion: AssistantQuestion?
    @ObservationIgnored var onAssistantsToggle: (() -> Void)?
    @ObservationIgnored private var assistantFile: URL?

    var list: PeopleList {
        _ = library
        _ = today
        return cachedList
    }

    /// The plan for the day, rebuilt where the list is rebuilt.
    private(set) var day: DayPlan

    /// Every person's family, rebuilt beside the list so that no page draws a stale one.
    private(set) var family = FamilyIndex(people: [])

    @ObservationIgnored
    var undoManager: UndoManager? = UndoManager() {
        didSet {
            guard let undoManager, undoManager !== oldValue else { return }
            undoManager.levelsOfUndo = Self.undoLevels
            // A new window brings its own manager; the model keeps the steps, so a closed window
            // takes nothing that can be undone with it. By event, all of them would be one step.
            let byEvent = undoManager.groupsByEvent
            undoManager.groupsByEvent = false
            for entry in undoable { register(entry, in: undoManager) }
            undoManager.groupsByEvent = byEvent
        }
    }
    @ObservationIgnored
    private var undoable: [(before: Library, action: Change)] = []
    /// Every step keeps the library as it was, so the number of steps has a limit.
    private static let undoLevels = 50
    @ObservationIgnored
    private var cachedList: PeopleList
    @ObservationIgnored
    private let todayProvider: () -> CalendarDay
    @ObservationIgnored
    private let defaults: UserDefaults?
    /// Opens the main window again after it was closed.
    @ObservationIgnored
    var showWindow: (() -> Void)?
    @ObservationIgnored
    private var saver: LibrarySaver?
    @ObservationIgnored
    private var saveTask: Task<Void, Never>?
    @ObservationIgnored
    private var noteSearchTask: Task<Void, Never>?
    @ObservationIgnored
    private var noteSearchGeneration: UInt = 0
    @ObservationIgnored
    private var reminderService: ReminderService?
    @ObservationIgnored
    private var dayTimer: Timer?
    @ObservationIgnored
    private var wakeObserver: (any NSObjectProtocol)?
    @ObservationIgnored
    private var timeObservers: [any NSObjectProtocol] = []

    init(library: Library, saver: LibrarySaver?, today: @escaping () -> CalendarDay, defaults: UserDefaults? = nil) {
        let currentDay = today()
        self.library = library
        self.saver = saver
        self.todayProvider = today
        self.defaults = defaults
        self.remindersEnabled = defaults?.object(forKey: Self.enabledKey) as? Bool ?? true
        let storedHour = defaults?.object(forKey: Self.hourKey) as? Int ?? 9
        self.reminderHour = max(0, min(23, storedHour))
        self.assistantFile = defaults == nil ? nil : AssistantRecord.file
        self.assistants = AssistantRecord.load(from: assistantFile)
        self.assistantsEnabled = defaults?.bool(forKey: AssistantService.onKey) ?? false
        self.allowedAssistants = defaults?.stringArray(forKey: AssistantService.allowedKey) ?? []
        self.filter = .today
        self.search = ""
        self.selection = nil
        self.notice = nil
        self.alert = nil
        self.today = currentDay
        self.cachedList = PeopleList(people: library.people, groups: library.groups, today: currentDay)
        self.day = DayPlan(people: library.people, today: currentDay)
        self.family = FamilyIndex(people: library.people)
        startWatchingDay()
    }

    static func live() -> AppModel {
        if CommandLine.arguments.contains("--sample") { return sample() }
        let defaults: UserDefaults? = CommandLine.arguments.contains("--snapshots") ? nil : .standard
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            let model = AppModel(library: Library(), saver: nil, today: { CalendarDay.today() }, defaults: defaults)
            model.isReadOnly = true
            model.alert = AppAlert(
                title: "Your library could not be opened",
                message: "Allies could not find Application Support. Check that Allies has permission to write to your home folder, then reopen Allies."
            )
            return model
        }
        let folder = LibraryFolder(
            url: support.appendingPathComponent("Allies", isDirectory: true)
                .appendingPathComponent("Library", isDirectory: true)
        )
        do {
            let loaded = try folder.load()
            var opened = Library(people: loaded.people, groups: loaded.groups)
            let initialChanges = opened.takeChanges()
            let model = AppModel(
                library: opened, saver: nil, today: { CalendarDay.today() }, defaults: defaults
            )
            model.saver = LibrarySaver(folder: folder) { [weak model] message in
                model?.alert = AppAlert(title: "Your library was not saved", message: message)
            }
            model.enqueueSave(initialChanges)
            model.forgetDeletedPictures()
            model.reminderService = ReminderService(
                open: { [weak model] reminder in model?.openReminder(reminder) },
                permission: { [weak model] status in model?.remindersPermissionChanged(status) }
            )
            model.replanReminders()
            if !loaded.unreadable.isEmpty {
                model.alert = AppAlert(
                    title: "Some records could not be read",
                    message: "Allies could not read \(loaded.unreadable.count) \(loaded.unreadable.count == 1 ? "file" : "files") in your library and has not changed what is in them: \(loaded.unreadable.sorted().joined(separator: ", ")). You can restore them from a backup."
                )
            }
            return model
        } catch {
            let model = AppModel(library: Library(), saver: nil, today: { CalendarDay.today() }, defaults: defaults)
            model.isReadOnly = true
            model.alert = AppAlert(
                title: "Your library could not be opened",
                message: "\(error.localizedDescription) Check the Allies folder in Application Support, then reopen Allies. Allies has not changed your files."
            )
            return model
        }
    }

    static func sample() -> AppModel {
        let library = CommandLine.arguments.contains("--empty") ? Library() : SampleData.library
        let model = AppModel(library: library, saver: nil, today: { SampleData.day })
        if CommandLine.arguments.contains("--sample-assistants") { model.seedSampleAssistants() }
        return model
    }

    /// A waiting picture and two changes on the sample people, for the UI tests. In memory only.
    func seedSampleAssistants() {
        let fixed = SampleData.day.date(hour: 12, in: TimeZone(identifier: "UTC")!)
        guard let jonas = library.people.first(where: { $0.name == "Jonas Lindqvist" }) else { return }
        let added = Person(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000021")!, name: "Nadia Test",
            role: "Founder", organisation: "Example Fund", created: fixed, modified: fixed)
        var changed = library
        changed.put(added, now: fixed)
        library = changed
        seedSnapshotAssistants(
            pictures: [(jonas.id, SamplePortraits.rafael, "https://norrsken.example/team/jonas.jpg")],
            changes: [
                (added.id, .added),
                (jonas.id, .note(jonas.history.first?.id ?? UUID(), followUp: nil)),
            ],
            made: fixed)
    }

    /// Puts a record together in memory, for the snapshots and the UI tests. Nothing is written.
    func seedSnapshotAssistants(
        pictures: [(Person.ID, Data, String)],
        changes: [(Person.ID, AssistantChange.Kind)],
        made: Date
    ) {
        var record = AssistantRecord()
        for (id, picture, address) in pictures {
            _ = record.pictures.add(PictureSuggestion(
                personID: id, picture: picture, address: address, assistant: "Claude", made: made), in: library)
        }
        for (index, (id, kind)) in changes.enumerated() {
            record.log.add(AssistantChange(
                assistant: "Claude", personID: id, made: made.addingTimeInterval(TimeInterval(index)), kind: kind))
        }
        assistants = record
    }

    // MARK: Assistants

    var waitingPictures: [PictureSuggestion] { assistants.pictures.standing(in: library) }
    var standingAssistantChanges: [AssistantChange] { assistants.log.standing(in: library) }
    /// What still stands of the changes made since the owner last looked.
    var newAssistantChanges: [AssistantChange] {
        guard assistants.log.unseen > 0 else { return [] }
        let new = Set(assistants.log.changes.prefix(assistants.log.unseen).map(\.id))
        return standingAssistantChanges.filter { new.contains($0.id) }
    }

    func allowAssistant(_ name: String) {
        if !askedAssistants.contains(name) { askedAssistants.append(name) }
        guard !allowedAssistants.contains(name) else { return }
        allowedAssistants.append(name)
        defaults?.set(allowedAssistants, forKey: AssistantService.allowedKey)
        if assistantQuestion?.assistant == name { assistantQuestion = nil }
    }

    func removeAssistant(_ name: String) {
        allowedAssistants.removeAll { $0 == name }
        defaults?.set(allowedAssistants, forKey: AssistantService.allowedKey)
    }

    /// An assistant that is not allowed yet has called. The owner is asked once; after that it stands
    /// in Settings. The Dock icon jumps, and Allies never comes to the front by itself, where a key meant
    /// for another app could answer.
    func assistantAsked(_ name: String) {
        // One question at a time: another assistant is asked about when it calls again.
        guard assistantQuestion == nil, !askedAssistants.contains(name), askedAssistants.count < 10 else { return }
        askedAssistants.append(name)
        assistantQuestion = AssistantQuestion(assistant: name)
        NSApp.requestUserAttention(.criticalRequest)
    }

    func dismissAssistantQuestion() {
        assistantQuestion = nil
    }

    /// A note the owner has changed is theirs, whoever wrote it first.
    private func keepFromTakingBack(_ entry: Interaction.ID) {
        let before = assistants.log
        assistants.log.ownerChanged(entry)
        if assistants.log != before { saveAssistants() }
    }

    /// Opening the review marks what is there as seen.
    func markAssistantsSeen() {
        guard assistants.log.unseen > 0 else { return }
        assistants.log.markSeen()
        saveAssistants()
    }

    /// Answers one call. Everything that changes the library goes through `change`, so it is saved
    /// and can be undone like the owner's own.
    func answer(_ call: AssistantCall) async -> AssistantAnswer {
        if isReadOnly {
            return AssistantAnswer(
                "Allies could not open your library, so it can change nothing. Ask the owner to reopen Allies.",
                isError: true)
        }
        let now = Date()
        if call.tool == PictureSuggestions.tool.name {
            switch assistants.pictures.step(for: call, in: library) {
            case .answer(let answer): return answer
            case .fetch(let id, address: let address):
                let picture: Data
                do {
                    picture = try await PictureHelper.picture(at: address)
                } catch {
                    // The helper's own words, so the assistant hears why its address was refused.
                    return AssistantAnswer(error.text, isError: true)
                }
                // Fetching takes a while: the owner may have turned assistants off or taken this
                // one's permission away meanwhile. Then the picture is stored nowhere.
                guard assistantsEnabled else { return AssistantService.off }
                guard allowedAssistants.contains(call.assistant) else {
                    return AssistantAnswer(
                        "The owner no longer allows \(call.assistant). Nothing was changed.", isError: true)
                }
                let suggestion = PictureSuggestion(
                    personID: id, picture: picture, address: address, assistant: call.assistant, made: now)
                let answer = assistants.pictures.add(suggestion, in: library)
                saveAssistants()
                return answer
            }
        }
        var log = assistants.log
        var answer = AssistantAnswer("Allies could not take this. Nothing was changed.", isError: true)
        change(.byAssistant(call.assistant), { library in
            answer = AssistantDesk.answer(call, in: &library, log: &log, today: today, now: now)
        })
        if log != assistants.log {
            assistants.log = log
            saveAssistants()
            if let newest = log.changes.first { sayAssistant(newest) }
        }
        return answer
    }

    private func sayAssistant(_ change: AssistantChange) {
        guard let person = library.person(change.personID) else { return }
        let words: String
        switch change.kind {
        case .added: words = "\(change.assistant) added \(person.name)."
        case .note: words = "\(change.assistant) wrote about \(person.name)."
        case .followUp: words = "\(change.assistant) set a follow-up with \(person.name)."
        }
        notice = Notice(text: words)
    }

    func refusePicture(_ id: Person.ID) {
        assistants.pictures.refuse(id)
        saveAssistants()
    }

    /// Puts these pictures on their people, as one change with one undo.
    func use(_ pictures: [PictureSuggestion]) {
        guard !isReadOnly else { refuseChange(); return }
        guard !pictures.isEmpty else { return }
        let now = Date()
        if change(.addPictures, { $0.use(pictures, now: now) }) { say(.addPictures, pictures: pictures.count) }
        assistants.pictures.remove(Set(pictures.map(\.personID)))
        saveAssistants()
    }

    /// Takes back one change that still stands. Whatever the owner changed since is left alone.
    func takeBack(_ change: AssistantChange) {
        guard !isReadOnly else { refuseChange(); return }
        let id = change.id
        let now = Date()
        guard self.change(.takeBack, { $0.takeBack(change, now: now) }) else { return }
        assistants.log.remove(id)
        saveAssistants()
        say(.takeBack)
    }

    /// Only at the start: until Allies quits, undo can bring deleted people back with their pictures.
    private func forgetDeletedPictures() {
        let before = assistants
        assistants.pictures.forgetDeleted(in: library)
        if assistants != before { saveAssistants() }
    }

    private func saveAssistants() {
        assistants.save(to: assistantFile)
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

    /// Saves a note and returns its entry, or nil when nothing was saved, so that the words stay
    /// where they were typed. `ignoring` holds words that look like a date but are not meant as one,
    /// `introduced` whom the note introduces: it stands on their pages too.
    /// `adding` is somebody new, saved together with their first note, so one undo takes both back.
    @discardableResult
    func log(
        _ text: String, for id: Person.ID, adding newcomer: Person? = nil, ignoring phrase: String? = nil,
        introduced: [Person] = [], metThrough: [IntroducedBy] = []
    ) -> Interaction.ID? {
        guard !isReadOnly else { refuseChange(); return nil }
        let now = Date()
        let known = Set(library.person(id)?.history.map(\.id) ?? [])
        let ignore = phrase != nil && FollowUpParser.parse(text, today: today)?.phrase == phrase
        // A line unfolded on Today goes away with its note box.
        let leaves = filter == .today && todayPage == nil && openInToday == id
        guard change(.addEntry, { library in
            if let newcomer { library.put(newcomer, now: now) }
            library.log(
                note: text, for: id, today: today, ignoreFollowUp: ignore, introduced: introduced.map(\.id),
                metThrough: metThrough, now: now
            )
        }) else { return nil }
        // Everywhere else the note box and the quick log confirm a note where it was written.
        say(.addEntry, followUp: library.person(id)?.followUp, alsoOn: introduced.map(\.name), showsInWindow: leaves)
        return library.person(id)?.history.first { !known.contains($0.id) }?.id
    }

    func setFollowUp(_ day: CalendarDay?, for id: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(.changeFollowUp, { $0.setFollowUp(day, for: id, now: now) }) else { return }
        say(.changeFollowUp, followUp: day)
    }

    func setRhythm(_ rhythm: Rhythm?, for id: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(.changeRhythm, { $0.setRhythm(rhythm, for: id, now: now) }) else { return }
        say(.changeRhythm, rhythm: rhythm)
    }

    func setQuiet(_ quiet: Bool, for id: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(quiet ? .stopSuggesting : .suggestAgain, {
            $0.setQuiet(quiet, for: id, now: now)
        }) else { return }
        say(quiet ? .stopSuggesting : .suggestAgain)
    }

    func setPrivate(_ isPrivate: Bool, for id: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(isPrivate ? .hideFromAssistants : .showToAssistants, {
            $0.setPrivate(isPrivate, for: id, now: now)
        }) else { return }
        say(isPrivate ? .hideFromAssistants : .showToAssistants)
    }

    func setKind(_ kind: InteractionKind, interaction: Interaction.ID, person: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(.changeEntryKind, {
            $0.setKind(kind, interaction: interaction, for: person, now: now)
        }) else { return }
        say(.changeEntryKind, kind: kind)
    }

    func setNoReply(_ noReply: Bool, interaction: Interaction.ID, person: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(noReply ? .markNoReply : .markReplied, {
            $0.setNoReply(noReply, interaction: interaction, for: person, now: now)
        }) else { return }
        say(noReply ? .markNoReply : .markReplied)
    }

    func save(_ interaction: Interaction, person: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let stored = library.person(person)?.history.first { $0.id == interaction.id }
        guard let prepared = interaction.preparedForSave(replacing: stored) else { return }
        let now = Date()
        guard change(.editEntry, { $0.save(prepared, for: person, now: now) }) else { return }
        keepFromTakingBack(interaction.id)
        say(.editEntry, kind: prepared.kind)
    }

    func delete(interaction: Interaction.ID, person: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(.deleteEntry, { $0.deleteInteraction(interaction, for: person, now: now) }) else { return }
        say(.deleteEntry)
    }

    /// Clears `promise`, unless it was replaced by another one in the meantime.
    func keepPromise(_ promise: String, for id: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        guard var updated = library.person(id), !promise.isEmpty, updated.promised == promise else { return }
        updated.promised = ""
        let now = Date()
        guard change(.keepPromise, { $0.put(updated, now: now) }) else { return }
        say(.keepPromise)
    }

    /// False only when nothing can be saved, so the editor stays open. Saving without a change is fine.
    @discardableResult
    func save(_ person: Person) -> Bool {
        guard !isReadOnly else { refuseChange(); return false }
        let now = Date()
        if change(.savePerson, { $0.put(person, now: now) }) { say(.savePerson) }
        return true
    }

    func setMetThrough(_ link: PersonLink?, for id: Person.ID) {
        guard var person = library.person(id) else { return }
        person.metThrough = link
        save(person)
    }

    /// Opens a page from a name on another one: on Today in its place, else in the list, which
    /// becomes Everyone, without a search, when the person is not in it.
    func open(_ id: Person.ID) {
        if filter == .today {
            pageInToday = id
            return
        }
        selection = id
        let shown = list.sections(filter, search: search).contains { $0.people.contains { $0.id == id } }
        if !shown {
            search = ""
            filter = .everyone
        }
    }

    /// Removes both sides of a family link as one change, so one undo restores both records.
    func removeFamilyMember(_ memberID: FamilyMember.ID, owner: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        let now = Date()
        guard change(.removeFamilyMember, {
            $0.removeFamilyMember(memberID, owner: owner, now: now)
        }) else { return }
        say(.removeFamilyMember)
    }

    @discardableResult
    func save(_ group: PersonGroup) -> Bool {
        guard !isReadOnly else { refuseChange(); return false }
        let now = Date()
        if change(.saveGroup, { $0.put(group, now: now) }) { say(.saveGroup) }
        return true
    }

    func setGroup(_ groupID: PersonGroup.ID?, for id: Person.ID) {
        guard !isReadOnly else { refuseChange(); return }
        guard var person = library.person(id), person.groupID != groupID else { return }
        if groupID != nil, library.group(groupID) == nil { return }
        person.groupID = groupID
        let now = Date()
        guard change(.savePerson, { $0.put(person, now: now) }) else { return }
        notice = Notice(text: library.group(groupID).map { "\(person.name) is now in \($0.name)" }
            ?? "\(person.name) is no longer in a group")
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
        let before = library
        var imported = 0
        guard change(.importPeople, { library in
            imported = library.apply(plan, decisions: decisions, group: group, now: now)
        }) else { return }
        let previous = Dictionary(before.people.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let updated = library.people.filter { previous[$0.id] != nil && previous[$0.id] != $0 }.count
        say(.importPeople, imported: imported, updated: updated)
    }

    /// Gives everyone whose day has passed a new one over the next two weeks. The whole spread is one change,
    /// so one undo brings all the old dates back.
    func spreadLatePeople() {
        guard !isReadOnly else { refuseChange(); return }
        let days = CatchUp.days(for: library.people, today: today) { day in
            Calendar.current.isDateInWeekend(day.date())
        }
        guard !days.isEmpty else { return }
        let now = Date()
        guard change(.spreadLatePeople, { $0.setFollowUps(days, now: now) }) else { return }
        say(.spreadLatePeople, spread: days.count)
    }

    func restore(_ backup: Backup) {
        guard !isReadOnly else { refuseChange(); return }
        guard change(.restoreBackup, { $0.restore(backup, now: Date()) }) else { return }
        say(.restoreBackup)
    }

    /// The words a change leaves behind, when it has any.
    private func say(_ action: Change, followUp: CalendarDay? = nil, rhythm: Rhythm? = nil, kind: InteractionKind? = nil,
                     imported: Int = 0, updated: Int = 0, spread: Int = 0, alsoOn: [String] = [],
                     pictures: Int = 0, showsInWindow: Bool = true) {
        if let text = action.notice(
            today: today, followUp: followUp, rhythm: rhythm, kind: kind, imported: imported, updated: updated,
            spread: spread, alsoOn: alsoOn, pictures: pictures
        ) {
            notice = Notice(text: text, showsInWindow: showsInWindow)
        }
    }

    @discardableResult
    private func change(_ action: Change, _ mutation: (inout Library) -> Void) -> Bool {
        let before = library
        var updated = before
        mutation(&updated)
        guard updated != before else { return false }
        let changes = updated.takeChanges()
        library = updated
        enqueueSave(changes)
        remember(action, before: before)
        return true
    }

    private func apply(_ target: Library, action: Change) {
        notice = nil
        let verb = undoManager?.isUndoing == true ? "Undone" : "Redone"
        AccessibilityNotification.Announcement("\(verb): \(action.actionName)").post()
        let before = library
        var updated = before
        updated.change(to: target, now: Date())
        let changes = updated.takeChanges()
        library = updated
        enqueueSave(changes)
        // Undoing takes the last step off the model's own list; redo puts it back through `remember`.
        if undoManager?.isUndoing == true, !undoable.isEmpty { undoable.removeLast() }
        remember(action, before: before)
    }

    private func enqueueSave(_ changes: Library.Changes) {
        guard let saver, !changes.isEmpty else { return }
        let previous = saveTask
        saveTask = Task {
            await previous?.value
            await saver.save(changes)
        }
    }

    func finishSaving() async -> String? {
        await saveTask?.value
        await reminderService?.finish()
        return await saver?.finish()
    }

    private func remember(_ action: Change, before: Library) {
        guard let undoManager else { return }
        let entry = (before: before, action: action)
        // While undoing, the step goes to the redo side of the manager, which a new window begins without.
        if !undoManager.isUndoing {
            undoable.append(entry)
            if undoable.count > Self.undoLevels { undoable.removeFirst(undoable.count - Self.undoLevels) }
        }
        register(entry, in: undoManager)
    }

    /// Writes one step into a manager. Both a change and a new window's manager come through here,
    /// so a step is never registered twice.
    private func register(_ entry: (before: Library, action: Change), in undoManager: UndoManager) {
        let ownsGroup = undoManager.groupingLevel == 0 && !undoManager.isUndoing && !undoManager.isRedoing
        if ownsGroup { undoManager.beginUndoGrouping() }
        undoManager.registerUndo(withTarget: self) { [weak self] _ in
            guard let self else { return }
            MainActor.assumeIsolated {
                self.apply(entry.before, action: entry.action)
            }
        }
        undoManager.setActionName(entry.action.actionName)
        if ownsGroup { undoManager.endUndoGrouping() }
    }

    /// False, with the reason in an alert, when the library could not be read: a backup or an
    /// export would then hold nobody.
    func canExport() -> Bool {
        if isReadOnly { refuseChange() }
        return !isReadOnly
    }

    private func refuseChange() {
        alert = AppAlert(
            title: "Your library could not be opened",
            message: "Your library is read-only until it can be opened safely. Check the Allies folder in Application Support, then reopen Allies. No changes were made."
        )
    }

    private func rebuildList() {
        let previous = day.waiting.map(\.id)
        cachedList = PeopleList(people: library.people, groups: library.groups, today: today)
        day = DayPlan(people: library.people, today: today)
        family = FamilyIndex(people: library.people)
        settleToday(before: previous)
    }

    /// Nobody stays open or selected on Today who is not on it any more.
    private func settleToday(before previous: [Person.ID] = []) {
        guard filter == .today else { return }
        if let page = pageInToday {
            if library.person(page) == nil { pageInToday = nil }
            return
        }
        let waiting = Set(day.waiting.map(\.id))
        if let open = openInToday, !waiting.contains(open) { openInToday = nil }
        if let chosen = selection, !waiting.contains(chosen) {
            selection = nil
            placeInToday = previous.firstIndex(of: chosen)
        }
    }

    private func searchChanged() {
        noteSearchGeneration &+= 1
        noteSearchTask?.cancel()
        // The last results stay until the new ones are there, so the list does not flicker while typing.
        guard NoteSearch.isEligible(search) else {
            noteResults = []
            isSearchingNotes = false
            return
        }
        isSearchingNotes = true
        startNoteSearch(after: .milliseconds(150), generation: noteSearchGeneration)
    }

    private func libraryChangedDuringSearch() {
        guard NoteSearch.isEligible(search) else { return }
        noteSearchGeneration &+= 1
        isSearchingNotes = true
        startNoteSearch(after: .zero, generation: noteSearchGeneration)
    }

    private func nameMatches(for query: String) -> Set<Person.ID> {
        Set(list.sections(filter, search: query).flatMap(\.people).map(\.id))
    }

    private func startNoteSearch(after delay: Duration, generation: UInt) {
        noteSearchTask?.cancel()
        let query = search
        let people = library.people
        let nameMatches = nameMatches(for: query)
        noteSearchTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            let scan = Task.detached { NoteSearch.find(query, in: people, excluding: nameMatches) }
            let results = await withTaskCancellationHandler {
                await scan.value
            } onCancel: {
                scan.cancel()
            }
            guard let self, self.noteSearchGeneration == generation else { return }
            self.noteResults = results
            self.isSearchingNotes = false
        }
    }

    private func replanReminders() {
        reminderService?.libraryChanged(
            library.people, today: today, enabled: remindersEnabled, hour: reminderHour
        )
    }

    private func startWatchingDay() {
        scheduleDayCheck()
        let center = NotificationCenter.default
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshDay() }
        }
        for name in [Notification.Name.NSSystemTimeZoneDidChange,
                     Notification.Name(rawValue: "NSSystemClockDidChange")] {
            timeObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refreshDay() }
            })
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
        NSTimeZone.resetSystemTimeZone()
        let current = todayProvider()
        let dayChanged = current != today
        if dayChanged { today = current }
        scheduleDayCheck()
        if !dayChanged {
            replanReminders()
        }
    }

    func applicationDidBecomeActive() {
        refreshDay()
        Task { [weak self] in
            guard let self, await self.reminderService?.refreshPermission() == true else { return }
            self.replanReminders()
        }
    }

    private func openReminder(_ id: String) {
        refreshDay()
        filter = .today
        search = ""
        pageInToday = nil
        guard ReminderPlanner.day(named: id) != nil else { return }
        // After clearing the search, so the search's earlier selection cannot replace it.
        if let person = ReminderPlanner.person(toShowFor: id, in: library.people) {
            if day.waiting.contains(where: { $0.id == person }) { openInToday = person } else { pageInToday = person }
        }
        showWindow?()
        NSRunningApplication.current.activate(options: [])
    }

    private func remindersPermissionChanged(_ status: UNAuthorizationStatus) {
        let before = permissionStatus
        permissionStatus = status
        // Only right after the answer, not at every launch.
        guard remindersEnabled, before == .notDetermined, status == .denied else { return }
        alert = AppAlert(
            title: "Reminders are off",
            message: "Allies will keep working without notifications. To turn them on, open System Settings › Notifications and allow Allies."
        )
    }
}
