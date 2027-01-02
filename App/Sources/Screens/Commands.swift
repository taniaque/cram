import AppKit
import AlliesCore
import Foundation
import Observation
import SwiftUI

struct EditorRoute: Identifiable, Hashable {
    enum Destination: Hashable {
        case person(Person?)
        case group(PersonGroup?)
        case importPeople, quickLog, assistantReview
    }

    let destination: Destination
    let id = UUID()

    static func person(_ person: Person?) -> EditorRoute {
        EditorRoute(destination: .person(person))
    }

    static func group(_ group: PersonGroup?) -> EditorRoute {
        EditorRoute(destination: .group(group))
    }

    static var importPeople: EditorRoute { EditorRoute(destination: .importPeople) }
    static var quickLog: EditorRoute { EditorRoute(destination: .quickLog) }
    static var assistantReview: EditorRoute { EditorRoute(destination: .assistantReview) }
}

@Observable
@MainActor
final class WindowState {
    struct SearchMemory: Equatable {
        var filter: PeopleFilter
        var selection: Person.ID?
    }

    /// False while the window is closed and Allies stays open for the quick note.
    var isOpen = false
    var sheet: EditorRoute?
    var focusRequest: WindowFocus?
    /// Who was open, and where, when the search began. Nil once someone was chosen from its results.
    var beforeSearch: SearchMemory?
    /// The first result, opened by the search itself.
    var picked: Person.ID?
    /// Whether the cursor stands in the note. The note is an AppKit text view, which SwiftUI's own
    /// focus does not know, so asking SwiftUI to focus it would leave the cursor nowhere.
    var noteFocused = false
    /// Whose card a picture of the app shows. Only `Snapshots` sets it.
    var cardInSnapshot: Person.ID?
    struct Draft: Codable {
        var personID: Person.ID?
        /// True for someone who is saved only together with the note. Their name is `personText`.
        var isNew = false
        var personText = ""
        var note = ""
        /// Words that look like a date but are not meant as one.
        var ignoredPhrase: String?
    }

    /// The same for the note box of each person. Forgotten when Allies quits.
    var ignoredPhrases: [Person.ID: String] = [:]
    /// The same for the names that tell of an introduction, by the words in the note.
    var introductionChoices: [Person.ID: [String: IntroductionChoice]] = [:]

    var noteDrafts: [Person.ID: String] = [:] {
        didSet { persistDrafts() }
    }
    var quickLogDraft = Draft() {
        didSet { persistDrafts() }
    }

    /// Before the search is cleared to show something else, so that its end goes back nowhere.
    func forgetSearch() {
        beforeSearch = nil
        picked = nil
    }

    /// The person chosen for the quick note, as they are in the library now.
    func quickLogPerson(in library: Library) -> Person? {
        guard let id = quickLogDraft.personID else { return nil }
        return library.person(id) ?? (quickLogDraft.isNew ? Person(id: id, name: quickLogDraft.personText) : nil)
    }
    /// A group waiting for the delete question, from the menu, the context menu or VoiceOver.
    var groupToDelete: PersonGroup?
    /// The "spread out people waiting" popover, shared by the Spread out button and the People menu.
    var catchUpOpen = false

    private static let draftsKey = "noteDrafts"
    private static let quickLogKey = "quickLogDraft"
    private let keepsDrafts: Bool

    init(keepsDrafts: Bool = true) {
        self.keepsDrafts = keepsDrafts
        guard keepsDrafts else { return }
        // Both are read before either is set, because setting one writes both.
        let stored = UserDefaults.standard.dictionary(forKey: Self.draftsKey) ?? [:]
        let quick = UserDefaults.standard.data(forKey: Self.quickLogKey)
        noteDrafts = stored.reduce(into: [Person.ID: String]()) { drafts, entry in
            guard let id = UUID(uuidString: entry.key), let text = entry.value as? String, !text.isEmpty
            else { return }
            drafts[id] = text
        }
        if let quick, let draft = try? JSONDecoder().decode(Draft.self, from: quick) { quickLogDraft = draft }
    }

