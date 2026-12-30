import CramCore
import SwiftUI

struct PeopleColumnView: View {
    @Environment(AppModel.self) private var model
    @FocusState.Binding var focus: WindowFocus?
    @Binding var searchFocused: Bool
    @Binding var route: EditorRoute?
    @Namespace private var rows

    private var searching: Bool { !model.search.trimmingCharacters(in: .whitespaces).isEmpty }
    private var sections: [PeopleSection] { model.list.sections(model.filter, search: model.search) }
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
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                if !searching {
                    Image(systemName: symbol).font(.system(size: 24, weight: .semibold)).foregroundStyle(colour)
                }
                Text(title).font(.listTitle).foregroundStyle(Palette.ink).lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.horizontal, 20).padding(.top, 54).padding(.bottom, 20)
            searchField.padding(.horizontal, 16).padding(.bottom, 18)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14, pinnedViews: [.sectionHeaders]) {
                        ForEach(sections) { section in
                            Section {
                                ForEach(section.people) { person in
                                    PersonRowView(person: person, late: section.id == .late, focus: $focus)
                                        .id(person.id)
                                        .matchedGeometryEffect(id: person.id, in: rows)
                                        .accessibilityElement(children: .ignore)
                                        .accessibilityLabel(rowLabel(person))
                                        .accessibilityActions {
                                            Button("Got in touch") { model.gotInTouch(person.id) }
                                            Button("In a week") { model.setFollowUp(model.today.adding(days: 7), for: person.id) }
                                            Button("In a month") { model.setFollowUp(model.today.adding(months: 1), for: person.id) }
                                            Button("In 3 months") { model.setFollowUp(model.today.adding(months: 3), for: person.id) }
                                        }
                                }
                            } header: {
                                SectionHeading(title: section.id.title, late: section.id == .late)
                            }
                        }
                    }
                    .padding(.horizontal, 10).padding(.bottom, 24)
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85),
                               value: sections.map { $0.people.map(\.id) })
                    if sections.isEmpty { emptyContent }
                }
                .focused($focus, equals: .list)
                .onChange(of: model.selection) { _, id in
                    if let id { withAnimation(.snappy(duration: 0.35)) { proxy.scrollTo(id, anchor: .center) } }
                }
                .onMoveCommand { direction in
                    let ids = sections.flatMap(\.people).map(\.id)
                    guard !ids.isEmpty else { return }
                    let current = model.selection.flatMap { ids.firstIndex(of: $0) } ?? -1
                    let next: Int
                    switch direction {
                    case .up: next = current <= 0 ? ids.count - 1 : current - 1
                    case .down: next = current < 0 || current + 1 >= ids.count ? 0 : current + 1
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
        .onChange(of: model.filter) { _, _ in searchFocused = false }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                        Button("Import") { route = .import }
                        Button("Add someone") { route = .person(nil) }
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

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.secondary)
            TextField("Find someone", text: $model.search)
                .textFieldStyle(.plain)
                .font(.bodyText)
                .focused($searchFocused)
                .accessibilityLabel("Find someone")
            if !model.search.isEmpty {
                Button { model.search = "" } label: {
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
        .background(Palette.background)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
        .accessibilityAddTraits(.isHeader)
    }
}
