import AppKit
import CramCore
import Observation
import SwiftUI

struct PeopleColumnView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @FocusState.Binding var focus: WindowFocus?
    var onOpenPerson: (Person.ID) -> Void = { _ in }
    var clearSearch: () -> Void = {}
    var moveAfterRemoval: (ListDirection) -> Bool = { _ in false }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Under Reduce Motion rows fade in and out instead of sliding to their new place.
    private var rowTransition: AnyTransition {
        reduceMotion ? .opacity.animation(.easeOut(duration: 0.15)) : .identity
    }

    private var searching: Bool { !model.search.trimmingCharacters(in: .whitespaces).isEmpty }
    private var sections: [PeopleSection] { model.list.sections(model.filter, search: model.search) }
    private var rows: [ListRow] {
        sections.flatMap { section in
            [ListRow.heading(section.id)] + section.people.map(ListRow.person)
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
                if !searching {
                    Image(systemName: symbol).font(.system(size: 24, weight: .semibold)).foregroundStyle(colour)
                        .accessibilityHidden(true)
                }
                Text(title).font(.listTitle).foregroundStyle(Palette.ink).lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 20).padding(.top, 54).padding(.bottom, 20)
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
                                case .person(let person):
                                    personRow(person)
                                        .transition(rowTransition)
                                }
                            }
                        }
                        .padding(.horizontal, 10).padding(.bottom, 24)
                        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85),
                                   value: rows.map(\.id))
                        if rows.isEmpty { emptyContent }
                    }
                    .focusable()
                    .focusEffectDisabled()
                    .focused($focus, equals: .list)
                    .onChange(of: model.selection) { _, id in
                        // No anchor: the shortest scroll that shows the row, never a jump to the centre.
                        if let id { proxy.scrollTo(ListRow.scrollID(for: id), anchor: nil) }
                    }
                    .onMoveCommand { direction in
                        moveSelection(direction)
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
        .onKeyPress(.rightArrow) {
            guard focus == .list, let id = model.selection else { return .ignored }
            onOpenPerson(id)
            focus = .note
            return .handled
        }
        .onKeyPress(.return) {
            guard focus == .list, let id = model.selection else { return .ignored }
            onOpenPerson(id)
            focus = .note
            return .handled
        }
    }

    private func moveSelection(_ direction: MoveDirection) {
        guard focus == .list else { return }
        let directionAfterRemoval: ListDirection
        switch direction {
        case .up: directionAfterRemoval = .up
        case .down: directionAfterRemoval = .down
        default: return
        }
        if moveAfterRemoval(directionAfterRemoval) { return }
        let ids = sections.flatMap(\.people).map(\.id)
        guard !ids.isEmpty else { return }
        let current = model.selection.flatMap { ids.firstIndex(of: $0) } ?? -1
        let next: Int
        switch direction {
        case .up:
            if current == 0, searching { focus = .search }
            next = max(0, current - 1)
        case .down: next = current < 0 ? 0 : min(ids.count - 1, current + 1)
        default: return
        }
        model.selection = ids[next]
    }

    private func selectEnd(of proxy: ScrollViewProxy, first: Bool) {
        guard focus == .list else { return }
        let ids = sections.flatMap(\.people).map(\.id)
        guard let id = first ? ids.first : ids.last else { return }
        model.selection = id
        proxy.scrollTo(ListRow.scrollID(for: id), anchor: .center)
    }

    private func movePage(in height: CGFloat, by direction: Int) {
        guard focus == .list else { return }
        let ids = sections.flatMap(\.people).map(\.id)
        guard !ids.isEmpty else { return }
        let current = model.selection.flatMap { ids.firstIndex(of: $0) } ?? -1
        let page = max(1, Int(height / 52))
        let next = max(0, min(ids.count - 1, current + direction * page))
        model.selection = ids[next]
    }

    private func resetSearch() {
        model.search = ""
        clearSearch()
        focus = .list
    }

    private func personRow(_ person: Person) -> some View {
        PersonRowView(focus: $focus, person: person, late: person.followUp.map { $0 < model.today } == true) {
            onOpenPerson(person.id)
        }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(model.selection == person.id ? [.isButton, .isSelected] : .isButton)
            .accessibilityLabel(rowLabel(person))
            .accessibilityAction {
                onOpenPerson(person.id)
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
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "EEEE d MMMM"
        let day = formatter.string(from: due.date(hour: 0, in: TimeZone(identifier: "UTC")!))
        return "Next is \(next.name), on \(day)."
    }

    private func searchField(text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").accessibilityHidden(true)
            SearchField(text: text, focus: $focus)
                .onKeyPress(.downArrow) {
                    guard let id = sections.flatMap(\.people).first?.id else { return .handled }
                    model.selection = id
                    focus = .list
                    return .handled
                }
                .onKeyPress(.return) {
                    guard let id = sections.flatMap(\.people).first?.id else { return .handled }
                    model.selection = id
                    focus = .list
                    return .handled
                }
                .onKeyPress(.escape) { resetSearch(); return .handled }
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
        .overlay(RoundedRectangle(cornerRadius: Metrics.fieldRadius).strokeBorder(Palette.line))
    }

    private var symbol: String {
        switch model.filter {
        case .today: return AppIcon.today.symbol
        case .upcoming: return AppIcon.upcoming.symbol
        case .everyone: return AppIcon.everyone.symbol
        case .group: return "circle.fill"
        }
    }

    private var colour: Color {
        switch model.filter {
        case .today: return AppIcon.today.colour
        case .upcoming: return AppIcon.upcoming.colour
        case .everyone: return AppIcon.everyone.colour
        case .group(let id): return model.library.groups.first(where: { $0.id == id })?.colour.dot ?? Palette.secondary
        }
    }

    private func rowLabel(_ person: Person) -> String {
        var parts = [person.name]
        if !person.organisation.isEmpty { parts.append(person.organisation) }
        if let due = person.followUp { parts.append(DueText.short(due, today: model.today)) }
        return parts.joined(separator: ", ")
    }
}

