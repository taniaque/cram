import CramCore
import SwiftUI

/// The "Family" row in "Before you meet": one line per member of the person's family, and the
/// quiet "Add family" that opens the editor. No box, no tint; it sits in the same grid as the
/// other rows.
struct FamilyRow: View {
    @Environment(AppModel.self) private var model
    let person: Person
    /// Built once per change of the library, not for every line or keystroke.
    @State private var entries: [FamilyEntry] = []
    @State private var adding = false
    @State private var editing: FamilyEntry?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if entries.isEmpty {
                EditableText(value: "Add family", empty: true) { beginAdd() }
                    .popover(isPresented: $adding) { editor(for: nil) }
            } else {
                ForEach(entries) { entry in
                    line(entry)
                        .popover(isPresented: editingBinding(for: entry)) { editor(for: entry) }
                }
                Button("Add family") { beginAdd() }
                    .buttonStyle(.plain)
                    .font(.small)
                    .foregroundStyle(Palette.action)
                    .popover(isPresented: $adding) { editor(for: nil) }
            }
        }
        .onAppear { rebuild() }
        .onChange(of: model.library) { _, _ in rebuild() }
        .onChange(of: person.id) { _, _ in rebuild() }
    }

    private func line(_ entry: FamilyEntry) -> some View {
        Button { tap(entry) } label: {
            VStack(alignment: .leading, spacing: 2) {
                (Text(entry.name).foregroundStyle(entry.person == nil ? Palette.ink : Palette.action)
                    + Text(" \(FamilyText.details(entry, today: model.today))").foregroundStyle(Palette.secondary))
                .font(.bodyText)
                .fixedSize(horizontal: false, vertical: true)
                if !entry.member.note.isEmpty {
                    Text(entry.member.note).font(.small).foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Edit") { edit(entry) }
            Button("Remove from family", role: .destructive) { remove(entry) }
        }
        .accessibilityActions {
            Button("Edit") { edit(entry) }
            Button("Remove from family", role: .destructive) { remove(entry) }
        }
        // One element for VoiceOver: name, details and note together; a contact reads as a link.
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(entry.person == nil ? [] : .isLink)
    }

    private func tap(_ entry: FamilyEntry) {
        guard !model.isReadOnly else { return }
        if let linked = entry.person {
            open(linked.id)
        } else if entry.owner != person.id, let owner = model.library.person(entry.owner) {
            // Kept on another person's record, so that is the page to open.
            open(owner.id)
        } else {
            edit(entry)
        }
    }

    private func open(_ id: Person.ID) {
        model.selection = id
        let visible = model.list.sections(model.filter, search: model.search)
        if !visible.contains(where: { $0.people.contains { $0.id == id } }) {
            model.filter = .everyone
        }
    }

    private func beginAdd() {
        guard !model.isReadOnly else { return }
        editing = nil
        adding = true
    }

    private func edit(_ entry: FamilyEntry) {
        guard !model.isReadOnly else { return }
        adding = false
        editing = entry
    }

    private func remove(_ entry: FamilyEntry) {
        guard !model.isReadOnly else { return }
        guard var record = model.library.person(entry.owner) else { return }
        record.family.removeAll { $0.id == entry.member.id }
        model.save(record)
        if editing?.id == entry.id { editing = nil }
    }

    private func editingBinding(for entry: FamilyEntry) -> Binding<Bool> {
        Binding(
            get: { editing?.id == entry.id },
            set: { if !$0 && editing?.id == entry.id { editing = nil } }
        )
    }

    private func editor(for entry: FamilyEntry?) -> some View {
        FamilyEditor(page: person, owner: entry?.owner ?? person.id, member: entry?.member) {
            adding = false
            editing = nil
        }
    }

    private func rebuild() {
        entries = FamilyIndex(people: model.library.people).entries(for: person.id)
    }
}

/// The editor for one family member, as a popover from the line.
struct FamilyEditor: View {
    @Environment(AppModel.self) private var model
    /// The person whose page is open; never offered as a contact.
    let page: Person
    /// Whose record holds the member; the change is saved there.
    let owner: Person.ID
    let member: FamilyMember?
    let onClose: () -> Void

    @State private var name: String
    @State private var linkedID: Person.ID?
    @State private var relation: FamilyRelation
    @State private var day = ""
    @State private var month = 0
    @State private var year = ""
    @State private var note: String
    @State private var impossibleDate = false
    @State private var highlighted = 0
    @FocusState private var focused: Bool

    init(page: Person, owner: Person.ID, member: FamilyMember?, onClose: @escaping () -> Void) {
        self.page = page
        self.owner = owner
        self.member = member
        self.onClose = onClose
        _name = State(initialValue: member?.name ?? "")
        _linkedID = State(initialValue: member?.personID)
        _relation = State(initialValue: member?.relation ?? .child)
        _day = State(initialValue: member?.birthday.map { String($0.day) } ?? "")
        _month = State(initialValue: member?.birthday?.month ?? 0)
        _year = State(initialValue: member?.birthday?.year.map { String($0) } ?? "")
        _note = State(initialValue: member?.note ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            nameField
            if showSuggestions {
                suggestionList
            }
            relationPicker
            birthdayFields
            if impossibleDate {
                Text("That day does not exist.").font(.small).foregroundStyle(Palette.late)
            }
            FlowField("Note", text: $note, placeholder: "Starts school in September", onSubmit: save)
            HStack {
                if member != nil {
                    Button("Remove", role: .destructive) { remove() }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.late)
                }
                Spacer()
                Button("Save") { save() }
                    .buttonStyle(ActionButtonStyle(height: 32))
                    .disabled(name.split(whereSeparator: \.isWhitespace).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 300)
        .background(Palette.background)
        .onAppear { focused = true }
        .onExitCommand { onClose() }
    }

    private var nameField: some View {
        FlowField("Name", text: $name, placeholder: "Name")
            .focused($focused)
            .onChange(of: name) { _, _ in
                highlighted = 0
                impossibleDate = false
            }
            .onKeyPress(.downArrow) {
                if !suggestions.isEmpty { highlighted = min(highlighted + 1, suggestions.count - 1) }
                return .handled
            }
            .onKeyPress(.upArrow) {
                highlighted = max(highlighted - 1, 0)
                return .handled
            }
            .onKeyPress(.return) {
                if showSuggestions, suggestions.indices.contains(highlighted) {
                    choose(suggestions[highlighted])
                } else {
                    save()
                }
                return .handled
            }
            .onKeyPress(.escape) {
                onClose()
                return .handled
            }
    }

    /// Up to 4 people in Cram whose name begins with the typed words, minus the page's person
    /// and anyone already listed.
    private var suggestions: [Person] {
        let words = name.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        let listed = Set(model.library.person(page.id)?.family.compactMap(\.personID) ?? [])
        return model.library.people.filter { candidate in
            guard candidate.deleted == nil, candidate.id != page.id, !listed.contains(candidate.id) else { return false }
            let nameWords = folded(candidate.name).split { !$0.isLetter && !$0.isNumber }.map(String.init)
            guard nameWords.count >= words.count else { return false }
            return zip(words, nameWords).allSatisfy { typed, nameWord in nameWord.hasPrefix(folded(typed)) }
        }
        .prefix(4)
        .map { $0 }
    }

    private var showSuggestions: Bool {
        focused && !suggestions.isEmpty
    }

    private var suggestionList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, candidate in
                Button { choose(candidate) } label: {
                    HStack(spacing: 4) {
                        Text(candidate.name).foregroundStyle(Palette.ink)
                        if !candidate.organisation.isEmpty {
                            Text(candidate.organisation).foregroundStyle(Palette.secondary)
                        }
                    }
                    .font(.bodyText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .background {
                        if index == highlighted { RoundedRectangle(cornerRadius: 6).fill(Palette.hover) }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var relationPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Relation").font(.small).foregroundStyle(Palette.secondary)
            Picker("Relation", selection: $relation) {
                ForEach(FamilyRelation.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.menu)
            .font(.bodyText)
            .foregroundStyle(Palette.ink)
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 5)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
        }
    }

    private var birthdayFields: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Birthday").font(.small).foregroundStyle(Palette.secondary)
            HStack(spacing: 10) {
                smallField("Day", text: $day, placeholder: "Day")
                monthMenu
                smallField("Year", text: $year, placeholder: "Year")
            }
            .padding(.bottom, 5)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
        }
    }

    private func smallField(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .font(.bodyText)
            .foregroundStyle(Palette.ink)
            .frame(width: 62)
            .accessibilityLabel(label)
    }

    private var monthMenu: some View {
        Picker("Month", selection: $month) {
            Text("Month").tag(0)
            ForEach(Array(Self.monthNames.enumerated()), id: \.offset) { index, name in
                Text(name).tag(index + 1)
            }
        }
        .pickerStyle(.menu)
        .font(.bodyText)
        .labelsHidden()
    }

    private static let monthNames: [String] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_GB")
        return calendar.monthSymbols
    }()

    private func choose(_ candidate: Person) {
        name = candidate.name
        linkedID = candidate.id
        // A contact has their own page, so the birthday and note disappear.
        day = ""
        month = 0
        year = ""
        note = ""
        highlighted = 0
    }

    private func save() {
        let cleanName = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !cleanName.isEmpty else { return }
        let dayText = day.trimmingCharacters(in: .whitespacesAndNewlines)
        let yearText = year.trimmingCharacters(in: .whitespacesAndNewlines)
        var yearValue: Int?
        if !yearText.isEmpty { yearValue = Int(yearText) }
        var birthday: Birthday?
        if !dayText.isEmpty || month != 0 || !yearText.isEmpty {
            guard let day = Int(dayText), (1...12).contains(month),
                  yearText.isEmpty || yearValue != nil else {
                impossibleDate = true
                return
            }
            birthday = Birthday(day: day, month: month, year: yearValue)
            if birthday == nil {
                impossibleDate = true
                return
            }
        }
        guard var record = model.library.person(owner) else { onClose(); return }
        let updated = FamilyMember(
            id: member?.id ?? UUID(), relation: relation, personID: linkedID, name: cleanName,
            birthday: birthday,
            note: note.replacingOccurrences(of: "\r\n", with: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        )
        if let existing = member, let index = record.family.firstIndex(where: { $0.id == existing.id }) {
            record.family[index] = updated
        } else {
            record.family.append(updated)
        }
        if model.save(record) { onClose() }
    }

    private func remove() {
        guard let member else { onClose(); return }
        guard var record = model.library.person(owner) else { onClose(); return }
        record.family.removeAll { $0.id == member.id }
        if model.save(record) { onClose() }
    }

    private func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .lowercased()
    }
}
