import AppKit
import CramCore
import Observation
import SwiftUI

enum WindowFocus: Hashable {
    case sidebar, list, person, search
}

struct MainWindowView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openWindow) private var openWindow
    @FocusState private var focus: WindowFocus?
    @State private var keeping: Task<Void, Never>?
    @State private var hasBeenKey = false
    /// Whether the window stands on the screen and can take a question.
    @State private var canAsk = false

    /// What stands beside the sidebar.
    private struct Screen: Hashable {
        let filter: PeopleFilter
        let page: Person.ID?
    }

    private var person: Person? {
        guard let id = model.selection else { return nil }
        return model.library.person(id)
    }

    var body: some View {
        @Bindable var window = window
        HStack(spacing: 0) {
            SidebarView(focus: $focus, keyboardFocus: focus == .sidebar)
            if model.filter == .today {
                TodayView(focus: $focus)
            } else {
                PeopleColumnView(focus: $focus, onChoose: {
                    window.beforeSearch = nil
                    window.picked = nil
                })
                PersonPageView(person: person, focus: $focus)
            }
        }
        .frame(minWidth: 960, minHeight: 600)
        .background(Palette.background)
        .overlay(alignment: .bottom) { NoticeBar() }
        .sheet(item: $window.sheet) { route in
            switch route.destination {
            case .person(let person): PersonEditor(person: person)
            case .group(let group): GroupEditor(group: group)
            case .importPeople: ImportFlow()
            case .quickLog: QuickLog()
            case .assistantReview: AssistantReview()
            }
        }
        .alert(Text(model.alert?.title ?? "Cram"), isPresented: Binding(
            get: { model.alert != nil }, set: { if !$0 { model.alert = nil } }
        )) {
            Button("OK") { model.alert = nil }
        } message: {
            if let alert = model.alert { Text(alert.message) }
        }
        .alert(Text(assistantQuestionTitle), isPresented: Binding(
            // A question cannot stand in front of a sheet, so it waits until that is closed.
            get: { canAsk && model.assistantQuestion != nil && window.sheet == nil },
            set: { if !$0 { model.dismissAssistantQuestion() } }
        )) {
            // First, so that Return leaves the question rather than choosing Allow.
            Button("Not now", role: .cancel) { model.dismissAssistantQuestion() }
                .keyboardShortcut(.defaultAction)
            Button("Allow \(model.assistantQuestion?.assistant ?? "")") {
                if let question = model.assistantQuestion { model.allowAssistant(question.assistant) }
            }
        } message: {
            if let question = model.assistantQuestion {
                Text("\(question.assistant) sees names, roles, organisations and groups, and whether somebody has a picture. It can add people, notes and follow-ups, and suggest pictures. It never sees your notes or how to reach people. You see everything it adds and can take it back.")
            }
        }
        .onAppear {
            if let undoManager { model.undoManager = undoManager }
            model.showWindow = { openWindow(id: "main") }
            window.dropDraftsOfDeleted(in: model.library)
            ensureSelection(selectingPlace: false)
            keepKeyboard(in: .list)
        }
        .task {
            // An assistant can open Cram and ask in the same moment. A question put to a window that is not
            // on the screen yet kept Cram from ever finishing its start on a slow Mac.
            while !(NSRunningApplication.current.isFinishedLaunching
                    && NSApp.windows.contains { $0.isVisible && $0.canBecomeMain }) {
                guard (try? await Task.sleep(for: .milliseconds(100))) != nil else { return }
            }
            canAsk = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willBeginSheetNotification)) { note in
            // macOS lets no app quit while a question is open. This one comes unasked, so it must not
            // hold up quitting or switching the Mac off. The window of the question is there a moment later.
            guard model.assistantQuestion != nil, let parent = note.object as? NSWindow else { return }
            Task { parent.attachedSheet?.preventsApplicationTerminationWhenModal = false }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            guard !hasBeenKey else { return }
            hasBeenKey = true
            keepKeyboard(in: .list)
        }
        .onChange(of: model.filter) { _, new in
            if new != .everyone { window.beforeSearch = nil }
            ensureSelection(selectingPlace: true)
        }
        .onChange(of: Screen(filter: model.filter, page: model.todayPage?.id)) { old, new in
            // The note that had the keyboard is gone; the next one must not take it.
            window.noteFocused = false
            // The arrow keys walk through the sidebar, and a search from Today goes on in its field.
            if focus == .sidebar, old.filter != new.filter { return }
            if window.beforeSearch?.filter == .today { return }
            keepKeyboard(in: new.page == nil ? .list : .person)
        }
        .onChange(of: model.search) { old, new in
            if old.isEmpty, !new.isEmpty {
                if model.filter == .today {
                    searchFromToday()
                } else if window.beforeSearch?.filter != .today {
                    window.beforeSearch = WindowState.SearchMemory(filter: model.filter, selection: model.selection)
                    window.picked = model.selection
                }
            }
            if new.isEmpty { endSearch() } else { ensureSelection(selectingPlace: model.selection == window.picked) }
        }
        .onChange(of: model.today) { _, _ in ensureSelection(selectingPlace: true) }
        .onChange(of: model.noteResults.map(\.id)) { _, _ in
            let automatic = window.beforeSearch != nil && model.selection == window.picked
            ensureSelection(selectingPlace: automatic || model.selection == nil)
        }
        .onChange(of: model.library.people) { _, people in
            if let id = model.selection, !people.contains(where: { $0.id == id }) {
                model.selection = nil
            }
        }
        .onKeyPress(.escape) {
            if model.todayPage != nil {
                guard !Keyboard.isWriting else { return .ignored }
                model.pageInToday = nil
                return .handled
            }
            guard model.search.isEmpty, window.beforeSearch?.filter == .today else { return .ignored }
            endSearch()
            return .handled
        }
        .onChange(of: window.focusRequest) { _, request in
            guard let request else { return }
            // The list takes this one itself: on Today its search field is not there yet.
            if request == .search {
                keeping?.cancel()
                return searchFromToday()
            }
            window.focusRequest = nil
            keepKeyboard(in: request)
        }
    }

    /// Gives the keyboard to one part of the window and sees to it that it stays there. When a part
    /// comes or goes, macOS hands the keyboard to the sidebar a moment later. A key or a click ends it.
    private func keepKeyboard(in place: WindowFocus) {
        let start = ProcessInfo.processInfo.systemUptime
        focus = place
        keeping?.cancel()
        keeping = Task {
            for _ in 0..<25 {
                try? await Task.sleep(for: .milliseconds(20))
                if Task.isCancelled || Keyboard.wasUsed(after: start) || window.noteFocused { return }
                if focus != place { focus = place }
            }
        }
    }

    /// Today has no list, so a search that begins there goes on in Everyone.
    private func searchFromToday() {
        guard model.filter == .today else { return }
        // The note of the line that is open goes away, and the next page must not take the keyboard.
        window.noteFocused = false
        window.beforeSearch = WindowState.SearchMemory(filter: .today, selection: nil)
        window.picked = model.selection
        model.filter = .everyone
    }

    private func ensureSelection(selectingPlace: Bool) {
        if model.filter == .today { return }
        let people = model.list.sections(model.filter, search: model.search).flatMap(\.people)
            + model.noteResults.map(\.person)
        if let id = model.selection, people.contains(where: { $0.id == id }) { return }
        if selectingPlace || model.selection == nil {
            model.selection = people.first?.id
            window.picked = model.selection
        }
    }

    private var assistantQuestionTitle: String {
        "Let \(model.assistantQuestion?.assistant ?? "the assistant") work with Cram?"
    }

    /// Goes back to whoever was open before the search. Someone chosen since then stays open, even
    /// when they are not in the list behind the search. A search that began on Today ends there
    /// again when nobody was chosen; a chosen person stays open in Everyone.
    private func endSearch() {
        let before = window.beforeSearch
        let chosen = model.selection
        let automatic = chosen == window.picked
        window.beforeSearch = nil
        window.picked = nil
        guard let before, automatic else {
            if chosen == nil { ensureSelection(selectingPlace: false) }
            return
        }
        if before.filter == .today {
            model.filter = .today
        } else if before.filter == model.filter {
            model.selection = before.selection
        }
        ensureSelection(selectingPlace: before.filter != model.filter)
    }
}

