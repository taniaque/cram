import AppKit
import CramCore
import Observation
import SwiftUI

enum WindowFocus: Hashable {
    case sidebar, list, person, note, search
}

struct MainWindowView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @Environment(\.undoManager) private var undoManager
    @FocusState private var focus: WindowFocus?
    @State private var selectionBeforeSearch: Person.ID?

    private var person: Person? {
        guard let id = model.selection else { return nil }
        return model.library.person(id)
    }

    var body: some View {
        @Bindable var window = window
        HStack(spacing: 0) {
            SidebarView(focus: $focus, keyboardFocus: focus == .sidebar)
            PeopleColumnView(
                focus: $focus,
                // Someone chosen from the results stays open when the search ends.
                onChoose: { selectionBeforeSearch = nil },
                onEndSearch: {
                    guard let remembered = selectionBeforeSearch else { return }
                    selectionBeforeSearch = nil
                    model.selection = remembered
                }
            )
            PersonPageView(person: person, focus: $focus)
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
            ensureSelection(selectingPlace: false)
            focus = .list
        }
        .onChange(of: model.filter) { _, _ in ensureSelection(selectingPlace: true) }
        .onChange(of: model.search) { old, new in
            if old.isEmpty, !new.isEmpty { selectionBeforeSearch = model.selection }
            ensureSelection(selectingPlace: true)
        }
        .onChange(of: model.library.people) { _, people in
            if let id = model.selection, !people.contains(where: { $0.id == id }) {
                model.selection = nil
            }
        }
        .onChange(of: window.focusRequest) { _, request in
            guard let request else { return }
            switch request {
            case .search:
                focus = .search
            case .note:
                focus = .note
            case .sidebar, .list, .person:
                focus = request
            }
            window.focusRequest = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .cramWillQuit)) { _ in
            window.persistDrafts()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            window.persistDrafts()
        }
    }

    private func ensureSelection(selectingPlace: Bool) {
        let people = model.list.sections(model.filter, search: model.search).flatMap(\.people)
        if let id = model.selection, people.contains(where: { $0.id == id }) { return }
        if selectingPlace || model.selection == nil {
            model.selection = people.first?.id
        }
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
            guard let new, new.showsInWindow else { return }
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
