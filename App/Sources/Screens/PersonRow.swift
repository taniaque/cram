import CramCore
import SwiftUI
import UniformTypeIdentifiers

/// What can be dragged inside Cram. People and groups have their own types, so dropping a person on a
/// group never sorts the groups, and neither leaves text behind in a note or another app.
@MainActor
enum CramDrag {
    static let person = UTType(exportedAs: "io.github.taniaque.cram.person")
    static let group = UTType(exportedAs: "io.github.taniaque.cram.group")
    /// What is being dragged. Set at the start of every drag, and only Cram can offer these types.
    private(set) static var id: UUID?

    static func start(_ id: UUID, as type: UTType) -> NSItemProvider {
        self.id = id
        let provider = NSItemProvider()
        let data = Data(id.uuidString.utf8)
        provider.registerDataRepresentation(forTypeIdentifier: type.identifier, visibility: .ownProcess) { done in
            done(data, nil)
            return nil
        }
        return provider
    }
}

struct PersonRowView: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @FocusState.Binding var focus: WindowFocus?
    let person: Person
    var snippet: NoteSnippet? = nil
    var late = false
    var openPerson: () -> Void = {}

    private var selected: Bool { model.selection == person.id }

    /// The birthday words for the Today filter, nil otherwise; a hit from the notes keeps its own line.
    private var birthdayLine: String? {
        guard model.filter == .today else { return nil }
        return model.list.birthday(for: person.id)
    }

    /// Someone who is in Today only for a birthday says so instead of a future date.
    private var dueText: String? {
        if model.filter == .today, model.list.isHereForBirthday(person.id) { return "Today" }
        return person.followUp.map { DueText.short($0, today: model.today) }
    }

    var body: some View {
        Button(action: openPerson) {
            HStack(spacing: 10) {
                PersonCircle(initials: person.initials, colour: model.library.group(person.groupID)?.colour, size: Metrics.circleSmall)
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).font(.bodyStrong).foregroundStyle(Palette.ink).lineLimit(1)
                    if let snippet {
                        (Text(snippet.before).foregroundStyle(Palette.secondary)
                            + Text(snippet.hit).foregroundStyle(Palette.ink)
                            + Text(snippet.after).foregroundStyle(Palette.secondary))
                            .font(.small).lineLimit(1).truncationMode(.tail)
                    } else if let birthday = birthdayLine {
                        Text(birthday).font(.small).foregroundStyle(Palette.ink).lineLimit(1)
                    } else if !person.organisation.isEmpty {
                        Text(person.organisation).font(.small).foregroundStyle(Palette.secondary).lineLimit(1)
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                if let due = dueText {
                    Text(due)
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
        .onDrag { CramDrag.start(person.id, as: CramDrag.person) }
        .contextMenu {
            Button("Edit person") { window.sheet = .person(person) }
            Divider()
            Button("Got in touch") { model.gotInTouch(person.id) }
            Button("In a week") { model.setFollowUp(model.today.adding(days: 7), for: person.id) }
            Button("In a month") { model.setFollowUp(model.today.adding(months: 1), for: person.id) }
            Button("In 3 months") { model.setFollowUp(model.today.adding(months: 3), for: person.id) }
            Divider()
            Picker("Group", selection: Binding(
                get: { person.groupID }, set: { model.setGroup($0, for: person.id) }
            )) {
                ForEach(model.library.groups) { group in
                    Text(group.name).tag(PersonGroup.ID?.some(group.id))
                }
                Divider()
                Text("No group").tag(PersonGroup.ID?.none)
            }
            .pickerStyle(.menu)
        }
    }
}