/// One quiet line at the bottom centre of the window: what just happened, and Undo when the
/// change can be undone. An overlay, so it never moves the content.
private struct NoticeBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var current: Notice?
    @State private var visible = false

    var body: some View {
        Group {
            if let current {
                HStack(spacing: 16) {
                    Text(current.text)
                        .font(.small)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                    if undoManager?.canUndo == true {
                        Button("Undo") { visible = false; undoManager?.undo() }
                            .buttonStyle(.plain)
                            .font(.small)
                            .foregroundStyle(Palette.action)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Palette.field, in: RoundedRectangle(cornerRadius: Metrics.fieldRadius))
                .overlay(RoundedRectangle(cornerRadius: Metrics.fieldRadius)
                    .strokeBorder(Palette.line, lineWidth: 1))
                .opacity(visible ? 1 : 0)
                .allowsHitTesting(visible)
                .accessibilityHidden(!visible)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: visible)
        .padding(.bottom, 20)
        .onChange(of: model.notice) { _, new in
            guard let new, new.showsInWindow else {
                current = nil
                visible = false
                return
            }
            current = new
            visible = true
            AccessibilityNotification.Announcement(new.text).post()
        }
        .task(id: current?.id) {
            guard current != nil else { return }
            do {
                try await Task.sleep(for: .seconds(6))
                visible = false
                // Let the fade finish before the line leaves the window.
                try await Task.sleep(for: .milliseconds(300))
                current = nil
            } catch {
                // A newer notice replaced this one; its own task runs now.
            }
        }
    }
}
