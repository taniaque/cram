import Accessibility
import AlliesCore
import SwiftUI

struct NoteBox: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    let person: Person
    @Binding var focus: Bool
    /// Saving and Escape give the keyboard back to the list.
    var onLeave: () -> Void

    @State private var savedEntry: Interaction.ID?
    @State private var savedMessage: String?

    private var text: Binding<String> {
        Binding(get: { window.noteDrafts[person.id] ?? "" },
                set: { newValue in
                    guard newValue != window.noteDrafts[person.id] ?? "" else { return }
                    window.noteDrafts[person.id] = newValue.isEmpty ? nil : newValue
                    savedEntry = nil
                    savedMessage = nil
                })
    }
    private var ignoredPhrase: Binding<String?> {
        Binding(get: { window.ignoredPhrases[person.id] }, set: { window.ignoredPhrases[person.id] = $0 })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What happened with \(person.firstName)?")
                .font(.composerTitle).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            let introductions = introductions
            NoteField(text: text, placeholder: "Coffee, wants the term sheet. Follow up in 2 weeks",
                      isFocused: $focus, label: "What happened with \(person.firstName)?",
                      undoKey: person.id, ignoredPhrase: ignoredPhrase.wrappedValue,
                      introductions: introductions, onEscape: leave)
            let introducedBy = introducedBy
            HStack(alignment: introductions.isEmpty && introducedBy.isEmpty ? .center : .bottom, spacing: 16) {
                NoteHints(text: text.wrappedValue, person: person, introductions: introductions,
                          introducedBy: introducedBy,
                          notice: savedMessage.flatMap { savedEntry == nil ? nil : $0 },
                          announcesChanges: savedMessage == nil, ignoredPhrase: ignoredPhrase)
                    .frame(maxWidth: .infinity, alignment: .leading)
                action
            }
            // As high as the blue button, so nothing moves when the button changes or goes.
            .frame(minHeight: 38)
        }
        .padding(16)
        .background(Palette.background, in: RoundedRectangle(cornerRadius: Metrics.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: Metrics.cardRadius)
            .strokeBorder(focus ? Palette.action : Palette.line, lineWidth: 1))
        .shadow(color: Palette.ink.opacity(0.08), radius: 12, x: 0, y: 4)
        .onChange(of: person.id) { _, _ in
            savedEntry = nil
            savedMessage = nil
        }
        .onChange(of: model.library.person(person.id)?.history.map(\.id)) { _, ids in
            if let savedEntry, ids?.contains(savedEntry) != true {
                self.savedEntry = nil
                savedMessage = nil
            }
        }
    }

    private var hasText: Bool {
        !text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The quiet choice is offered only while today has no entry yet, so it never notes twice.
    private var showsGotInTouch: Bool {
        model.library.person(person.id)?.history.first?.day != model.today
    }

    @ViewBuilder private var action: some View {
        if hasText {
            Button("Save", action: save)
                .buttonStyle(ActionButtonStyle())
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(model.isReadOnly)
        } else if showsGotInTouch {
            Button("Got in touch", action: gotInTouch)
                .buttonStyle(QuietDoneButtonStyle())
                .disabled(model.isReadOnly)
                .accessibilityLabel("Got in touch with \(person.name)")
                .help("Nothing to write? This notes that you were in touch today.")
        }
    }

    private func gotInTouch() {
        guard !model.isReadOnly else { return }
        model.gotInTouch(person.id)
        leave()
    }

    private var introducedBy: [IntroducedByHint] {
        window.introducedBy(in: text.wrappedValue, on: person, library: model.library)
    }

    private var introductions: [Introduction] {
        window.introductions(in: text.wrappedValue, on: person, library: model.library)
    }

    private func save() {
        let value = text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isReadOnly, !value.isEmpty else { return }
        // Nothing saved means the words stay where they are.
        guard let entry = model.log(
            value, for: person.id, ignoring: ignoredPhrase.wrappedValue,
            introduced: introductions.filter { !$0.ignored }.compactMap(\.person),
            metThrough: introducedBy.filter { !$0.ignored }.map(\.found)
        ) else { return }
        window.noteDrafts[person.id] = nil
        window.ignoredPhrases[person.id] = nil
        window.introductionChoices[person.id] = nil
        savedEntry = entry
        savedMessage = model.notice?.text
        if let notice = model.notice, !notice.showsInWindow {
            AccessibilityNotification.Announcement(notice.text).post()
        }
        leave()
    }

    private func leave() {
        focus = false
        onLeave()
    }
}
