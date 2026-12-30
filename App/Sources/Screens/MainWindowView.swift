import CramCore
import SwiftUI

enum WindowFocus: Hashable {
    case sidebar, list, person, note, search
}

struct MainWindowView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @Environment(\.undoManager) private var undoManager
    @FocusState private var focus: WindowFocus?
    @State private var searchFocused = false

    private var person: Person? {
        guard let id = model.selection else { return nil }
        return model.library.person(id)
    }

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(focus: $focus)
            PeopleColumnView(focus: $focus, searchFocused: $searchFocused)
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
        .onAppear {
            model.undoManager = undoManager
            ensureSelection(selectingPlace: false)
        }
        .onChange(of: undoManager) { _, new in
            model.undoManager = new
        }
        .onChange(of: model.filter) { _, _ in ensureSelection(selectingPlace: true) }
        .onChange(of: model.search) { _, _ in ensureSelection(selectingPlace: true) }
        .onChange(of: model.library.people) { _, people in
            if let id = model.selection, !people.contains(where: { $0.id == id }) {
                model.selection = nil
            }
        }
        .onChange(of: window.focusRequest) { _, request in
            guard let request else { return }
            switch request {
            case .search:
                focus = nil
                searchFocused = true
            case .note:
                searchFocused = false
                focus = .note
            case .sidebar, .list, .person:
                searchFocused = false
                focus = request
            }
            window.focusRequest = nil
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
