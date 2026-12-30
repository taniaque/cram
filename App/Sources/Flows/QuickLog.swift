import Accessibility
import CramCore
import SwiftUI

struct QuickLog: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @Environment(\.dismiss) private var dismiss

    @State private var matches: [Person] = []
    @State private var highlighted = 0
    @State private var savedMessage: String?
    @State private var saving = false
    @State private var revision = 0
    @State private var ignoredRange: NSRange?
    @State private var noteFocused = false
    @FocusState private var focused: Field?

    private enum Field: Hashable { case person }

    init() {}

    private var selected: Person? {
        guard let person = window.quickLogDraft.person,
              window.quickLogDraft.personText == person.name else { return nil }
        return person
    }
    private var showMatches: Bool { selected == nil && !trimmedQuery.isEmpty }
    private var trimmedQuery: String { window.quickLogDraft.personText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var noteEmpty: Bool { window.quickLogDraft.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var followUpRange: NSRange? {
        FollowUpParser.parse(window.quickLogDraft.note, today: model.today)
            .map { NSRange($0.range, in: window.quickLogDraft.note) }
    }
    /// "Amina: coffee" in the person field means the name "Amina" and a note "coffee".
    private var splitQuery: (name: String, note: String)? {
        guard window.quickLogDraft.note.isEmpty,
              let colon = window.quickLogDraft.personText.firstIndex(of: ":") else { return nil }
        let name = String(window.quickLogDraft.personText[..<colon])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let body = String(window.quickLogDraft.personText[window.quickLogDraft.personText.index(after: colon)...])
            .replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (name, body)
    }
    private var nameQuery: String { splitQuery?.name ?? trimmedQuery }
    private var personText: Binding<String> {
        Binding(get: { window.quickLogDraft.personText }, set: {
            window.quickLogDraft.personText = $0
            revision += 1
            refreshMatches()
            parseStartingText()
        })
    }
    private var noteText: Binding<String> {
        Binding(get: { window.quickLogDraft.note }, set: {
            guard $0 != window.quickLogDraft.note else { return }
            window.quickLogDraft.note = $0
            revision += 1
            ignoredRange = nil
            savedMessage = nil
        })
    }

    var body: some View {
        @Bindable var window = window
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.ink)
                Spacer()
                Text("Log a note").font(.composerTitle)
                Spacer()
                Button("Save") { save() }
                    .buttonStyle(DoneButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(selected == nil || noteEmpty || saving)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Person").font(.small).foregroundStyle(Palette.secondary)
                        TextField("Who did you meet?", text: personText)
                            .textFieldStyle(.plain)
                            .frame(maxWidth: .infinity)
                            .font(.bodyText)
                            .foregroundStyle(Palette.ink)
                            .focused($focused, equals: .person)
                            .autocorrectionDisabled()
                            .submitLabel(.next)
                            .accessibilityLabel("Person")
                            .onSubmit(chooseFirst)
                            .onKeyPress(.upArrow) {
                                moveHighlight(-1)
                                return .handled
                            }
                            .onKeyPress(.downArrow) {
                                moveHighlight(1)
                                return .handled
                            }
                            .padding(.bottom, 5)
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(focused == .person ? Palette.action : Palette.line).frame(height: 1)
                            }
                        if showMatches { matchList }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Note").font(.small).foregroundStyle(Palette.secondary)
                        NoteField(text: noteText, placeholder: "What happened?", isFocused: $noteFocused,
                                  ignoredRange: ignoredRange)
                            .frame(minHeight: 140)
                        FollowUpHint(text: window.quickLogDraft.note, notice: nil, ignoredRange: $ignoredRange)
                    }
                    if let savedMessage {
                        Text(savedMessage)
                            .font(.bodyText)
                            .foregroundStyle(Palette.doneText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if window.quickLogDraft.personText.isEmpty && window.quickLogDraft.note.isEmpty {
                        Text("Tip: start with a name, like “Amina: coffee, follow up in 2 weeks”.")
                            .font(.small)
                            .foregroundStyle(Palette.secondary)
                    }
                }
                .padding(24)
            }
            .scrollIndicators(.visible)
        }
        .frame(width: 520)
        .frame(minHeight: 420, maxHeight: 540)
        .background(Palette.background)
        .onAppear {
            window.dropDrafts(notIn: model.library.people)
            refreshMatches()
            parseStartingText()
            focused = .person
            DispatchQueue.main.async { noteFocused = true }
        }
        .onChange(of: model.library.people) { _, _ in refreshMatches() }
        .onChange(of: followUpRange) { _, new in
            if ignoredRange != nil, ignoredRange != new { ignoredRange = nil }
        }
        .onExitCommand { dismiss() }
    }

    private var matchList: some View {
        VStack(alignment: .leading, spacing: 0) {
            if matches.isEmpty {
                Button("Add \(nameQuery)") { addPerson() }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.action)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
                    .accessibilityAddTraits(.isSelected)
                    .overlay(alignment: .trailing) {
                        Image(systemName: "return")
                            .font(.tiny)
                            .foregroundStyle(Palette.action)
                            .accessibilityHidden(true)
                    }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(matches.enumerated()), id: \.element.id) { index, person in
                            Button { choose(person) } label: {
                                HStack(spacing: 8) {
                                    Text(person.name).font(.bodyText).lineLimit(1)
                                    if !person.organisation.isEmpty {
                                        Text(person.organisation).font(.small).foregroundStyle(Palette.secondary).lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                    if index == highlighted {
                                        Image(systemName: "return")
                                            .font(.tiny)
                                            .foregroundStyle(Palette.action)
                                            .accessibilityHidden(true)
                                    }
                                }
                                .foregroundStyle(index == highlighted ? Palette.action : Palette.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 7)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(index == highlighted ? .isSelected : [])
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
        }
        .overlay(alignment: .top) { Divider() }
    }

    private func refreshMatches() {
        let query = nameQuery
        let people = model.list.sections(.everyone, search: query).flatMap(\.people)
        let folded = query.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
        func rank(_ person: Person) -> Int {
            let name = person.name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
            if name == folded { return 0 }
            if name.hasPrefix(folded) { return 1 }
            return 2
        }
        matches = people.enumerated().sorted {
            let left = rank($0.element)
            let right = rank($1.element)
            return left == right ? $0.offset < $1.offset : left < right
        }.prefix(8).map(\.element)
        highlighted = 0
    }

    private func parseStartingText() {
        guard selected == nil, let split = splitQuery,
              let person = QuickNotePerson.match(for: split.name, in: model.library.people) else { return }
        choose(person)
    }

    private func chooseFirst() {
        if let person = matches.dropFirst(highlighted).first { choose(person) }
        else if matches.isEmpty { addPerson() }
    }

    private func choose(_ person: Person) {
        let split = splitQuery
        window.quickLogDraft.person = person
        if let split { window.quickLogDraft.note = split.note }
        window.quickLogDraft.personText = person.name
        noteFocused = true
    }

    private func moveHighlight(_ amount: Int) {
        highlighted = max(0, min(max(0, matches.count - 1), highlighted + amount))
    }

    private func addPerson() {
        guard !nameQuery.isEmpty else { return }
        let split = splitQuery
        // Saved together with the note, so cancelling leaves no bare person behind.
        let person = Person(name: nameQuery)
        window.quickLogDraft.person = person
        if let split { window.quickLogDraft.note = split.note }
        window.quickLogDraft.personText = person.name
        noteFocused = true
    }

    private func save() {
        guard !saving, !model.isReadOnly, let selected, !noteEmpty else { return }
        saving = true
        savedMessage = nil
        let before = Set(model.library.person(selected.id)?.history.map(\.id) ?? [])
        if model.library.person(selected.id) == nil {
            // The person and their first note are one change, so one undo takes both back.
            model.undoManager?.beginUndoGrouping()
            model.save(selected)
            model.log(window.quickLogDraft.note, for: selected.id, ignoreFollowUp: followUpRange == ignoredRange && followUpRange != nil)
            model.undoManager?.endUndoGrouping()
        } else {
            model.log(window.quickLogDraft.note, for: selected.id, ignoreFollowUp: followUpRange == ignoredRange && followUpRange != nil)
        }
        let after = Set(model.library.person(selected.id)?.history.map(\.id) ?? [])
        guard !after.subtracting(before).isEmpty else { saving = false; return }
        var message = "Saved for \(selected.firstName)."
        if let day = model.library.person(selected.id)?.followUp {
            message += " Next follow-up \(DueText.date(day, today: model.today))"
        }
        savedMessage = message
        AccessibilityNotification.Announcement(message).post()
        window.quickLogDraft = WindowState.Draft()
        ignoredRange = nil
        focused = nil
        noteFocused = false
        let savedRevision = revision
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            if revision == savedRevision {
                dismiss()
            } else {
                // Something new was typed; leave it visible and ready to save again.
                saving = false
            }
        }
    }
}
