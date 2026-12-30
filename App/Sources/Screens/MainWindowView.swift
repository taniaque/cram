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
        // Where the keyboard goes at launch, and whenever the part that had it leaves the screen.
        // macOS would choose the sidebar.
        .defaultFocus($focus, model.todayPage == nil ? .list : .person)
        .frame(minWidth: 960, minHeight: 600)
        .background(Palette.background)
        .overlay(alignment: .bottom) { NoticeBar() }
        .sheet(item: $window.sheet) { route in
            switch route.destination {
            case .person(let person): PersonEditor(person: person)
            case .group(let group): GroupEditor(group: group)
            case .importPeople: ImportFlow()
            case .quickLog: QuickLog()
            }
        }
        .alert(Text(model.alert?.title ?? "Cram"), isPresented: Binding(
            get: { model.alert != nil }, set: { if !$0 { model.alert = nil } }
        )) {
            Button("OK") { model.alert = nil }
        } message: {
            if let alert = model.alert { Text(alert.message) }
        }
        .onAppear {
            if let undoManager { model.undoManager = undoManager }
            model.showWindow = { openWindow(id: "main") }
            dropDrafts()
            ensureSelection(selectingPlace: false)
            focus = .list
        }
        .onChange(of: model.filter) { _, new in
            if new != .everyone { window.beforeSearch = nil }
            ensureSelection(selectingPlace: true)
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
        .onReceive(NotificationCenter.default.publisher(for: .cramWillQuit)) { _ in dropDrafts() }
        .onKeyPress(.escape) {
            if model.todayPage != nil {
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
            if request == .search { return searchFromToday() }
            focus = request
            window.focusRequest = nil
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

    /// A library that could not be read holds nobody, so then the drafts are left alone.
    private func dropDrafts() {
        if !model.isReadOnly { window.dropDrafts(notIn: model.library) }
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
