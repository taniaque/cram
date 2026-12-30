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
    @Environment(\.openWindow) private var openWindow
    @FocusState private var focus: WindowFocus?
    @State private var selectionBeforeSearch: Person.ID?

    private var person: Person? {
        guard let id = model.selection else { return nil }
        return model.library.person(id)
    }

    var body: some View {
        @Bindable var window = window
        HStack(spacing: 0) {
            SidebarView(focus: $focus)
            PeopleColumnView(focus: $focus)
            PersonPageView(person: person, focus: $focus)
        }
        .frame(minWidth: 960, minHeight: 600)
        .background(Palette.background)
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
            ensureSelection(selectingPlace: false)
            focus = .list
        }
        .onChange(of: model.filter) { _, _ in ensureSelection(selectingPlace: true) }
        .onChange(of: model.search) { old, new in
            if old.isEmpty, !new.isEmpty { selectionBeforeSearch = model.selection }
            if new.isEmpty, let remembered = selectionBeforeSearch {
                selectionBeforeSearch = nil
                model.selection = remembered
            }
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
