import CramCore
import SwiftUI

struct NoteBox: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    let person: Person
    @Binding var focus: Bool
    var onSave: () -> Void

    @State private var confirmation: String?
    @State private var clearingAfterSave = false

    private var text: Binding<String> {
        Binding(get: { window.noteDrafts[person.id] ?? "" },
                set: { window.noteDrafts[person.id] = $0 })
    }
    private var match: FollowUpMatch? { FollowUpParser.parse(text.wrappedValue, today: model.today) }
    private var hint: String {
        if let day = match?.day {
            return "Follow up on \(DueText.date(day, today: model.today, locale: Locale(identifier: "en_GB")))"
        }
        return "Add “in 2 weeks” to set a follow-up"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What happened with \(person.firstName)?")
                .font(.composerTitle).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 14) {
                NoteField(text: text, placeholder: "Coffee, wants the term sheet. Follow up in 2 weeks",
                          isFocused: $focus)
                HStack(alignment: .top, spacing: 16) {
                    FollowUpHint(text: hint, notice: confirmation)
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
        }
        .onChange(of: person.id) { _, _ in confirmation = nil }
        .onChange(of: text.wrappedValue) { _, _ in
            if clearingAfterSave { clearingAfterSave = false } else { confirmation = nil }
        }
        .onChange(of: focus) { _, value in if value { confirmation = nil } }
    }

    private func save() {
        let value = text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isReadOnly, !value.isEmpty else { return }
        clearingAfterSave = true
        model.log(value, for: person.id)
        window.noteDrafts[person.id] = nil
        focus = false
        confirmation = model.notice
        onSave()
    }
}
