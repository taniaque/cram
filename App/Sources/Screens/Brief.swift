import AppKit
import CramCore
import SwiftUI

struct Brief: View {
    @Environment(AppModel.self) private var model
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
                    Text("\(last.kind.title), \(DueText.date(last.day, today: model.today, locale: Locale(identifier: "en_GB")))")
                        .foregroundStyle(Palette.ink)
                } else {
                    Text("No history yet").foregroundStyle(Palette.secondary)
                }
            }
            row("Cares about") {
                if editing == .caresAbout {
                    field("What they care about", text: $caresAbout, field: .caresAbout)
                } else {
                    editable(caresAbout.isEmpty ? "Add what they care about" : caresAbout,
                             empty: caresAbout.isEmpty) { begin(.caresAbout) }
                }
            }
            row("You promised") {
                if editing == .promised {
                    field("What you promised", text: $promised, field: .promised)
                } else {
                    editable(promised.isEmpty ? "Add what you promised" : promised,
                             empty: promised.isEmpty, strong: !promised.isEmpty) { begin(.promised) }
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
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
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

    private func editable(_ value: String, empty: Bool, strong: Bool = false,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(value)
                .font(strong ? .bodyStrong : .bodyText)
                .foregroundStyle(empty ? Palette.secondary : Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func field(_ title: String, text: Binding<String>, field: Field) -> some View {
        TextField(title, text: text, axis: .vertical)
            .textFieldStyle(.plain).font(.bodyText)
            .focused($focused, equals: field)
            .onSubmit(commit)
            .onKeyPress(.escape) {
                editing = nil
                editingPersonID = nil
                focused = nil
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

    private func commit() {
        guard let field = editing, let id = editingPersonID,
              var updated = model.library.person(id) else {
            editing = nil
            editingPersonID = nil
            focused = nil
            return
        }
        switch field {
        case .caresAbout: updated.caresAbout = caresAbout
        case .promised: updated.promised = promised
        }
        editing = nil
        editingPersonID = nil
        focused = nil
        if updated != model.library.person(id) { model.save(updated) }
    }

    private func load() {
        caresAbout = person.caresAbout
        promised = person.promised
        editing = nil
        editingPersonID = nil
        focused = nil
    }
}
