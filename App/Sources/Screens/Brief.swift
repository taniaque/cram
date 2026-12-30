import CramCore
import SwiftUI

struct Brief: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    let person: Person
    @State private var caresAbout = ""
    @State private var promised = ""
    @State private var editing: Field?
    @State private var editingPersonID: Person.ID?
    @State private var keepingPromise = false
    @FocusState private var focused: Field?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                        Text("\(last.kind.title), \(DueText.date(last.day, today: model.today))")
                            .font(.small).foregroundStyle(Palette.secondary)
                    }
                    .font(.bodyText)
                    .accessibilityElement(children: .combine)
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
                    HStack(alignment: .top, spacing: 8) {
                        if !promised.isEmpty && !model.isReadOnly {
                            keepButton
                        }
                        EditableText(value: promised.isEmpty ? "Add what you promised" : promised,
                                 empty: promised.isEmpty, strong: !promised.isEmpty) { begin(.promised) }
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
                FamilyRow(person: person)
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
        .onReceive(NotificationCenter.default.publisher(for: .cramWillQuit)) { _ in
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

    private var keepButton: some View {
        Button {
            keepingPromise = true
            let promise = person.promised
            Task {
                try? await Task.sleep(for: .milliseconds(350))
                model.keepPromise(promise, for: person.id)
                keepingPromise = false
            }
        } label: {
            ZStack {
                Circle().stroke(Palette.secondary, lineWidth: 1.5)
                if keepingPromise {
                    Circle().fill(Palette.done)
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 16, height: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(keepingPromise)
        .accessibilityLabel("Mark as kept")
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: keepingPromise)
    }

    private func field(_ title: String, text: Binding<String>, field: Field) -> some View {
        TextField(title, text: text, axis: .vertical)
            .textFieldStyle(.plain).font(.bodyText)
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
