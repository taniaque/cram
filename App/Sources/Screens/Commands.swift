import CramCore
import Foundation
import Observation
import SwiftUI

struct EditorRoute: Identifiable, Hashable {
    enum Destination: Hashable {
        case person(Person?)
        case group(PersonGroup?)
        case importPeople, quickLog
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
}

@Observable
@MainActor
final class WindowState {
    var sheet: EditorRoute?
    /// Editors report their changes separately, including an editor opened from another sheet.
    private var openEditors: [UUID] = []
    private var unsavedEditors: Set<UUID> = []
    var sheetHasUnsavedChanges: Bool { !unsavedEditors.isEmpty }
    /// Set only for the quit that follows choosing "Discard changes".
    var quitsAfterDiscard = false
    private(set) var discardRequest = 0
    private(set) var discardEditor: UUID?
    func editorAppeared(_ id: UUID) { openEditors.append(id) }
    func editorDisappeared(_ id: UUID) {
        openEditors.removeAll { $0 == id }
        unsavedEditors.remove(id)
    }
    func setUnsavedChanges(_ changed: Bool, forEditor id: UUID) {
        if changed { unsavedEditors.insert(id) } else { unsavedEditors.remove(id) }
    }
    func clearEditors() {
        openEditors.removeAll()
        unsavedEditors.removeAll()
    }
    func requestDiscard() {
        guard let id = openEditors.last(where: { unsavedEditors.contains($0) }) else { return }
        quitsAfterDiscard = true
        discardEditor = id
        discardRequest += 1
    }
    var focusRequest: WindowFocus?
    /// Whether the cursor stands in the note. The note is an AppKit text view, which SwiftUI's own
    /// focus does not know, so asking SwiftUI to focus it would leave the cursor nowhere.
    var noteFocused = false
    struct Draft: Codable {
        var personID: Person.ID?
        var personText = ""
        var note = ""
        /// Words that look like a date but are not meant as one.
        var ignoredPhrase: String?

        enum CodingKeys: String, CodingKey { case person, personID, personText, note, ignoredPhrase }

        init(personID: Person.ID? = nil, personText: String = "", note: String = "", ignoredPhrase: String? = nil) {
            self.personID = personID
            self.personText = personText
            self.note = note
            self.ignoredPhrase = ignoredPhrase
        }

        init(from decoder: any Decoder) throws {
            let box = try decoder.container(keyedBy: CodingKeys.self)
            // Older drafts held the whole person, including private history.
            guard !box.contains(.person) else {
                throw DecodingError.dataCorruptedError(forKey: .personID, in: box,
                    debugDescription: "An old quick-note draft cannot be read")
            }
            personID = try box.decodeIfPresent(Person.ID.self, forKey: .personID)
            personText = try box.decodeIfPresent(String.self, forKey: .personText) ?? ""
            note = try box.decodeIfPresent(String.self, forKey: .note) ?? ""
            ignoredPhrase = try box.decodeIfPresent(String.self, forKey: .ignoredPhrase)
        }

        func encode(to encoder: any Encoder) throws {
            var box = encoder.container(keyedBy: CodingKeys.self)
            try box.encodeIfPresent(personID, forKey: .personID)
            try box.encode(personText, forKey: .personText)
            try box.encode(note, forKey: .note)
            try box.encodeIfPresent(ignoredPhrase, forKey: .ignoredPhrase)
        }
    }

    /// A new quick-note person has no library id to restore yet, and is never written to defaults.
    var unsavedQuickPerson: Person?

    /// The same for the note box of each person. Forgotten when Cram quits.
    var ignoredPhrases: [Person.ID: String] = [:]

    var noteDrafts: [Person.ID: String] = [:] {
        didSet { persistDrafts() }
    }
    var quickLogDraft = Draft() {
        didSet {
            if quickLogDraft.personID != oldValue.personID { unsavedQuickPerson = nil }
            persistDrafts()
        }
    }

    func quickLogPerson(in library: Library) -> Person? {
        if let id = quickLogDraft.personID { return library.person(id) }
        return unsavedQuickPerson
    }

