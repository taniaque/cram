import CramCore
import SwiftUI

struct QuickLog: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var personQuery = ""
    @State private var selectedPerson: Person.ID?
    @State private var note = ""
    @State private var highlighted = 0
    @State private var savedMessage: String?
    @State private var saving = false
    @State private var showingDiscard = false
    @State private var noteFocused = false
    @FocusState private var focused: Field?

    private enum Field: Hashable { case person }

    init() {}

    private var selected: Person? { selectedPerson.flatMap { model.library.person($0) } }
    private var matches: [Person] { matches(for: personQuery) }
    private var showMatches: Bool { selected == nil && !personQuery.trimmingCharacters(in: .whitespaces).isEmpty }
    private var trimmedQuery: String { personQuery.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") { requestCancel() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.ink)
                Spacer()
                Text("Log a note").font(.composerTitle)
                Spacer()
                Button("Save") { save() }
                    .buttonStyle(DoneButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(selected == nil || note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Person").font(.small).foregroundStyle(Palette.secondary)
                        TextField("Who did you meet?", text: $personQuery)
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
                        NoteField(text: $note, placeholder: "What happened?", isFocused: $noteFocused)
                            .frame(minHeight: 140)
                        FollowUpHint(text: note, notice: nil)
                    }
                    if let savedMessage {
                        Text(savedMessage)
                            .font(.bodyText)
                            .foregroundStyle(Palette.done)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel("Saved")
                    }
                    Text("Tip: start with a name, like “Amina: coffee, follow up in 2 weeks”.")
                        .font(.small)
                        .foregroundStyle(Palette.secondary)
                }
                .padding(24)
            }
            .scrollIndicators(.visible)
        }
        .frame(width: 520)
        .frame(minHeight: 420)
        .background(Palette.background)
        .onAppear {
            focused = .person
            parseStartingText()
        }
        .onChange(of: personQuery) {
            parseStartingText()
            if let selectedPerson, personQuery != model.library.person(selectedPerson)?.name {
                self.selectedPerson = nil
            }
            highlighted = 0
        }
        .onExitCommand {
            if savedMessage != nil { dismiss() } else { requestCancel() }
        }
        .confirmationDialog("Discard this note?", isPresented: $showingDiscard, titleVisibility: .visible) {
            Button("Discard note", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("Your note has not been saved.")
        }
    }

    private func requestCancel() {
        if savedMessage != nil { dismiss(); return }
        if !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !trimmedQuery.isEmpty {
            showingDiscard = true
        } else {
            dismiss()
        }
    }

    private var matchList: some View {
        VStack(alignment: .leading, spacing: 0) {
            if matches.isEmpty {
                if !trimmedQuery.isEmpty {
                    Button("Add \(trimmedQuery)") { addPerson() }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.action)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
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

    private func matches(for query: String) -> [Person] {
        let people = model.list.sections(.everyone, search: query).flatMap(\.people)
        let name = query.trimmingCharacters(in: .whitespacesAndNewlines)
        func rank(_ person: Person) -> Int {
            if person.name.localizedCaseInsensitiveCompare(name) == .orderedSame { return 0 }
            if person.name.lowercased().hasPrefix(name.lowercased()) { return 1 }
            return 2
        }
        return people.enumerated().sorted {
            let left = rank($0.element)
            let right = rank($1.element)
            return left == right ? $0.offset < $1.offset : left < right
        }.prefix(8).map(\.element)
    }

    private func parseStartingText() {
        guard note.isEmpty, let colon = personQuery.firstIndex(of: ":") else { return }
        let name = String(personQuery[..<colon]).trimmingCharacters(in: .whitespacesAndNewlines)
        let body = String(personQuery[personQuery.index(after: colon)...])
            .replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let person = matches(for: name).first else { return }
        choose(person)
        note = body
    }

    private func chooseFirst() {
        if let person = matches.dropFirst(highlighted).first { choose(person) }
    }

    private func choose(_ person: Person) {
        selectedPerson = person.id
        personQuery = person.name
        noteFocused = true
    }

    private func moveHighlight(_ amount: Int) {
        guard !matches.isEmpty else { return }
        highlighted = max(0, min(matches.count - 1, highlighted + amount))
    }

    private func addPerson() {
        guard !trimmedQuery.isEmpty else { return }
        let person = Person(name: trimmedQuery)
        model.save(person)
        selectedPerson = person.id
        personQuery = person.name
        noteFocused = true
    }

    private func save() {
        guard !saving, let selected, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        saving = true
        model.log(note, for: selected.id)
        var message = "Saved for \(selected.firstName)."
        if let day = model.library.person(selected.id)?.followUp {
            message += " Next follow-up \(DueText.date(day, today: model.today))"
        }
        savedMessage = message
        focused = nil
        noteFocused = false
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            dismiss()
        }
    }
}
