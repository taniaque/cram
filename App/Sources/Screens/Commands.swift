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
    var focusRequest: WindowFocus?
    struct Draft: Codable {
        var person: Person?
        var personText = ""
        var note = ""
    }

    var noteDrafts: [Person.ID: String] = [:] {
        didSet { persistDrafts() }
    }
    var quickLogDraft = Draft() {
        didSet { persistDrafts() }
    }
    /// A group waiting for the delete question, from the menu, the context menu or VoiceOver.
    var groupToDelete: PersonGroup?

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

    /// Forgets the drafts of people who were deleted. The quick note may be for someone who is not saved yet.
    func dropDrafts(of people: [Person]) {
        let deleted = Set(people.filter { $0.deleted != nil }.map(\.id))
        guard !deleted.isEmpty else { return }
        if noteDrafts.keys.contains(where: deleted.contains) {
            noteDrafts = noteDrafts.filter { !deleted.contains($0.key) }
        }
        if let id = quickLogDraft.person?.id, deleted.contains(id) { quickLogDraft = Draft() }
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
        CommandGroup(replacing: .newItem) {
            Button("New person") { window.sheet = .person(nil) }
                .keyboardShortcut("n", modifiers: .command)
            Button("New group") { window.sheet = .group(nil) }
            Button("Import…") { window.sheet = .importPeople }
            Button("Log a note") { window.sheet = .quickLog }
                .keyboardShortcut("l", modifiers: [.shift, .command])
        }
        CommandGroup(after: .pasteboard) {
            Button("Find someone") { window.focusRequest = .search }
                .keyboardShortcut("f", modifiers: .command)
        }
        CommandGroup(before: .toolbar) {
            Button("Today") { model.filter = .today }
                .keyboardShortcut("1", modifiers: .command)
            Button("Upcoming") { model.filter = .upcoming }
                .keyboardShortcut("2", modifiers: .command)
            Button("Everyone") { model.filter = .everyone }
                .keyboardShortcut("3", modifiers: .command)
        }
        CommandMenu("People") {
            Button("Got in touch") {
                if let id = model.selection { model.gotInTouch(id) }
            }
            .keyboardShortcut("d", modifiers: .command)
            .disabled(model.selection == nil)
            Button("In a week") { setFollowUp(model.today.adding(days: 7)) }
            Button("In a month") { setFollowUp(model.today.adding(months: 1)) }
            Button("In 3 months") { setFollowUp(model.today.adding(months: 3)) }
            Divider()
            Button("Write a note") { window.focusRequest = .note }
                .keyboardShortcut("l", modifiers: .command)
                .disabled(model.selection == nil)
        }
        CommandMenu("Group") {
            Button("Edit group") { editSelectedGroup() }
                .disabled(selectedGroup == nil)
            Button("Delete group", role: .destructive) { deleteSelectedGroup() }
                .disabled(selectedGroup == nil)
        }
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
}
