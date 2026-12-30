import CramCore
import SwiftUI

struct NoteBox: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    let person: Person
    @Binding var focus: Bool
    var onSave: () -> Void

    @State private var ignoredRange: NSRange?
    @State private var savedEntry: Interaction.ID?
    @State private var savedMessage: String?

    private var text: Binding<String> {
        Binding(get: { window.noteDrafts[person.id] ?? "" },
                set: { newValue in
                    guard newValue != text.wrappedValue else { return }
                    window.noteDrafts[person.id] = newValue.isEmpty ? nil : newValue
                    ignoredRange = nil
                    savedEntry = nil
                    savedMessage = nil
                })
    }
    private var range: NSRange? {
        FollowUpParser.parse(text.wrappedValue, today: model.today)
            .map { NSRange($0.range, in: text.wrappedValue) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What happened with \(person.firstName)?")
                .font(.composerTitle).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            NoteField(text: text, placeholder: "Coffee, wants the term sheet. Follow up in 2 weeks",
                      isFocused: $focus, label: "What happened with \(person.firstName)?",
                      undoKey: person.id, ignoredRange: ignoredRange)
            HStack(alignment: .top, spacing: 16) {
                FollowUpHint(text: text.wrappedValue,
                             notice: savedMessage.flatMap { savedEntry == nil ? nil : $0 },
                             ignoredRange: $ignoredRange)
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
        .onAppear { window.dropDrafts(notIn: model.library.people) }
        .onChange(of: person.id) { _, _ in
            ignoredRange = nil
            savedEntry = nil
            savedMessage = nil
        }
        .onChange(of: model.library.people) { _, people in
            window.dropDrafts(notIn: people)
        }
        .onChange(of: model.library.person(person.id)?.history.map(\.id)) { _, ids in
            if let savedEntry, ids?.contains(savedEntry) != true {
                self.savedEntry = nil
                savedMessage = nil
            }
        }
        .onExitCommand { focus = false }
    }

    private func save() {
        let value = text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isReadOnly, !value.isEmpty else { return }
        model.log(value, for: person.id, ignoreFollowUp: range == ignoredRange && range != nil)
        window.noteDrafts[person.id] = nil
        ignoredRange = nil
        focus = false
        savedEntry = model.library.person(person.id)?.history.first?.id
        savedMessage = model.notice?.text
        onSave()
    }
}
