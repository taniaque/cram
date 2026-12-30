import CramCore
import SwiftUI

struct Brief: View {
    @Environment(AppModel.self) private var model
    let person: Person
    @State private var caresAbout = ""
    @State private var promised = ""
    @State private var editing: Field?
    @FocusState private var focused: Field?

    private enum Field: Hashable { case caresAbout, promised }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Before you meet").font(.sectionTitle).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            row("Last time") {
                if let last = person.lastInteraction {
                    Text("\(last.kind.title), \(DueText.date(last.day, today: model.today))")
                        .foregroundStyle(Palette.ink)
                } else {
                    Text("No history yet").foregroundStyle(Palette.secondary)
                }
            }
            row("Cares about") {
                if editing == .caresAbout {
                    field("What they care about", text: $caresAbout, field: .caresAbout) { save($0) }
                } else {
                    editable(caresAbout.isEmpty ? "Add what they care about" : caresAbout) { editing = .caresAbout }
                }
            }
            row("You promised") {
                if editing == .promised {
                    field("What you promised", text: $promised, field: .promised) { save($0) }
                } else {
                    Text(promised.isEmpty ? "Nothing promised" : promised)
                        .font(promised.isEmpty ? .bodyText : .bodyStrong)
                        .foregroundStyle(promised.isEmpty ? Palette.secondary : Palette.ink)
                        .contentShape(Rectangle())
                        .onTapGesture { editing = .promised }
                }
            }
        }
        .onChange(of: person.id) { _, _ in load() }
        .onChange(of: person.caresAbout) { _, new in caresAbout = new }
        .onChange(of: person.promised) { _, new in promised = new }
        .onAppear { load() }
        .onChange(of: focused) { _, new in
            if new == nil {
                if editing == .caresAbout { save(caresAbout) }
                if editing == .promised { save(promised) }
                editing = nil
            }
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

    private func editable(_ value: String, action: @escaping () -> Void) -> some View {
        Text(value).font(.bodyText).foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(Rectangle()).onTapGesture(perform: action)
            .accessibilityAddTraits(.isButton)
    }

    private func field(_ title: String, text: Binding<String>, field: Field, save: @escaping (String) -> Void) -> some View {
        TextField(title, text: text, axis: .vertical)
            .textFieldStyle(.plain).font(.bodyText)
            .focused($focused, equals: field)
            .onSubmit { save(text.wrappedValue); editing = nil }
            .onKeyPress(.escape) { editing = nil; return .handled }
    }

    private func save(_ value: String) {
        guard var updated = model.library.person(person.id) else { return }
        guard updated.caresAbout != value || updated.promised != value else { return }
        if editing == .caresAbout { updated.caresAbout = value }
        if editing == .promised { updated.promised = value }
        model.save(updated)
    }

    private func load() {
        caresAbout = person.caresAbout
        promised = person.promised
        editing = nil
    }
}
