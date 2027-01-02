import Accessibility
import AlliesCore
import SwiftUI

struct QuickLog: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @Environment(\.dismiss) private var dismiss

    @State private var matches: [Person] = []
    @State private var highlighted = 0
    @State private var savedMessage: String?
    @State private var closeTask: Task<Void, Never>?
    @State private var saving = false
    @State private var noteFocused = false
    @FocusState private var focused: Field?
    private let close: (() -> Void)?

    private enum Field: Hashable { case person }

    init(close: (() -> Void)? = nil) { self.close = close }

    private func finish() {
        if let close { close() } else { dismiss() }
    }

    private var selected: Person? { window.quickLogPerson(in: model.library) }
    private var showMatches: Bool { selected == nil && !trimmedQuery.isEmpty }
    private var trimmedQuery: String { window.quickLogDraft.personText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var noteEmpty: Bool { window.quickLogDraft.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var introductions: [Introduction] {
        selected.map { window.introductions(in: window.quickLogDraft.note, on: $0, library: model.library) } ?? []
    }
    private var introducedBy: [IntroducedByHint] {
        selected.map { window.introducedBy(in: window.quickLogDraft.note, on: $0, library: model.library) } ?? []
    }
    /// "Amina: coffee" in the person field means the name "Amina" and a note "coffee".
    private var splitQuery: (name: String, note: String)? {
        guard let colon = window.quickLogDraft.personText.firstIndex(of: ":") else { return nil }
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
        Binding(get: {
            selected?.name ?? window.quickLogDraft.personText
        }, set: {
            guard $0 != selected?.name ?? window.quickLogDraft.personText else { return }
            closeTask?.cancel()
            window.quickLogDraft.personID = nil
            window.quickLogDraft.isNew = false
            window.quickLogDraft.personText = $0
            refreshMatches()
            parseStartingText()
        })
    }
    private var noteText: Binding<String> {
        Binding(get: { window.quickLogDraft.note }, set: {
            guard $0 != window.quickLogDraft.note else { return }
            // Something new after saving keeps the sheet open.
            closeTask?.cancel()
            window.quickLogDraft.note = $0
            savedMessage = nil
        })
    }

    var body: some View {
        @Bindable var window = window
        VStack(spacing: 0) {
            SheetHeader(title: "Log a note", canSave: selected != nil && !noteEmpty && !saving && !model.isReadOnly,
                        cancel: finish, save: save)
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
                        // Somebody new has no page to show before the note is saved.
                        if let selected, model.library.person(selected.id) != nil {
                            HStack {
                                Spacer()
                                Button("Show") { showSelected() }
                                    .buttonStyle(.plain)
                                    .font(.small)
                                    .foregroundStyle(Palette.action)
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Note").font(.small).foregroundStyle(Palette.secondary)
                        NoteField(text: noteText, placeholder: "What happened?", isFocused: $noteFocused,
                                  ignoredPhrase: window.quickLogDraft.ignoredPhrase,
                                  introductions: introductions, onEscape: finish)
                            .frame(minHeight: 140, alignment: .top)
                        NoteHints(text: window.quickLogDraft.note, person: selected, introductions: introductions,
                                  introducedBy: introducedBy,
                                  announcesChanges: !saving, ignoredPhrase: $window.quickLogDraft.ignoredPhrase)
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
        }
        .frame(width: 520)
        .frame(minHeight: 420, maxHeight: 540)
        .background(Palette.background)
        .onAppear {
            refreshMatches()
            if selected == nil { focused = .person } else { noteFocused = true }
        }
        .onChange(of: model.library.people) { _, _ in refreshMatches() }
        .onDisappear { closeTask?.cancel() }
        .onExitCommand { finish() }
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

    /// Opens the chosen person in the main window, as the sheet does, and closes this note. The
    /// words typed so far stay in the draft, so the shortcut brings them back.
    private func showSelected() {
        guard let selected else { return }
        model.search = ""
        model.open(selected.id)
        model.showWindow?()
        finish()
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

    /// Words typed after the colon come before anything already written in the note.
    private func addToNote(_ words: String) {
        window.quickLogDraft.note = [words, window.quickLogDraft.note].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private func chooseFirst() {
        guard selected == nil else {
            noteFocused = true
            focused = nil
            return
        }
        if let person = matches.dropFirst(highlighted).first { choose(person) }
        else if matches.isEmpty { addPerson() }
    }

    private func choose(_ person: Person) {
        let split = splitQuery
        window.quickLogDraft.personID = person.id
        if let split { addToNote(split.note) }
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
        let name = nameQuery
        if let split { addToNote(split.note) }
        window.quickLogDraft.personText = name
        window.quickLogDraft.personID = UUID()
        window.quickLogDraft.isNew = true
        noteFocused = true
    }

    private func save() {
        guard !saving, !model.isReadOnly, let selected, !noteEmpty else { return }
        saving = true
        savedMessage = nil
        let draft = window.quickLogDraft
        let introduced = introductions.filter { !$0.ignored }.compactMap(\.person)
        let metThrough = introducedBy.filter { !$0.ignored }.map(\.found)
        let entry: Interaction.ID?
        if model.library.person(selected.id) == nil {
            // The person and their first note are one change, so one undo takes both back.
            model.undoManager?.beginUndoGrouping()
            model.save(selected)
            entry = model.log(draft.note, for: selected.id, ignoring: draft.ignoredPhrase,
                              introduced: introduced, metThrough: metThrough)
            model.undoManager?.endUndoGrouping()
        } else {
            entry = model.log(draft.note, for: selected.id, ignoring: draft.ignoredPhrase,
                              introduced: introduced, metThrough: metThrough)
        }
        guard entry != nil else { saving = false; return }
        var message = "Saved for \(selected.firstName)\(Change.also(on: introduced.map(\.name)))."
        if let day = model.library.person(selected.id)?.followUp {
            message += " Next follow-up \(DueText.date(day, today: model.today))"
        }
        savedMessage = message
        AccessibilityNotification.Announcement(message).post()
        window.quickLogDraft = WindowState.Draft()
        window.introductionChoices[selected.id] = nil
        focused = nil
        noteFocused = false
        closeTask?.cancel()
        closeTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(900))
            if Task.isCancelled { saving = false } else { finish() }
        }
    }
}
