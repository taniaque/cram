import CramCore
import SwiftUI
import UniformTypeIdentifiers

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @FocusState.Binding var focus: WindowFocus?
    /// True while the sidebar itself has the keyboard, so the current row shows an outline.
    let keyboardFocus: Bool
    @State private var dragged: PersonGroup.ID?

    private var groups: [PersonGroup] {
        model.library.groups.sorted { $0.order < $1.order }
    }

    /// The rows in their visual order, so the arrow keys can walk them.
    private var filters: [PeopleFilter] {
        [.today, .upcoming, .everyone] + groups.map { .group($0.id) }
    }

    var body: some View {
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
                                count: model.list.count(.group(group.id)),
                                selected: model.filter == .group(group.id)) {
                        model.filter = .group(group.id)
                        focus = .list
                    }
                    .onDrag { dragged = group.id; return NSItemProvider(object: group.id.uuidString as NSString) }
                    .onDrop(of: [UTType.text], delegate: GroupDrop(model: model, target: group.id, dragged: $dragged))
                    .contextMenu {
                        Button("Edit group") { window.sheet = .group(group) }
                        Button("Delete group", role: .destructive) { window.groupToDelete = group }
                    }
                    .accessibilityActions {
                        Button("Edit group") { window.sheet = .group(group) }
                        Button("Delete group", role: .destructive) { window.groupToDelete = group }
                    }
                    .opacity(dragged == group.id ? 0.45 : 1)
                }
                Button { window.sheet = .group(nil) } label: {
                    HStack(spacing: 11) {
                        Image(systemName: "plus").frame(width: 16)
                        Text("New group")
                    }
                    .font(.small)
                    .foregroundStyle(Palette.secondary)
                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                    .padding(.horizontal, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
            }
            .padding(.bottom, 20)
        }
        .frame(width: Metrics.sidebarWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.sidebar)
        .focusable()
        .focusEffectDisabled()
        .focused($focus, equals: .sidebar)
        .focusSection()
        .onKeyPress(.upArrow) { moveFilter(-1); return .handled }
        .onKeyPress(.downArrow) { moveFilter(1); return .handled }
        .onKeyPress(.rightArrow) { focus = .list; return .handled }
        .onKeyPress(.return) { focus = .list; return .handled }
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

    private var deleteGroupTitle: String {
        "Delete \(window.groupToDelete?.name ?? "")?"
    }

    /// Up and down walk the rows; the list follows the new filter at once.
    private func moveFilter(_ amount: Int) {
        let all = filters
        guard let current = all.firstIndex(of: model.filter) else { return }
        let next = max(0, min(all.count - 1, current + amount))
        if next != current { model.filter = all[next] }
    }

    private var destinations: some View {
        VStack(spacing: 3) {
            destination("Today", icon: AppIcon.today, colour: AppIcon.today.colour,
                        count: model.list.count(.today), selected: model.filter == .today) {
                model.filter = .today
                focus = .list
            }
            destination("Upcoming", icon: AppIcon.upcoming, colour: AppIcon.upcoming.colour,
                        count: model.list.count(.upcoming), selected: model.filter == .upcoming) {
                model.filter = .upcoming
                focus = .list
            }
            destination("Everyone", icon: AppIcon.everyone, colour: AppIcon.everyone.colour,
                        count: model.list.count(.everyone), selected: model.filter == .everyone) {
                model.filter = .everyone
                focus = .list
            }
        }
        .padding(.horizontal, 10)
    }

    private func destination(_ title: String, icon: AppIcon?, colour: Color,
                             count: Int, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                if let icon {
                    Image(systemName: icon.symbol).foregroundStyle(colour).frame(width: 16)
                } else {
                    Circle().fill(colour).frame(width: 13, height: 13).padding(.horizontal, 1.5)
                        .accessibilityHidden(true)
                }
                Text(title).lineLimit(1)
                Spacer(minLength: 4)
                if count > 0 { Text("\(count)").foregroundStyle(Palette.secondary) }
            }
            .font(selected ? .bodyStrong : .bodyText)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 40)
            .background(selected ? Palette.selection : Color.clear, in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                if selected && keyboardFocus {
                    RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.action, lineWidth: 2)
                }
            }
            .contentShape(Rectangle())
        }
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
    @Binding var dragged: PersonGroup.ID?

    func performDrop(info: DropInfo) -> Bool {
        defer { dragged = nil }
        guard let id = dragged else { return false }
        var ids = model.library.groups.map(\.id)
        guard let source = ids.firstIndex(of: id), source != ids.firstIndex(of: target) else { return false }
        ids.remove(at: source)
        ids.insert(id, at: ids.firstIndex(of: target) ?? ids.endIndex)
        model.moveGroups(ids)
        return true
    }
}
