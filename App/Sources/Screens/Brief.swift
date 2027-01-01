import AlliesCore
import SwiftUI

struct Brief: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    let person: Person
    @State private var caresAbout = ""
    @State private var promised = ""
    @State private var editing: Field?
    @State private var editingPersonID: Person.ID?
    @FocusState private var focused: Field?

    private enum Field: Hashable { case caresAbout, promised }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Before you meet").font(.sectionTitle).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            row("Last time") {
                if let last = person.lastInteraction {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(last.text).foregroundStyle(Palette.ink)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(last.kind.title), \(DueText.date(last.day, today: model.today))\(last.noReply ? ", no reply" : "")")
                                .font(.small).foregroundStyle(Palette.secondary)
                            if last.noReply || (last.day < model.today && [.call, .email, .note].contains(last.kind)) {
                                Button(last.noReply ? "They replied" : "No reply?") {
                                    model.setNoReply(!last.noReply, interaction: last.id, person: person.id)
                                }
                                .buttonStyle(.plain).font(.small).foregroundStyle(Palette.action)
                                .help(last.noReply ? "\(person.firstName) did answer"
                                      : "\(person.firstName) did not answer. Allies stops suggesting them.")
                            }
                        }
                    }
                    .font(.bodyText)
                    .accessibilityElement(children: .contain)
                } else {
                    Text("No history yet").font(.bodyText).foregroundStyle(Palette.secondary)
                }
            }
            row("Cares about") {
                if editing == .caresAbout {
                    field("What they care about", text: $caresAbout, field: .caresAbout)
                } else {
                    EditableText(value: caresAbout.isEmpty ? "Add what they care about" : caresAbout,
                             empty: caresAbout.isEmpty) { begin(.caresAbout) }
                }
            }
            row("You promised") {
                if editing == .promised {
                    field("What you promised", text: $promised, field: .promised)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        EditableText(value: promised.isEmpty ? "Add what you promised" : promised,
                                 empty: promised.isEmpty, strong: !promised.isEmpty) { begin(.promised) }
                        if !promised.isEmpty {
                            PromiseKeepButton(person: person)
                        }
                    }
                }
            }
            if let birthday = person.birthday {
                row("Birthday") {
                    EditableText(value: Birthdays.line(birthday, today: model.today)) {
                        window.sheet = .person(person)
                    }
                }
            }
            row("Family") {
                FamilyRow(person: person).id(person.id)
            }
            row("Met through") {
                MetThroughRow(person: person).id(person.id)
            }
            let introduced = model.library.metThrough(person.id)
            if !introduced.isEmpty {
                row("Introduced you to") {
                    LinkedNames(links: introduced.map { PersonLink(personID: $0.id, name: $0.name) }).font(.bodyText)
                }
            }
        }
        .onChange(of: person.id) { _, _ in
            commit()
            load()
        }
        .onChange(of: person.caresAbout) { _, new in
            if editing != .caresAbout { caresAbout = new }
        }
        .onChange(of: person.promised) { _, new in
            if editing != .promised { promised = new }
        }
        .onAppear { load() }
        .onDisappear { if editing != nil { commit() } }
        .onChange(of: focused) { old, new in
            guard let old, old != new, editing == old else { return }
            commit()
        }
        .onReceive(NotificationCenter.default.publisher(for: .alliesWillQuit)) { _ in
            commit()
        }
    }

    private func row<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 20) {
            Text(label).font(.bodyText).foregroundStyle(Palette.secondary)
                .frame(width: 112, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func field(_ title: String, text: Binding<String>, field: Field) -> some View {
        TextField(title, text: text, axis: .vertical)
            .textFieldStyle(.plain).font(.bodyText)
            .accessibilityLabel(title)
            .focused($focused, equals: field)
            .onSubmit(commit)
            .onKeyPress(.escape) {
                cancel()
                return .handled
            }
    }

    private func begin(_ field: Field) {
        if editing != nil { commit() }
        let current = model.library.person(person.id) ?? person
        caresAbout = current.caresAbout
        promised = current.promised
        editingPersonID = person.id
        editing = field
        focused = field
    }

    private func cancel() {
        let id = editingPersonID ?? person.id
        let current = model.library.person(id) ?? person
        caresAbout = current.caresAbout
        promised = current.promised
        editing = nil
        editingPersonID = nil
        focused = nil
    }

    private func commit() {
        guard let field = editing, let id = editingPersonID,
              var updated = model.library.person(id) else {
            editing = nil
            editingPersonID = nil
            focused = nil
            return
        }
        switch field {
        case .caresAbout: updated.caresAbout = caresAbout.trimmingCharacters(in: .whitespacesAndNewlines)
        case .promised: updated.promised = promised.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        editing = nil
        editingPersonID = nil
        focused = nil
        if updated != model.library.person(id) { model.save(updated) }
        if id == person.id { caresAbout = updated.caresAbout; promised = updated.promised }
    }

    private func load() {
        caresAbout = person.caresAbout
        promised = person.promised
        editing = nil
        editingPersonID = nil
        focused = nil
    }
}

/// Text that turns into a field when it is clicked. The pointer shows that; nothing else does.
struct EditableText: View {
    let value: String
    var empty = false
    var strong = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(value)
                .font(strong ? .bodyStrong : .bodyText)
                .foregroundStyle(empty ? Palette.secondary : Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    // Reaches outside the text, so the text stays in line with everything around it.
                    if hovering { RoundedRectangle(cornerRadius: 6).fill(Palette.hover).padding(-4) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityHint("Edit")
    }
}