    /// Forgets the drafts of deleted people, at launch: until then undo can bring them back.
    /// Somebody who is simply not there may have a file that could not be read, and come back.
    func dropDraftsOfDeleted(in library: Library) {
        let deleted = Set(library.allPeople.filter { $0.deleted != nil }.map(\.id))
        noteDrafts = noteDrafts.filter { !deleted.contains($0.key) }
        if let id = quickLogDraft.personID, deleted.contains(id) { quickLogDraft = Draft() }
    }

    /// Every change is written at once, so quitting never depends on a window still being open.
    func persistDrafts() {
        guard keepsDrafts else { return }
        let stored = noteDrafts.reduce(into: [String: String]()) { result, entry in
            guard !entry.value.isEmpty else { return }
            result[entry.key.uuidString] = entry.value
        }
        UserDefaults.standard.set(stored, forKey: Self.draftsKey)
        if let data = try? JSONEncoder().encode(quickLogDraft) {
            UserDefaults.standard.set(data, forKey: Self.quickLogKey)
        }
    }
}

struct ScreenCommands: Commands {
    let model: AppModel
    let window: WindowState
    @AppStorage(AssistantService.onKey) private var assistantsOn = false
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        let sheetOpen = window.sheet != nil
        // What is done to somebody waits until they can be seen.
        let unavailable = sheetOpen || !window.isOpen
        CommandGroup(replacing: .newItem) {
            Button("New person") { open(.person(nil)) }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(sheetOpen)
            Button("New group") { open(.group(nil)) }
                .disabled(sheetOpen)
            Button("Import…") { open(.importPeople) }
                .disabled(sheetOpen)
            Button("Log a note") { open(.quickLog) }
                .keyboardShortcut("l", modifiers: [.shift, .command])
                .disabled(sheetOpen)
        }
        CommandGroup(after: .pasteboard) {
            Button("Find someone") { window.focusRequest = .search }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(unavailable)
        }
        CommandGroup(before: .toolbar) {
            Button("Today") { show(.today) }
                .keyboardShortcut("1", modifiers: .command)
                .disabled(sheetOpen)
            Button("Upcoming") { show(.upcoming) }
                .keyboardShortcut("2", modifiers: .command)
                .disabled(sheetOpen)
            Button("Everyone") { show(.everyone) }
                .keyboardShortcut("3", modifiers: .command)
                .disabled(sheetOpen)
        }
        CommandMenu("People") {
            Button("Edit person") { editSelectedPerson() }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(model.selection == nil || unavailable)
            Button("Got in touch") {
                if let id = model.selection { model.gotInTouch(id) }
            }
            .keyboardShortcut("d", modifiers: .command)
            .disabled(model.selection == nil || unavailable)
            if let person = selectedPerson, let entry = person.lastInteraction {
                Button(entry.noReply ? "They replied" : "No reply") {
                    model.setNoReply(!entry.noReply, interaction: entry.id, person: person.id)
                }
                .disabled(unavailable)
            }
            Button("In a week") { setFollowUp(model.today.adding(days: 7)) }
                .keyboardShortcut("1", modifiers: [.option, .command])
                .disabled(model.selection == nil || unavailable)
            Button("In a month") { setFollowUp(model.today.adding(months: 1)) }
                .keyboardShortcut("2", modifiers: [.option, .command])
                .disabled(model.selection == nil || unavailable)
            Button("In 3 months") { setFollowUp(model.today.adding(months: 3)) }
                .keyboardShortcut("3", modifiers: [.option, .command])
                .disabled(model.selection == nil || unavailable)
            Menu("Rhythm") {
                ForEach(Rhythm.choices, id: \.self) { choice in
                    Button(choice.title) { setRhythm(choice) }
                }
                Divider()
                Button("No rhythm") { setRhythm(nil) }
            }
            .disabled(model.selection == nil || unavailable)
            Button("No follow-up") { setFollowUp(nil) }
                .disabled(selectedPerson?.followUp == nil || unavailable)
            Button(selectedPerson?.isQuiet == true ? "Suggest again" : "Don’t suggest") {
                if let person = selectedPerson { model.setQuiet(!person.isQuiet, for: person.id) }
            }
            .disabled(selectedPerson == nil || unavailable)
            if assistantsOn {
                Button(selectedPerson?.isPrivate == true ? "Show to assistants" : "Hide from assistants") {
                    if let person = selectedPerson { model.setPrivate(!person.isPrivate, for: person.id) }
                }
                .disabled(selectedPerson == nil || unavailable)
            }
            Button("Promise kept") {
                if let person = selectedPerson { model.keepPromise(person.promised, for: person.id) }
            }
            .disabled(selectedPerson?.promised.isEmpty ?? true || unavailable)
            Divider()
            Button("Spread out people waiting…") {
                show(.today)
                window.catchUpOpen = true
            }
            .disabled(passedCount < 2 || unavailable)
            Divider()
            Button("Write a note") {
                if model.filter == .today, model.pageInToday == nil { model.openInToday = model.selection }
                window.noteFocused = true
            }
                .keyboardShortcut("l", modifiers: .command)
                .disabled(model.selection == nil || unavailable)
            Button("Delete person…", role: .destructive) { deleteSelectedPerson() }
                .disabled(selectedPerson == nil || unavailable)
            if model.assistantsEnabled {
                Divider()
                Button("From Assistants") { window.sheet = .assistantReview }
                    .disabled(unavailable)
            }
        }
        CommandMenu("Group") {
            Button("Edit group") { editSelectedGroup() }
                .disabled(selectedGroup == nil || unavailable)
            Button("Delete group", role: .destructive) { deleteSelectedGroup() }
                .disabled(selectedGroup == nil || unavailable)
        }
        CommandGroup(after: .windowArrangement) {
            Button("Allies") { openWindow(id: "main") }
                .keyboardShortcut("0", modifiers: .command)
        }
    }

    /// A closed window opens again for what is shown in it.
    private func open(_ sheet: EditorRoute) {
        openWindow(id: "main")
        window.sheet = sheet
    }

    private func show(_ filter: PeopleFilter) {
        openWindow(id: "main")
        window.forgetSearch()
        model.search = ""
        model.filter = filter
        model.pageInToday = nil
        // A window that opens gives the list the keyboard by itself.
        if window.isOpen { window.focusRequest = .list }
    }

    private var selectedPerson: Person? {
        guard let id = model.selection else { return nil }
        return model.library.person(id)
    }

    private func editSelectedPerson() {
        guard let id = model.selection, let person = model.library.person(id) else { return }
        window.sheet = .person(person)
    }

    /// The group the sidebar shows, when the filter is a group.
    private var selectedGroup: PersonGroup? {
        guard case .group(let id) = model.filter else { return nil }
        return model.library.groups.first { $0.id == id }
    }

    private func editSelectedGroup() {
        guard let group = selectedGroup else { return }
        window.sheet = .group(group)
    }

    private func deleteSelectedGroup() {
        guard let group = selectedGroup else { return }
        window.groupToDelete = group
    }

    private func deleteSelectedPerson() {
        guard let person = selectedPerson else { return }
        let alert = NSAlert()
        alert.messageText = "Delete \(person.name)?"
        alert.informativeText = "Their notes and history go too. You can undo this until you quit."
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { model.delete(person: person.id) }
    }

    private func setFollowUp(_ day: CalendarDay?) {
        guard let id = model.selection else { return }
        model.setFollowUp(day, for: id)
    }

    private func setRhythm(_ rhythm: Rhythm?) {
        guard let id = model.selection else { return }
        model.setRhythm(rhythm, for: id)
    }

    /// The people of the day's talk-to list whose follow-up day has passed.
    private var passedCount: Int {
        model.day.waiting.filter(\.passed).count
    }
}
