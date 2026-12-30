import CramCore
import SwiftUI
import UniformTypeIdentifiers

/// People and groups use different drag types, so moving a person never reorders the sidebar.
@MainActor
enum PeopleDrag {
    static let personType = UTType(exportedAs: "com.cram.person")
    static var personID: Person.ID?
}

struct PersonRowView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @FocusState.Binding var focus: WindowFocus?
    let person: Person
    var late = false
    var openPerson: () -> Void = {}

    private var selected: Bool { model.selection == person.id }

    var body: some View {
        Button {
            model.selection = person.id
            openPerson()
            focus = .list
        } label: {
            HStack(spacing: 10) {
                PersonCircle(initials: person.initials, colour: model.library.group(person.groupID)?.colour, size: Metrics.circleSmall)
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).font(.bodyStrong).foregroundStyle(Palette.ink).lineLimit(1)
                    if !person.organisation.isEmpty {
                        Text(person.organisation).font(.small).foregroundStyle(Palette.secondary).lineLimit(1)
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                if let due = person.followUp {
                    Text(DueText.short(due, today: model.today))
                        .font(.tiny).foregroundStyle(late ? Palette.late : Palette.secondary)
                        .lineLimit(1)
                        .layoutPriority(2)
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 50)
            .background(selected ? Palette.selection : Color.clear, in: RoundedRectangle(cornerRadius: Metrics.rowRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onDrag {
            PeopleDrag.personID = person.id
            let provider = NSItemProvider()
            provider.registerDataRepresentation(forTypeIdentifier: PeopleDrag.personType.identifier,
                                               visibility: .ownProcess) { completion in
                completion(person.id.uuidString.data(using: .utf8), nil)
                return nil
            }
            return provider
        }
        .contextMenu {
            Button("Edit person") { window.sheet = .person(person) }
            Divider()
            Button("Got in touch") { model.gotInTouch(person.id) }
            Button("In a week") { model.setFollowUp(model.today.adding(days: 7), for: person.id) }
            Button("In a month") { model.setFollowUp(model.today.adding(months: 1), for: person.id) }
            Button("In 3 months") { model.setFollowUp(model.today.adding(months: 3), for: person.id) }
            Divider()
            Menu("Group") {
                ForEach(model.library.groups) { group in
                    groupMenuItem(group)
                }
                if !model.library.groups.isEmpty { Divider() }
                groupMenuItem(nil)
            }
        }
    }

    private func groupMenuItem(_ group: PersonGroup?) -> some View {
        let current = person.groupID == group?.id
        return Button {
            model.setGroup(group?.id, for: person.id)
        } label: {
            HStack {
                Text(group?.name ?? "No group")
                Spacer()
                if current { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
        }
        .accessibilityLabel(group?.name ?? "No group")
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}
