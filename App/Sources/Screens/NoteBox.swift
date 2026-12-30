import CramCore
import SwiftUI

struct NoteBox: View {
    @Environment(AppModel.self) private var model
    let person: Person
    @Binding var focus: Bool
    var onSave: () -> Void
    var initialText = ""

    @State private var text = ""
    @State private var noticing = false

    private var match: FollowUpMatch? { FollowUpParser.parse(text, today: model.today) }
    private var hint: String {
        if let day = match?.day { return "Follow up on \(DueText.date(day, today: model.today))" }
        return "Add “in 2 weeks” to set a follow-up"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What happened with \(person.firstName)?")
                .font(.composerTitle).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 14) {
                NoteField(text: $text, placeholder: "Coffee, wants the term sheet. Follow up in 2 weeks")
                    .focused($focus)
                    .frame(minHeight: 56, maxHeight: 190)
                HStack(alignment: .top, spacing: 16) {
                    FollowUpHint(text: hint, notice: noticing ? model.notice : nil)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Save", action: save)
                        .buttonStyle(ActionButtonStyle())
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(16)
            .background(Palette.background, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius)
                .strokeBorder(focus ? Palette.action : Palette.line, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.08), radius: 12, x: 0, y: 4)
        }
        .onChange(of: person.id) { _, _ in text = ""; focus = false; noticing = false }
        .onAppear { if !initialText.isEmpty { text = initialText } }
        .onChange(of: focus) { _, value in noticing = false }
        .onChange(of: model.notice) { _, value in if value != nil { noticing = true } }
    }

    private func save() {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        model.log(value, for: person.id)
        text = ""
        focus = false
        noticing = true
        onSave()
    }
}