    func chooseQuickLogPerson(_ person: Person, in library: Library) {
        unsavedQuickPerson = library.person(person.id) == nil ? person : nil
        quickLogDraft.personID = library.person(person.id) == nil ? nil : person.id
    }

    func clearQuickLogDraft() {
        unsavedQuickPerson = nil
        quickLogDraft = Draft()
    }
    /// A group waiting for the delete question, from the menu, the context menu or VoiceOver.
    var groupToDelete: PersonGroup?
    /// The "spread out late people" popover, shared by the Late heading button and the People menu.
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

    /// Forgets drafts of deleted or missing people, at launch and when quitting so undo can restore both.
    func dropDrafts(of people: [Person]) {
        let living = Set(people.filter { $0.deleted == nil }.map(\.id))
        noteDrafts = noteDrafts.filter { living.contains($0.key) }
        if let id = quickLogDraft.personID, !living.contains(id) {
            unsavedQuickPerson = nil
            quickLogDraft = Draft()
        }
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

    var body: some Commands {
        let sheetOpen = window.sheet != nil
        CommandGroup(replacing: .newItem) {
            Button("New person") { window.sheet = .person(nil) }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(sheetOpen)
            Button("New group") { window.sheet = .group(nil) }
                .disabled(sheetOpen)
            Button("Import…") { window.sheet = .importPeople }
                .disabled(sheetOpen)
            Button("Log a note") { window.sheet = .quickLog }
                .keyboardShortcut("l", modifiers: [.shift, .command])
                .disabled(sheetOpen)
        }
        CommandGroup(after: .pasteboard) {
            Button("Find someone") { window.focusRequest = .search }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(sheetOpen)
        }
        CommandGroup(before: .toolbar) {
            Button("Today") { model.filter = .today }
                .keyboardShortcut("1", modifiers: .command)
                .disabled(sheetOpen)
            Button("Upcoming") { model.filter = .upcoming }
                .keyboardShortcut("2", modifiers: .command)
                .disabled(sheetOpen)
            Button("Everyone") { model.filter = .everyone }
                .keyboardShortcut("3", modifiers: .command)
                .disabled(sheetOpen)
        }
        CommandMenu("People") {
            Button("Edit person") { editSelectedPerson() }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(model.selection == nil || sheetOpen)
            Button("Got in touch") {
                if let id = model.selection { model.gotInTouch(id) }
            }
            .keyboardShortcut("d", modifiers: .command)
            .disabled(model.selection == nil || sheetOpen)
            Button("In a week") { setFollowUp(model.today.adding(days: 7)) }
                .keyboardShortcut("1", modifiers: [.option, .command])
                .disabled(model.selection == nil || sheetOpen)
            Button("In a month") { setFollowUp(model.today.adding(months: 1)) }
                .keyboardShortcut("2", modifiers: [.option, .command])
                .disabled(model.selection == nil || sheetOpen)
            Button("In 3 months") { setFollowUp(model.today.adding(months: 3)) }
                .keyboardShortcut("3", modifiers: [.option, .command])
                .disabled(model.selection == nil || sheetOpen)
            Divider()
            Button("Spread out late people…") {
                model.filter = .today
                model.search = ""
                window.catchUpOpen = true
            }
            .disabled(lateCount < 2 || sheetOpen)
            Divider()
            Button("Write a note") { window.noteFocused = true }
                .keyboardShortcut("l", modifiers: .command)
                .disabled(model.selection == nil || sheetOpen)
        }
        CommandMenu("Group") {
            Button("Edit group") { editSelectedGroup() }
                .disabled(selectedGroup == nil || sheetOpen)
            Button("Delete group", role: .destructive) { deleteSelectedGroup() }
                .disabled(selectedGroup == nil || sheetOpen)
        }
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

    private func setFollowUp(_ day: CalendarDay) {
        guard let id = model.selection else { return }
        model.setFollowUp(day, for: id)
    }

    /// Everyone the Late section of the Today list has.
    private var lateCount: Int {
        model.list.sections(.today).first { $0.id == .late }?.people.count ?? 0
    }
}
