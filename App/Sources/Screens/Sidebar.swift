import Accessibility
import AlliesCore
import SwiftUI
import UniformTypeIdentifiers

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @FocusState.Binding var focus: WindowFocus?
    /// True while the sidebar itself has the keyboard, so the current row shows an outline.
    let keyboardFocus: Bool
    /// The group a dragged person would join.
    @State private var dropTarget: PersonGroup.ID?

    private var groups: [PersonGroup] { model.library.groups }

    /// One plain line at the bottom while there is something new from assistants.
    private var assistantLine: String? {
        let pictures = model.waitingPictures.count
        if pictures > 0 {
            return pictures == 1 ? "1 picture to look at" : "\(pictures) pictures to look at"
        }
        let new = model.newAssistantChanges
        guard let first = new.first else { return nil }
        let isOne = new.allSatisfy { $0.assistant == first.assistant }
        return "\(new.count) new from \(isOne ? first.assistant : "assistants")"
    }

    /// The rows in their visual order, so the arrow keys can walk them.
    private var filters: [PeopleFilter] {
        [.today, .upcoming, .everyone] + groups.map { .group($0.id) }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    destinations
                        .padding(.top, 54)
                    Text("Groups")
                        .font(.listHeading)
                        .foregroundStyle(Palette.secondary)
                        .padding(.horizontal, 20)
                        .padding(.top, 26)
                        .padding(.bottom, 10)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(groups) { group in
                        destination(group.name, icon: nil, colour: group.colour.dot,
                                    filter: .group(group.id), dropHighlight: dropTarget == group.id)
                        .padding(.horizontal, 10)
                        .onDrag { AlliesDrag.start(group.id, as: AlliesDrag.group) }
                        .onDrop(of: [AlliesDrag.person, AlliesDrag.group],
                                delegate: GroupDrop(model: model, target: group.id, dropTarget: $dropTarget))
                        .contextMenu {
                            Button("Edit group") { window.sheet = .group(group) }
                            Button("Delete group", role: .destructive) { window.groupToDelete = group }
                        }
                        .accessibilityActions {
                            Button("Edit group") { window.sheet = .group(group) }
                            Button("Delete group", role: .destructive) { window.groupToDelete = group }
                            if let index = groups.firstIndex(of: group), index > 0 {
                                Button("Move up") { moveGroup(group, by: -1) }
                            }
                            if let index = groups.firstIndex(of: group), index < groups.count - 1 {
                                Button("Move down") { moveGroup(group, by: 1) }
                            }
                        }
                    }
                    Button { window.sheet = .group(nil) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "plus").frame(width: Metrics.sidebarIcon).accessibilityHidden(true)
                            Text("New group")
                        }
                        .font(.small)
                        .foregroundStyle(Palette.secondary)
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                        .padding(.horizontal, 20)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                }
                .padding(.bottom, 20)
            }
            .onChange(of: model.filter) { _, filter in proxy.scrollTo(filter, anchor: nil) }
        }
        // Inside the width of the sidebar, or the line would make it wider.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let line = assistantLine {
                Button { window.sheet = .assistantReview } label: {
                    Text(line)
                        .font(.small)
                        .foregroundStyle(Palette.action)
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                        .padding(.horizontal, 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .padding(.bottom, 6)
                .background(Palette.sidebar)
            }
        }
        .frame(width: Metrics.sidebarWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.sidebar)
        .focusable()
        .focusEffectDisabled()
        .focused($focus, equals: .sidebar)
        .focusSection()
        .typeToSearch(focus: $focus)
        .onKeyPress(.upArrow) { moveFilter(-1); return .handled }
        .onKeyPress(.downArrow) { moveFilter(1); return .handled }
        .onKeyPress(.rightArrow) { moveToPage(); return .handled }
        .onKeyPress(.return) { moveToPage(); return .handled }
        .accessibilityElement(children: .contain)
        .confirmationDialog(deleteGroupTitle, isPresented: Binding(
            get: { window.groupToDelete != nil },
            set: { if !$0 { window.groupToDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let group = window.groupToDelete { model.delete(group: group.id) }
                window.groupToDelete = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The people stay in Everyone. You can undo this until you quit.")
        }
    }

    private func moveToPage() {
        focus = model.todayPage == nil ? .list : .person
    }

    private func moveGroup(_ group: PersonGroup, by amount: Int) {
        let ids = groups.map(\.id)
        guard let index = ids.firstIndex(of: group.id), ids.indices.contains(index + amount) else { return }
        var reordered = ids
        reordered.swapAt(index, index + amount)
        model.moveGroups(reordered)
        AccessibilityNotification.Announcement("\(group.name), \(index + amount + 1) of \(groups.count)").post()
    }

    private var deleteGroupTitle: String {
        "Delete \(window.groupToDelete?.name ?? "")?"
    }

    /// Up and down walk the rows; the list follows the new filter at once.
    private func moveFilter(_ amount: Int) {
        window.beforeSearch = nil
        window.picked = nil
        model.search = ""
        let all = filters
        guard let current = all.firstIndex(where: isShown) else { return }
        let next = max(0, min(all.count - 1, current + amount))
        if next != current { model.filter = all[next] }
    }

    /// Nothing is marked while a search runs, because the results come from everywhere.
    /// The Due and No reply pills of Everyone count as Everyone here.
    private func isShown(_ filter: PeopleFilter) -> Bool {
        guard model.search.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        if filter == .everyone { return model.filter == .everyone || model.filter == .due || model.filter == .noReply }
        return model.filter == filter
    }

    /// The number beside a destination: the day's talk-to count for Today, the list's for the rest.
    private func count(_ filter: PeopleFilter) -> Int {
        filter == .today ? model.day.waiting.count : model.list.count(filter)
    }

    private func show(_ filter: PeopleFilter) {
        window.beforeSearch = nil
        window.picked = nil
        model.search = ""
        model.filter = filter
        model.pageInToday = nil
        window.focusRequest = .list
    }

    private var destinations: some View {
        VStack(spacing: 3) {
            destination("Today", icon: .today, colour: AppIcon.today.colour, filter: .today)
            destination("Upcoming", icon: .upcoming, colour: AppIcon.upcoming.colour, filter: .upcoming)
            destination("Everyone", icon: .everyone, colour: AppIcon.everyone.colour, filter: .everyone)
        }
        .padding(.horizontal, 10)
    }

    private func destination(_ title: String, icon: AppIcon?, colour: Color,
                             filter: PeopleFilter, dropHighlight: Bool = false) -> some View {
        let selected = isShown(filter)
        let count = count(filter)
        return Button { show(filter) } label: {
            HStack(spacing: 10) {
                Group {
                    if let icon {
                        Image(systemName: icon.symbol).font(.system(size: icon.size, weight: .medium))
                            .foregroundStyle(colour)
                    } else {
                        Circle().fill(colour).frame(width: 13, height: 13)
                    }
                }
                .frame(width: Metrics.sidebarIcon)
                .accessibilityHidden(true)
                Text(title).lineLimit(1)
                Spacer(minLength: 4)
                if count > 0 { Text("\(count)").foregroundStyle(Palette.secondary) }
            }
            .font(selected ? .bodyStrong : .bodyText)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 40)
            .modifier(Highlight(shown: selected || dropHighlight, radius: 9, hasKeyboard: selected && keyboardFocus))
            .contentShape(Rectangle())
        }
        .id(filter)
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityLabel(title)
        .accessibilityValue(count == 0 ? "" : "\(count) \(count == 1 ? "person" : "people")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct GroupDrop: DropDelegate {
    let model: AppModel
    let target: PersonGroup.ID
    @Binding var dropTarget: PersonGroup.ID?

    private func holdsPerson(_ info: DropInfo) -> Bool { info.hasItemsConforming(to: [AlliesDrag.person]) }

    func dropEntered(info: DropInfo) {
        if holdsPerson(info) { dropTarget = target }
    }

    func dropExited(info: DropInfo) {
        if dropTarget == target { dropTarget = nil }
    }

    func performDrop(info: DropInfo) -> Bool {
        dropTarget = nil
        guard let id = AlliesDrag.id else { return false }
        if holdsPerson(info) {
            model.setGroup(target, for: id)
        } else {
            let ids = model.library.groups.map(\.id)
            let sorted = reorderedGroupIDs(ids, dragged: id, over: target)
            if sorted != ids { model.moveGroups(sorted) }
        }
        return true
    }
}