private struct SearchField: NSViewRepresentable {
    @Binding var text: String
    @Binding var focus: WindowFocus?

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> FocusedSearchField {
        let field = FocusedSearchField()
        field.placeholderString = "Find someone"
        field.font = .systemFont(ofSize: 13)
        field.textColor = NSColor(Palette.ink)
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.delegate = context.coordinator
        field.setAccessibilityLabel("Find someone")
        return field
    }

    func updateNSView(_ field: FocusedSearchField, context: Context) {
        context.coordinator.parent = self
        if field.string != text { field.string = text }
        guard let window = field.window else { return }
        if focus == .search {
            if field.currentEditor() == nil { window.makeFirstResponder(field) }
        } else if window.firstResponder === field || field.currentEditor() != nil {
            window.makeFirstResponder(nil)
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: SearchField
        init(parent: SearchField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.string
        }
    }
}

private final class FocusedSearchField: NSTextField {
    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        // A newly focused Mac text field selects its text. Put the caret back at the end.
        DispatchQueue.main.async { [weak self] in
            guard let self, let editor = self.currentEditor() else { return }
            editor.setSelectedRange(NSRange(location: (self.stringValue as NSString).length, length: 0))
        }
        return true
    }
}

private struct TypeToSearch: ViewModifier {
    @Environment(AppModel.self) private var model
    @FocusState.Binding var focus: WindowFocus?
    private static let keys = (Array("abcdefghijklmnopqrstuvwxyz0123456789").map { KeyEquivalent($0) })

    func body(content: Content) -> some View {
        content.onKeyPress(keys: Self.keys) { press in
            guard focus == .list || focus == .sidebar,
                  press.modifiers.subtracting(.shift).isEmpty,
                  let character = press.characters.first,
                  character.isLetter || character.isNumber else { return .ignored }
            model.search += press.characters
            focus = .search
            return .handled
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
    case person(Person)

    var id: String {
        switch self {
        case .heading(let section): return "heading-\(section.rawValue)"
        case .person(let person): return Self.scrollID(for: person.id)
        }
    }

    /// The id a person's row carries in the scroll view, so a selection can scroll to it.
    static func scrollID(for personID: Person.ID) -> String { personID.uuidString }
}

private struct SectionHeading: View {
    let title: String
    let late: Bool

    var body: some View {
        HStack {
            Text(title).font(.listHeading).foregroundStyle(late ? Palette.late : Palette.ink)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.top, 2)
        .padding(.bottom, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
        .accessibilityAddTraits(.isHeader)
    }
}
