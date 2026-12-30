import AppKit
import CramCore
import Observation
import SwiftUI

struct PeopleColumnView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @FocusState.Binding var focus: WindowFocus?
    var onChoose: () -> Void = {}
    /// The list as it was when the open person left it, so the arrow keys go on from there.
    @State private var beforeRemoval: [Person.ID] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Under Reduce Motion rows fade in and out instead of sliding to their new place.
    private var rowTransition: AnyTransition {
        reduceMotion ? .opacity.animation(.easeOut(duration: 0.15)) : .identity
    }

    private var searching: Bool { !model.search.trimmingCharacters(in: .whitespaces).isEmpty }
    private var sections: [PeopleSection] { model.list.sections(model.filter, search: model.search) }
    private var noteResults: [NoteSearchResult] {
        guard !model.noteResults.isEmpty else { return [] }
        let nameMatches = Set(sections.flatMap(\.people).map(\.id))
        return model.noteResults.filter { !nameMatches.contains($0.id) }
    }
    private var rows: [ListRow] {
        var rows = sections.flatMap { section in
            [ListRow.heading(section.id)] + section.people.map { ListRow.person($0, snippet: nil) }
        }
        let notes = noteResults
        if !notes.isEmpty {
            rows.append(.notesHeading)
            rows.append(contentsOf: notes.map { ListRow.person($0.person, snippet: $0.snippet) })
        }
        return rows
    }
    private var ids: [Person.ID] {
        rows.compactMap { row in
            if case .person(let person, _) = row { return person.id }
            return nil
        }
    }
    private var title: String {
        if searching { return "Search" }
        switch model.filter {
        case .today: return "Today"
        case .upcoming: return "Upcoming"
        case .everyone: return "Everyone"
        case .group(let id): return model.library.groups.first(where: { $0.id == id })?.name ?? "Group"
        }
    }

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 24, weight: .semibold)).foregroundStyle(colour)
                    .accessibilityHidden(true)
                Text(title).font(.listTitle).foregroundStyle(Palette.ink).lineLimit(1)
                    .accessibilityIdentifier("list-title")
                    .truncationMode(.tail)
            }
            .frame(height: 34)
            .padding(.horizontal, 20).padding(.top, 54).padding(.bottom, 18)
            searchField(text: $model.search).padding(.horizontal, 16).padding(.bottom, 18)
            GeometryReader { geometry in
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(rows) { row in
                                switch row {
                                case .heading(let section):
                                    SectionHeading(title: section.title, late: section == .late)
                                        .padding(.top, 16)
                                        .transition(rowTransition)
                                case .notesHeading:
                                    SectionHeading(title: "In your notes", late: false)
                                        .padding(.top, 16)
                                        .transition(rowTransition)
                                case .person(let person, let snippet):
                                    personRow(person, snippet: snippet)
                                        .transition(rowTransition)
                                }
                            }
                        }
                        .padding(.horizontal, 10).padding(.bottom, 24)
                        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85),
                                   value: rows.map(\.id))
                        if rows.isEmpty, !(searching && model.isSearchingNotes) { emptyContent }
                    }
                    .focusable()
                    .focusEffectDisabled()
                    .focused($focus, equals: .list)
                    .onChange(of: model.selection) { _, id in
                        // No anchor: the shortest scroll that shows the row, never a jump to the centre.
                        if let id { proxy.scrollTo(ListRow.scrollID(for: id), anchor: nil) }
                    }
                    .onChange(of: ids) { old, new in
                        guard let id = model.selection, old.contains(id), !new.contains(id) else { return }
                        beforeRemoval = old
                    }
                    .onMoveCommand { direction in
                        switch direction {
                        case .up: move(.up)
                        case .down: move(.down)
                        default: break
                        }
                    }
                    .onKeyPress(.home) { selectEnd(of: proxy, first: true); return .handled }
                    .onKeyPress(.end) { selectEnd(of: proxy, first: false); return .handled }
                    .onKeyPress(.pageUp) { movePage(in: geometry.size.height, by: -1); return .handled }
                    .onKeyPress(.pageDown) { movePage(in: geometry.size.height, by: 1); return .handled }
                }
            }
        }
        .frame(width: Metrics.listWidth)
        .frame(maxHeight: .infinity)
        .background(Palette.background)
        .overlay(alignment: .trailing) { Rectangle().fill(Palette.line).frame(width: 1) }
        .focusSection()
        .typeToSearch(focus: $focus)
        .onKeyPress(.escape) {
            guard !model.search.isEmpty else { return .ignored }
            resetSearch()
            return .handled
        }
        .onKeyPress(.leftArrow) {
            guard focus == .list else { return .ignored }
            focus = .sidebar
            return .handled
        }
        .onKeyPress(.rightArrow) { writeNote() }
        .onKeyPress(.return) { writeNote() }
    }

    private func choose(_ id: Person.ID) {
        model.selection = id
        onChoose()
    }

    private func writeNote() -> KeyPress.Result {
        guard focus == .list, let id = model.selection else { return .ignored }
        choose(id)
        window.noteFocused = true
        return .handled
    }

    private func move(_ direction: ListDirection) {
        let ids = ids
        if direction == .up, searching, let first = ids.first, first == model.selection {
            focus = .search
            return
        }
        let current = model.selection.flatMap { ids.firstIndex(of: $0) }
        let next: Person.ID?
        if let current {
            next = ids[max(0, min(ids.count - 1, current + (direction == .up ? -1 : 1)))]
        } else if let gap = model.selection.flatMap({ beforeRemoval.firstIndex(of: $0) }) {
            next = nextListSelection(before: beforeRemoval, after: ids, lastPosition: gap, direction: direction)
        } else {
            next = ids.first
        }
        if let next { choose(next) }
        focus = .list
    }

    private func selectEnd(of proxy: ScrollViewProxy, first: Bool) {
        guard let id = first ? ids.first : ids.last else { return }
        choose(id)
        proxy.scrollTo(ListRow.scrollID(for: id), anchor: .center)
    }

    private func movePage(in height: CGFloat, by direction: Int) {
        let ids = ids
        guard !ids.isEmpty else { return }
        let current = model.selection.flatMap { ids.firstIndex(of: $0) } ?? 0
        let page = max(1, Int(height / 56) - 1)
        choose(ids[max(0, min(ids.count - 1, current + direction * page))])
    }

    private func resetSearch() {
        model.search = ""
        focus = .list
    }

    private func openFirstResult() -> KeyPress.Result {
        // While the notes are still being searched, their last results may belong to fewer letters.
        let named = sections.first?.people.first?.id
        guard let id = named ?? (model.isSearchingNotes ? nil : noteResults.first?.id) else { return .handled }
        choose(id)
        focus = .list
        return .handled
    }

    private func personRow(_ person: Person, snippet: NoteSnippet? = nil) -> some View {
        PersonRowView(
            focus: $focus, person: person, snippet: snippet,
            late: person.followUp.map { $0 < model.today } == true
        ) {
            choose(person.id)
            focus = .list
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(model.selection == person.id ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(rowLabel(person, snippet: snippet))
        .accessibilityAction {
            choose(person.id)
            focus = .list
        }
        .accessibilityActions {
            Button("Got in touch") { model.gotInTouch(person.id) }
            Button("In a week") { model.setFollowUp(model.today.adding(days: 7), for: person.id) }
            Button("In a month") { model.setFollowUp(model.today.adding(months: 1), for: person.id) }
            Button("In 3 months") { model.setFollowUp(model.today.adding(months: 3), for: person.id) }
            Button("Edit person") { window.sheet = .person(person) }
        }
    }

    private var emptyContent: some View {
        Group {
            if searching {
                let text = model.search.trimmingCharacters(in: .whitespacesAndNewlines)
                EmptyStateView(symbol: "magnifyingglass", title: "No one found",
                               message: "No one matches “\(text.prefix(40))”.")
            } else if model.list.count(.everyone) == 0 {
                VStack(spacing: 14) {
                    EmptyStateView(symbol: "person.2", title: "Start with the people you already know",
                                   message: "Bring them in from Contacts or add someone yourself.")
                    HStack(spacing: 10) {
                        Button("Import") { window.sheet = .importPeople }
                        Button("Add someone") { window.sheet = .person(nil) }
                    }
                    .buttonStyle(PillButtonStyle())
                }
            } else if model.filter == .today {
                EmptyStateView(symbol: "sun.max", title: "All caught up", message: todayMessage)
            } else if case .group = model.filter {
                EmptyStateView(symbol: "circle", title: "No one in this group yet",
                               message: "Drag someone here from the list, or edit them and choose this group.")
            } else {
                EmptyStateView(symbol: "calendar", title: "Nothing coming up",
                               message: "Open someone and choose when to talk next.")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
    }

    private var todayMessage: String {
        guard let next = model.list.sections(.upcoming).flatMap(\.people).first,
              let due = next.followUp else { return "Open someone and choose when to talk next." }
        return "Next is \(next.name), on \(DueText.dateWithWeekday(due, today: model.today))."
    }

    private func searchField(text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").accessibilityHidden(true)
            TextField("Find someone", text: text)
                .textFieldStyle(.plain)
                .font(.bodyText)
                .foregroundStyle(Palette.ink)
                .focused($focus, equals: .search)
                .accessibilityLabel("Find someone")
                .onKeyPress(.downArrow) { openFirstResult() }
                .onSubmit { _ = openFirstResult() }
                .onKeyPress(.escape) {
                    guard !model.search.isEmpty else { return .ignored }
                    resetSearch()
                    return .handled
                }
            if !model.search.isEmpty {
                Button {
                    resetSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.secondary)
                        .accessibilityHidden(true)
                }
                .buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 10)
        .frame(height: 38)
        .background(Palette.field, in: RoundedRectangle(cornerRadius: Metrics.fieldRadius))
        .overlay(RoundedRectangle(cornerRadius: Metrics.fieldRadius)
            .strokeBorder(focus == .search ? Palette.action : Palette.line))
    }

    private var symbol: String {
        if searching { return AppIcon.everyone.symbol }
        switch model.filter {
        case .today: return AppIcon.today.symbol
        case .upcoming: return AppIcon.upcoming.symbol
        case .everyone: return AppIcon.everyone.symbol
        case .group: return "circle.fill"
        }
    }

    private var colour: Color {
        if searching { return AppIcon.everyone.colour }
        switch model.filter {
        case .today: return AppIcon.today.colour
        case .upcoming: return AppIcon.upcoming.colour
        case .everyone: return AppIcon.everyone.colour
        case .group(let id): return model.library.groups.first(where: { $0.id == id })?.colour.dot ?? Palette.secondary
        }
    }

    private func rowLabel(_ person: Person, snippet: NoteSnippet? = nil) -> String {
        var parts = [person.name]
        if let snippet {
            parts.append(snippet.text)
        } else if model.filter == .today, let birthday = model.list.birthday(for: person.id) {
            parts.append(birthday)
        } else if !person.organisation.isEmpty {
            parts.append(person.organisation)
        }
        if model.filter == .today, model.list.isHereForBirthday(person.id) {
            parts.append("Today")
        } else if let due = person.followUp {
            parts.append(DueText.short(due, today: model.today))
        }
        if let group = person.groupID.flatMap({ model.library.group($0) }) {
            parts.append(group.name)
        }
        return parts.joined(separator: ", ")
    }
}

/// Typing in the sidebar or the list starts the search with what was typed.
private struct TypeToSearch: ViewModifier {
    @Environment(AppModel.self) private var model
    @FocusState.Binding var focus: WindowFocus?

    func body(content: Content) -> some View {
        content.onKeyPress(characters: .alphanumerics, action: startSearch)
    }

    private func startSearch(_ press: KeyPress) -> KeyPress.Result {
        guard focus == .list || focus == .sidebar,
              press.modifiers.isDisjoint(with: [.command, .control, .option] as EventModifiers)
        else { return .ignored }
        model.search += press.characters
        focus = .search
        Task { await putCursorAtEnd() }
        return .handled
    }

    /// A text field on the Mac selects all its text when it gets the keyboard, so the next letter
    /// would replace the first. The field's editor appears a moment after the focus is asked for.
    private func putCursorAtEnd() async {
        for _ in 0..<10 {
            let responder: NSResponder? = NSApp.keyWindow?.firstResponder
            if let editor = responder as? NSTextView, editor.string == model.search {
                editor.setSelectedRange(NSRange(location: editor.string.utf16.count, length: 0))
                return
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
}

extension View {
    func typeToSearch(focus: FocusState<WindowFocus?>.Binding) -> some View {
        modifier(TypeToSearch(focus: focus))
    }
}

private enum ListRow: Identifiable {
    case heading(DueSection)
    case notesHeading
    case person(Person, snippet: NoteSnippet?)

    var id: String {
        switch self {
        case .heading(let section): return "heading-\(section.rawValue)"
        case .notesHeading: return "heading-notes"
        case .person(let person, _): return Self.scrollID(for: person.id)
        }
    }

    /// The id a person's row carries in the scroll view, so a selection can scroll to it.
    static func scrollID(for personID: Person.ID) -> String { personID.uuidString }
}

private struct SectionHeading: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    let title: String
    let late: Bool

    private var searching: Bool { !model.search.trimmingCharacters(in: .whitespaces).isEmpty }
    private var lateCount: Int {
        model.list.sections(.today).first { $0.id == .late }?.people.count ?? 0
    }
    /// The button appears in the Today list with five or more late people, and stays while the
    /// popover is open even when fewer are late, so the popover has something to point at.
    private var showSpread: Bool {
        late && model.filter == .today && !searching && (lateCount >= 5 || window.catchUpOpen)
    }

    var body: some View {
        @Bindable var window = window
        HStack {
            Text(title).font(.listHeading).foregroundStyle(late ? Palette.late : Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if showSpread {
                Button {
                    window.catchUpOpen = true
                } label: {
                    Text("Spread out").font(.small).foregroundStyle(Palette.action)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Spread out late people")
                .popover(isPresented: $window.catchUpOpen, arrowEdge: .bottom) {
                    CatchUpView()
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 2)
        .padding(.bottom, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
    }
}
