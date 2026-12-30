import CramCore
import SwiftUI

struct NoteBox: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    let person: Person
    @Binding var focus: Bool
    var onSave: () -> Void

    @State private var confirmation: String?

    private var text: Binding<String> {
        Binding(get: { window.noteDrafts[person.id] ?? "" },
                set: { newValue in
                    if newValue.isEmpty {
                        window.noteDrafts[person.id] = nil
                        window.persistDrafts()
                    } else {
                        window.noteDrafts[person.id] = newValue
                    }
                    confirmation = nil
                })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What happened with \(person.firstName)?")
                .font(.composerTitle).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            NoteField(text: text, placeholder: "Coffee, wants the term sheet. Follow up in 2 weeks",
                      isFocused: $focus, label: "What happened with \(person.firstName)?", undoKey: person.id)
            HStack(alignment: .top, spacing: 16) {
                FollowUpHint(text: text.wrappedValue, notice: confirmation)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Save", action: save)
                    .buttonStyle(ActionButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(model.isReadOnly || text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .background(Palette.background, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius)
            .strokeBorder(focus ? Palette.action : Palette.line, lineWidth: 1))
        .shadow(color: Palette.ink.opacity(0.08), radius: 12, x: 0, y: 4)
        .onChange(of: person.id) { _, _ in confirmation = nil }
        .onChange(of: focus) { _, value in if value { confirmation = nil } }
    }

    private func save() {
        let value = text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isReadOnly, !value.isEmpty else { return }
        model.log(value, for: person.id)
        window.noteDrafts[person.id] = nil
        window.persistDrafts()
        focus = false
        confirmation = model.notice?.text
        onSave()
    }
}
