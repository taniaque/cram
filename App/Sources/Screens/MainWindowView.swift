import CramCore
import SwiftUI

enum WindowFocus: Hashable {
    case sidebar, list, person, note
}

struct MainWindowView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focus: WindowFocus?
    @State private var searchFocused = false
    @State private var route: EditorRoute?
    var initialText = ""

    private var person: Person? {
        guard let id = model.selection else { return nil }
        return model.library.person(id)
    }

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(focus: $focus, route: $route)
            PeopleColumnView(focus: $focus, searchFocused: $searchFocused, route: $route)
            PersonPageView(person: person, focus: $focus, initialText: initialText)
        }
        .frame(minWidth: 960, minHeight: 600)
        .background(Palette.background)
        .background(WindowKeyMonitor(focus: $focus, searchFocused: $searchFocused))
        .sheet(item: $route) { route in
            switch route {
            case .person(let person): PersonEditor(person: person)
            case .group(let group): GroupEditor(group: group)
            case .importPeople: ImportFlow()
            case .quickLog: QuickLog()
            }
        }
        .onAppear { ensureSelection() }
        .onChange(of: model.filter) { _, _ in ensureSelection() }
        .onChange(of: model.search) { _, _ in ensureSelection() }
        .onChange(of: model.library.people) { _, _ in ensureSelection() }
        .onReceive(NotificationCenter.default.publisher(for: ScreenActions.name)) { notification in
            guard let raw = notification.object as? String,
                  let action = ScreenAction(rawValue: raw) else { return }
            switch action {
            case .newPerson: route = .person(nil)
            case .newGroup: route = .group(nil)
            case .importPeople: route = .importPeople
            case .quickLog: route = .quickLog
            case .find: searchFocused = true
            case .clearSearch: model.search = ""
            case .focusNote: focus = .note
            }
        }
    }

    private func ensureSelection() {
        let people = model.list.sections(model.filter, search: model.search).flatMap(\.people)
        if let model.selection, people.contains(where: { $0.id == model.selection }) { return }
        model.selection = people.first?.id
    }
}

private struct WindowKeyMonitor: NSViewRepresentable {
    @Binding var focus: WindowFocus?
    @Binding var searchFocused: Bool

    func makeNSView(context: Context) -> NSView {
        let view = TabInterceptView()
        view.onTab = {
            let current = focus ?? .sidebar
            switch current {
            case .sidebar: focus = .list
            case .list: focus = .person
            case .person, .note: focus = .sidebar
            }
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        (view as? TabInterceptView)?.onTab = {
            let current = focus ?? .sidebar
            switch current {
            case .sidebar: focus = .list
            case .list: focus = .person
            case .person, .note: focus = .sidebar
            }
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: ()) {
        (view as? TabInterceptView)?.removeMonitor()
    }

    private final class TabInterceptView: NSView {
        var onTab: (@MainActor () -> Void)?
        private var monitor: Any?

        func removeMonitor() {
            if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                MainActor.assumeIsolated {
                    if event.keyCode == 48, event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
                        self.onTab?()
                        return nil as NSEvent?
                    }
                    return event
                }
            }
        }
    }
}
