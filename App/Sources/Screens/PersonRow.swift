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
    @FocusState.Binding var focus: WindowFocus?
    let person: Person
    var snippet: NoteSnippet? = nil
    var late = false
    var openPerson: () -> Void = {}

    private var selected: Bool { model.selection == person.id }

    private var dueText: String? {
        person.followUp.map { DueText.short($0, today: model.today) }
    }

    var body: some View {
        Button(action: openPerson) {
            HStack(spacing: 10) {
                PersonCircle(person: person, size: Metrics.circleSmall)
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).font(.bodyStrong).foregroundStyle(Palette.ink).lineLimit(1)
                    if let snippet {
                        (Text(snippet.before).foregroundStyle(Palette.secondary)
                            + Text(snippet.hit).foregroundStyle(Palette.ink)
                            + Text(snippet.after).foregroundStyle(Palette.secondary))
                            .font(.small).lineLimit(1).truncationMode(.tail)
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
            .modifier(Highlight(shown: selected))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onDrag { CramDrag.start(person.id, as: CramDrag.person) }
        .personContextMenu(person)
    }
}

/// The pale surface behind a chosen line. It gets an outline when colour alone must not mark it, and
/// a stronger one where the keyboard is.
struct Highlight: ViewModifier {
    let shown: Bool
    var radius = Metrics.rowRadius
    /// Beyond the line at its sides, and short of it above and below.
    var outside: CGFloat = 0
    var inset: CGFloat = 0
    var hasKeyboard = false
    @Environment(\.accessibilityDifferentiateWithoutColor) private var withoutColour
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content.background {
            if shown {
                let shape = RoundedRectangle(cornerRadius: radius)
                shape.fill(Palette.selection)
                    .overlay {
                        if hasKeyboard || withoutColour || contrast == .increased {
                            shape.strokeBorder(Palette.action, lineWidth: hasKeyboard ? 2 : 1.5)
                        }
                    }
                    .padding(.horizontal, -outside).padding(.vertical, inset)
            }
        }
    }
}

/// The menu a person's row offers everywhere: in the list and on the Today screen.
struct PersonContextMenu: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @AppStorage(AssistantService.onKey) private var assistantsOn = false
    let person: Person

    func body(content: Content) -> some View {
        content.contextMenu {
            Button("Edit person") { window.sheet = .person(person) }
            Divider()
            Button("Got in touch") { model.gotInTouch(person.id) }
            if let last = person.lastInteraction {
                Button(last.noReply ? "They replied" : "No reply") {
                    model.setNoReply(!last.noReply, interaction: last.id, person: person.id)
                }
            }
            Button("In a week") { model.setFollowUp(model.today.adding(days: 7), for: person.id) }
            Button("In a month") { model.setFollowUp(model.today.adding(months: 1), for: person.id) }
            Button("In 3 months") { model.setFollowUp(model.today.adding(months: 3), for: person.id) }
            Button(person.isQuiet ? "Suggest again" : "Don’t suggest") {
                model.setQuiet(!person.isQuiet, for: person.id)
            }
            if assistantsOn {
                Button(person.isPrivate ? "Show to assistants" : "Hide from assistants") {
                    model.setPrivate(!person.isPrivate, for: person.id)
                }
            }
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

/// The VoiceOver actions of a person's row, the same in the list and on the Today screen.
struct PersonRowActions: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    let person: Person

    func body(content: Content) -> some View {
        content.accessibilityActions {
            Button("Got in touch") { model.gotInTouch(person.id) }
            Button("In a week") { model.setFollowUp(model.today.adding(days: 7), for: person.id) }
            Button("In a month") { model.setFollowUp(model.today.adding(months: 1), for: person.id) }
            Button("In 3 months") { model.setFollowUp(model.today.adding(months: 3), for: person.id) }
            Button("Edit person") { window.sheet = .person(person) }
        }
    }
}

extension View {
    func personContextMenu(_ person: Person) -> some View {
        modifier(PersonContextMenu(person: person))
    }

    func personRowActions(_ person: Person) -> some View {
        modifier(PersonRowActions(person: person))
    }
}
