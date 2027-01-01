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
    /// Counts the wishes to write in the search field.
    @State private var searchesAsked = 0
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
        case .upcoming: return "Upcoming"
        case .today, .everyone, .due, .noReply: return "Everyone"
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
            if !searching, model.filter == .everyone || model.filter == .due || model.filter == .noReply {
                HStack(spacing: 4) {
                    filterPill("All", chosen: model.filter == .everyone) { model.filter = .everyone }
                    filterPill("Due", chosen: model.filter == .due) { model.filter = .due }
                    if model.list.count(.noReply) > 0 || model.filter == .noReply {
                        filterPill("No reply", chosen: model.filter == .noReply) { model.filter = .noReply }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 14)
            }
            GeometryReader { geometry in
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(rows) { row in
                                switch row {
                                case .heading(let section):
                                    SectionHeading(title: section.title)
                                        .padding(.top, 16)
                                        .transition(rowTransition)
                                case .notesHeading:
                                    SectionHeading(title: "In your notes")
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
        .onChange(of: window.focusRequest, initial: true) { _, request in
            guard request == .search else { return }
            window.focusRequest = nil
            searchesAsked += 1
        }
        .task(id: searchesAsked) {
            guard searchesAsked > 0 else { return }
            await SearchHandover.finish { focus = .search }
        }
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

    /// "All" or "Due" under the search field of Everyone.
    private func filterPill(_ title: String, chosen: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.small)
            .foregroundStyle(chosen ? Palette.ink : Palette.secondary)
            .frame(height: 26)
            .padding(.horizontal, 12)
            .background(chosen ? Palette.selection : Color.clear, in: Capsule())
            .contentShape(Capsule())
            .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func choose(_ id: Person.ID) {
        model.selection = id
        onChoose()
    }

    /// VoiceOver does not follow our own selection, so a line chosen by a key is spoken.
    private func chooseByKey(_ id: Person.ID) {
        guard id != model.selection else { return }
        choose(id)
        for case .person(let person, let snippet) in rows where person.id == id {
            AccessibilityNotification.Announcement(rowLabel(person, snippet: snippet)).post()
        }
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
        if let next { chooseByKey(next) }
        focus = .list
    }

    private func selectEnd(of proxy: ScrollViewProxy, first: Bool) {
        guard let id = first ? ids.first : ids.last else { return }
        chooseByKey(id)
        proxy.scrollTo(ListRow.scrollID(for: id), anchor: .center)
    }

    private func movePage(in height: CGFloat, by direction: Int) {
        let ids = ids
        guard !ids.isEmpty else { return }
        let current = model.selection.flatMap { ids.firstIndex(of: $0) } ?? 0
        let page = max(1, Int(height / 56) - 1)
        chooseByKey(ids[max(0, min(ids.count - 1, current + direction * page))])
    }

    private func resetSearch() {
        model.search = ""
        focus = .list
    }

    private func openFirstResult() -> KeyPress.Result {
        // While the notes are still being searched, their last results may belong to fewer letters.
        let named = sections.first?.people.first?.id
        guard let id = named ?? (model.isSearchingNotes ? nil : noteResults.first?.id) else { return .handled }
        chooseByKey(id)
        focus = .list
        return .handled
    }

    private func personRow(_ person: Person, snippet: NoteSnippet? = nil) -> some View {
        PersonRowView(
            focus: $focus, person: person, snippet: snippet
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
        .personRowActions(person)
    }

    private var emptyContent: some View {
        Group {
            if searching {
                let text = model.search.trimmingCharacters(in: .whitespacesAndNewlines)
                EmptyStateView(symbol: "magnifyingglass", title: "No one found",
                               message: "No one matches “\(text.prefix(40))”.")
            } else if model.list.count(.everyone) == 0 {
                LibraryWelcome()
            } else if case .group = model.filter {
                EmptyStateView(symbol: "circle", title: "No one in this group yet",
                               message: "Drag someone here from the list, or edit them and choose this group.")
            } else if model.filter == .noReply {
                EmptyStateView(symbol: AppIcon.everyone.symbol, title: "Everybody has replied",
                               message: "When something gets no answer, say so under “Last time” on their page.")
            } else if model.filter == .due {
                EmptyStateView(symbol: "calendar", title: "Nobody for today",
                               message: "Open someone to choose when to talk next.")
            } else {
                EmptyStateView(symbol: "calendar", title: "Nothing coming up",
                               message: "Open someone and choose when to talk next.")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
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
        case .upcoming: return AppIcon.upcoming.symbol
        case .today, .everyone, .due, .noReply: return AppIcon.everyone.symbol
        case .group: return "circle.fill"
        }
    }

    private var colour: Color {
        if searching { return AppIcon.everyone.colour }
        switch model.filter {
        case .upcoming: return AppIcon.upcoming.colour
        case .today, .everyone, .due, .noReply: return AppIcon.everyone.colour
        case .group(let id): return model.library.groups.first(where: { $0.id == id })?.colour.dot ?? Palette.secondary
        }
    }

    private func rowLabel(_ person: Person, snippet: NoteSnippet? = nil) -> String {
        var parts = [person.name]
        if let snippet {
            parts.append(snippet.text)
        } else if !person.organisation.isEmpty {
            parts.append(person.organisation)
        }
        if let due = person.followUp {
            if due < model.today {
                // A small first letter, as the row reads on after the name: "last in touch 3 weeks ago".
                let words = DueText.long(for: person, today: model.today)
                parts.append(String(words.prefix(1)).lowercased() + words.dropFirst())
            } else {
                parts.append(DueText.short(due, today: model.today))
            }
        }
        if let group = person.groupID.flatMap({ model.library.group($0) }) {
            parts.append(group.name)
        }
        return parts.joined(separator: ", ")
    }
}

/// The welcome an empty library shows, on the Today screen and in the list.
struct LibraryWelcome: View {
    @Environment(WindowState.self) private var window

    var body: some View {
        VStack(spacing: 14) {
            EmptyStateView(symbol: "person.2", title: "Start with the people you already know",
                           message: "Bring them in from Contacts or add someone yourself.")
            HStack(spacing: 10) {
                Button("Import") { window.sheet = .importPeople }
                Button("Add someone") { window.sheet = .person(nil) }
            }
            .buttonStyle(PillButtonStyle())
        }
    }
}

/// Typing in the sidebar or the list starts the search with what was typed.
private struct TypeToSearch: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @FocusState.Binding var focus: WindowFocus?

    func body(content: Content) -> some View {
        content.onKeyPress(characters: .alphanumerics, action: startSearch)
    }

    private func startSearch(_ press: KeyPress) -> KeyPress.Result {
        guard focus == .list || focus == .sidebar, !Keyboard.isWriting,
              press.modifiers.isDisjoint(with: [.command, .control, .option] as EventModifiers)
        else { return .ignored }
        model.search += press.characters
        SearchHandover.begin(typingInto: model)
        window.focusRequest = .search
        return .handled
    }
}

/// While the search field is on its way to the keyboard: a moment, on Today a little longer because
/// the whole list comes up first. It lasts a second at most and ends with a click or a shortcut.
private enum SearchHandover {
    private static var monitor: Any?
    private static var model: AppModel?

    /// The field selects all its text when it gets the keyboard, so the next letter would replace the
    /// first. Until the cursor stands behind the text, letters go straight into the search.
    static func begin(typingInto search: AppModel? = nil) {
        guard monitor == nil else { return }
        model = search
        let ends = Date(timeIntervalSinceNow: 1)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { event in
            guard event.type == .keyDown, Date() < ends,
                  event.modifierFlags.isDisjoint(with: [.command, .control, .option])
            else { end(); return event }
            guard let model, let typed = event.characters, !typed.isEmpty,
                  typed.unicodeScalars.allSatisfy(isWritten)
            else { return event }
            model.search += typed
            return nil
        }
    }

    /// Asks for the field until it has the keyboard; one that is just coming up may not take the first wish.
    static func finish(asking: () -> Void) async {
        begin()
        for _ in 0..<50 where monitor != nil {
            asking()
            try? await Task.sleep(for: .milliseconds(20))
            if Task.isCancelled { return }
            guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isFieldEditor else { continue }
            if let model {
                guard editor.string == model.search else { continue }
                editor.setSelectedRange(NSRange(location: editor.string.utf16.count, length: 0))
            }
            break
        }
        end()
    }

    private static func end() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        model = nil
    }

    /// Neither Return, Escape and Delete nor the arrows, which AppKit keeps in the private area.
    private static func isWritten(_ scalar: Unicode.Scalar) -> Bool {
        !CharacterSet.controlCharacters.contains(scalar) && !(0xF700...0xF8FF).contains(scalar.value)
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
    let title: String

    var body: some View {
        HStack {
            Text(title).font(.listHeading).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.top, 2)
        .padding(.bottom, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
    }
}
