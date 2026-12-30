import CramCore
import Observation
import SwiftUI

struct PeopleColumnView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @FocusState.Binding var focus: WindowFocus?
    @Binding var searchFocused: Bool
    @State private var layout = ListLayout()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let scrollSpace = "people-list"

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
                }
                Text(title).font(.listTitle).foregroundStyle(Palette.ink).lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 20).padding(.top, 54).padding(.bottom, 20)
            searchField(text: $model.search).padding(.horizontal, 16).padding(.bottom, 18)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(rows) { row in
                            switch row {
                            case .heading(let section):
                                SectionHeading(title: section.title, late: section == .late)
                                    .padding(.top, 16)
                            case .person(let person):
                                PersonRowView(person: person, late: person.followUp.map { $0 < model.today } == true, focus: $focus)
                                    .background(rowLayout(person.id))
                                    .accessibilityElement(children: .ignore)
                                    .accessibilityAddTraits(.isButton)
                                    .accessibilityAddTraits(model.selection == person.id ? .isSelected : [])
                                    .accessibilityLabel(rowLabel(person))
                                    .accessibilityAction {
                                        model.selection = person.id
                                        focus = .list
                                    }
                                    .accessibilityActions {
                                        Button("Got in touch") { model.gotInTouch(person.id) }
                                        Button("In a week") { model.setFollowUp(model.today.adding(days: 7), for: person.id) }
                                        Button("In a month") { model.setFollowUp(model.today.adding(months: 1), for: person.id) }
                                        Button("In 3 months") { model.setFollowUp(model.today.adding(months: 3), for: person.id) }
                                    }
                            }
                        }
                    }
                    .padding(.horizontal, 10).padding(.bottom, 24)
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85),
                               value: rows.map(\.id))
                    if rows.isEmpty { emptyContent }
                }
                .coordinateSpace(name: Self.scrollSpace)
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(key: ListLayoutKey.self, value: ListLayout(viewport: geometry.size.height))
                    }
                }
                .onPreferenceChange(ListLayoutKey.self) { layout = $0 }
                .focusable()
                .focusEffectDisabled()
                .focused($focus, equals: .list)
                .onAppear {
                    if let id = model.selection { scrollSelectionIfNeeded(id, using: proxy) }
                }
                .onChange(of: model.selection) { _, id in
                    if let id { scrollSelectionIfNeeded(id, using: proxy) }
                }
                .onMoveCommand { direction in
                    let ids = sections.flatMap(\.people).map(\.id)
                    guard let first = ids.first else { return }
                    let current = model.selection.flatMap { ids.firstIndex(of: $0) } ?? -1
                    let next: Int
                    switch direction {
                    case .up: next = max(0, current - 1)
                    case .down: next = current < 0 ? 0 : min(ids.count - 1, current + 1)
                    default: return
                    }
                    model.selection = ids[next]
                    focus = .list
                }
            }
        }
        .frame(width: Metrics.listWidth)
        .frame(maxHeight: .infinity)
        .background(Palette.background)
        .overlay(alignment: .trailing) { Rectangle().fill(Palette.line).frame(width: 1) }
        .focusSection()
        .onChange(of: model.filter) { _, _ in searchFocused = false }
    }

    private func rowLayout(_ id: Person.ID) -> some View {
        GeometryReader { geometry in
            Color.clear.preference(key: ListLayoutKey.self, value: ListLayout(
                frames: [id: geometry.frame(in: .named(Self.scrollSpace))]
            ))
        }
    }

    private func scrollSelectionIfNeeded(_ id: Person.ID, using proxy: ScrollViewProxy) {
        if layout.viewport > 0, let frame = layout.frames[id],
           frame.intersects(CGRect(x: 0, y: 0, width: frame.width, height: layout.viewport)) { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            proxy.scrollTo(id)
        }
    }

    private var emptyContent: some View {
        Group {
            if searching {
                EmptyStateView(symbol: "magnifyingglass", title: "No one found",
                               message: "Try a different name or organisation.")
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
                EmptyStateView(symbol: "sun.max", title: "All caught up",
                               message: "Enjoy the quiet. Your next follow-ups are in Upcoming.")
            } else if case .group = model.filter {
                EmptyStateView(symbol: "circle", title: "No one in this group yet",
                               message: "Edit someone to add them to this group.")
            } else {
                EmptyStateView(symbol: "calendar", title: "Nothing coming up",
                               message: "Add a follow-up when you next meet someone.")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
    }

    private func searchField(text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.secondary)
            TextField("Find someone", text: text)
                .textFieldStyle(.plain)
                .font(.bodyText)
                .focused($searchFocused)
                .accessibilityLabel("Find someone")
                .onKeyPress(.escape) {
                    model.search = ""
                    searchFocused = false
                    focus = .list
                    return .handled
                }
            if !model.search.isEmpty {
                Button {
                    model.search = ""
                    searchFocused = false
                    focus = .list
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.secondary)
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

private enum ListRow: Identifiable {
    case heading(DueSection)
    case person(Person)

    var id: String {
        switch self {
        case .heading(let section): return "heading-\(section.rawValue)"
        case .person(let person): return person.id.uuidString
        }
    }
}

private struct ListLayout: Equatable {
    var viewport: CGFloat = 0
    var frames: [Person.ID: CGRect] = [:]
}

private struct ListLayoutKey: PreferenceKey {
    static var defaultValue: ListLayout { ListLayout() }

    static func reduce(value: inout ListLayout, nextValue: () -> ListLayout) {
        let next = nextValue()
        if next.viewport > 0 { value.viewport = next.viewport }
        value.frames.merge(next.frames) { _, new in new }
    }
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
