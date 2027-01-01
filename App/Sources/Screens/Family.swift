import Accessibility
import AlliesCore
import SwiftUI

/// What the family editor holds while its popover is open.
struct FamilyDraft: Equatable {
    var name: String
    var linkedID: Person.ID?
    var relation: FamilyRelation
    var day: String
    var month: Int
    var year: String
    var note: String

    init(entry: FamilyEntry?, page: Person) {
        // The line shows a linked contact's own birthday. The fields hold what is stored for the
        // member, so it never lands on somebody else once the link is dropped.
        let member = Self.stored(entry, on: page)
        name = entry?.name ?? ""
        linkedID = entry?.person?.id
        relation = entry?.relation ?? .child
        day = member?.birthday.map { String($0.day) } ?? ""
        month = member?.birthday?.month ?? 0
        year = member?.birthday?.year.map { String($0) } ?? ""
        note = member?.note ?? ""
    }

    private static func stored(_ entry: FamilyEntry?, on page: Person) -> FamilyMember? {
        guard let entry else { return nil }
        return (entry.through ?? page).family.first { $0.id == entry.id }
    }
}

/// The "Family" row in "Before you meet": one line per member of the person's family, and the
/// quiet "Add family" that opens the editor. No box, no tint; it sits in the same grid as the
/// other rows.
struct FamilyRow: View {
    @Environment(AppModel.self) private var model
    let person: Person
    @State private var adding = false
    @State private var editing: FamilyEntry?
    @State private var draft: FamilyDraft
    @State private var opened: FamilyDraft
    @State private var impossibleDate = false

    init(person: Person) {
        self.person = person
        let initial = FamilyDraft(entry: nil, page: person)
        _draft = State(initialValue: initial)
        _opened = State(initialValue: initial)
    }

    var body: some View {
        let entries = model.family.entries(for: person.id)
        VStack(alignment: .leading, spacing: 8) {
            if entries.isEmpty {
                EditableText(value: "Add family", empty: true) { beginAdd() }
                    .popover(isPresented: addingBinding) { editor(for: nil) }
            } else {
                ForEach(entries) { entry in
                    line(entry)
                        .popover(isPresented: editingBinding(for: entry)) { editor(for: entry) }
                }
                Button("Add family") { beginAdd() }
                    .buttonStyle(.plain)
                    .font(.small)
                    .foregroundStyle(Palette.action)
                    .popover(isPresented: addingBinding) { editor(for: nil) }
            }
        }
        .onDisappear(perform: leave)
        .onReceive(NotificationCenter.default.publisher(for: .alliesWillQuit)) { _ in leave() }
    }

    private func line(_ entry: FamilyEntry) -> some View {
        Button { tap(entry) } label: {
            VStack(alignment: .leading, spacing: 2) {
                (Text(entry.name).foregroundStyle(entry.person == nil ? Palette.ink : Palette.action)
                    + Text(", \(FamilyText.details(entry, today: model.today))").foregroundStyle(Palette.secondary))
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
        // Read-only still opens a contact's page; only the editor stays shut.
        if let linked = entry.person {
            model.open(linked.id)
            return
        }
        guard !model.isReadOnly else { return }
        if entry.owner != person.id, let owner = model.library.person(entry.owner) {
            // Kept on another person's record, so that is the page to open.
            model.open(owner.id)
        } else {
            edit(entry)
        }
    }

    private func beginAdd() {
        leave()
        guard !model.isReadOnly else { return }
        // leave() may just have saved, so the page is read again.
        guard let page = model.library.person(person.id) else { return }
        let new = FamilyDraft(entry: nil, page: page)
        draft = new
        opened = new
        impossibleDate = false
        editing = nil
        adding = true
    }

    private func edit(_ entry: FamilyEntry) {
        leave()
        guard !model.isReadOnly else { return }
        // leave() may just have saved, so the page and the line are read again.
        guard let page = model.library.person(person.id),
              let current = model.family.entries(for: page.id).first(where: { $0.id == entry.id })
        else { return }
        let new = FamilyDraft(entry: current, page: page)
        draft = new
        opened = new
        impossibleDate = false
        adding = false
        editing = current
    }

    private func remove(_ entry: FamilyEntry) {
        guard !model.isReadOnly else { return }
        model.removeFamilyMember(entry.member.id, owner: entry.owner)
        if editing?.id == entry.id { editing = nil }
    }

    /// SwiftUI sets these to false when a click beside the popover closes it. Its content hears of
    /// that too late on macOS 26, so the row holds what is typed and saves it.
    private var addingBinding: Binding<Bool> {
        Binding(get: { adding }, set: { if !$0 && adding { leave() } })
    }

    private func editingBinding(for entry: FamilyEntry) -> Binding<Bool> {
        Binding(
            get: { editing?.id == entry.id },
            set: { if !$0 && editing?.id == entry.id { leave() } }
        )
    }

    private func editor(for entry: FamilyEntry?) -> some View {
        FamilyEditor(
            page: person, entry: entry, draft: $draft, impossibleDate: $impossibleDate,
            onSave: save, onRemove: remove, onCancel: close
        )
    }

    /// False when something typed is missing or cannot be, or nothing can be saved. With
    /// `keepBirthday`, a birthday that is half filled in or cannot be keeps the stored one, so
    /// leaving the popover still saves the name, the relation and the note.
    private func store(entry: FamilyEntry?, keepBirthday: Bool = false) -> Bool {
        if let entry, entry.owner != person.id && entry.through == nil {
            // Only the relation changes, stored the other way round in the owner's record.
            guard var record = model.library.person(entry.owner) else { return true }
            if let index = record.family.firstIndex(where: { $0.id == entry.id }) {
                record.family[index].relation = draft.relation.inverse
            }
            return model.save(record)
        }
        let cleanName = draft.name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !cleanName.isEmpty else { return false }
        let typed = BirthdayField.read(day: draft.day, month: draft.month, year: draft.year, today: model.today)
        // Half a date in the hidden fields of a linked contact must not stop the button.
        guard typed.exists || draft.linkedID != nil || keepBirthday else {
            impossibleDate = true
            return false
        }
        // The link to a deleted contact stays, because undo can bring them back.
        let deletedLink = cleanName == entry?.name ? entry?.member.personID : nil
        guard var record = model.library.person(entry?.owner ?? person.id) else { return true }
        let stored = record.family.first { $0.id == entry?.id }
        let updated = FamilyMember(
            id: entry?.member.id ?? UUID(), relation: draft.relation, personID: draft.linkedID ?? deletedLink,
            name: cleanName,
            birthday: typed.exists ? typed.birthday : stored?.birthday,
            note: draft.note.replacingOccurrences(of: "\r\n", with: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        )
        if let entry, let index = record.family.firstIndex(where: { $0.id == entry.id }) {
            record.family[index] = updated
        } else {
            record.family.append(updated)
        }
        return model.save(record)
    }

    /// Once the editor has closed, a late Return must not save again.
    private func save() {
        guard adding || editing != nil, store(entry: editing) else { return }
        close()
    }

    /// A click beside the popover, or quitting, keeps what was typed, as leaving a field does
    /// elsewhere. Escape, Save and Remove have closed it before.
    private func leave() {
        guard adding || editing != nil else { return }
        if draft != opened { _ = store(entry: editing, keepBirthday: true) }
        close()
    }

    private func remove() {
        guard adding || editing != nil else { return }
        let entry = editing
        close()
        if let entry { model.removeFamilyMember(entry.member.id, owner: entry.owner) }
    }

    private func close() {
        adding = false
        editing = nil
    }
}

/// The editor for one family member, as a popover from the line.
struct FamilyEditor: View {
    @Environment(AppModel.self) private var model
    /// The person whose page is open; never offered as a contact.
    let page: Person
    /// The line being edited, nil for a new member.
    let entry: FamilyEntry?
    @Binding var draft: FamilyDraft
    @Binding var impossibleDate: Bool
    let onSave: () -> Void
    let onRemove: () -> Void
    let onCancel: () -> Void

    /// True when the record belongs to the other person, as Jonas on Sofie's page.
    private var foreign: Bool {
        guard let entry else { return false }
        return entry.owner != page.id && entry.through == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if foreign, let entry {
                Text(entry.name).font(.bodyText).foregroundStyle(Palette.ink)
            } else {
                PersonNameField(
                    name: $draft.name, linkedID: $draft.linkedID,
                    excluded: onPage, onSubmit: onSave, onCancel: onCancel
                )
                .onChange(of: draft.name) { _, _ in impossibleDate = false }
            }
            relationMenu
            if draft.linkedID == nil {
                BirthdayField(day: $draft.day, month: $draft.month, year: $draft.year, onSubmit: onSave)
                    .onChange(of: draft.day) { _, _ in impossibleDate = false }
                    .onChange(of: draft.month) { _, _ in impossibleDate = false }
                    .onChange(of: draft.year) { _, _ in impossibleDate = false }
                if impossibleDate {
                    BirthdayHint(day: draft.day, month: draft.month, year: draft.year)
                }
                FlowField(
                    "Note", text: $draft.note,
                    placeholder: "Starts school in September", onSubmit: onSave
                )
            }
            HStack {
                if entry != nil {
                    Button("Remove", role: .destructive, action: onRemove)
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.problem)
                }
                Spacer()
                Button("Save", action: onSave)
                    .buttonStyle(ActionButtonStyle(height: 32))
                    .disabled(draft.name.split(whereSeparator: \.isWhitespace).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 300)
        .popoverSurface()
        .onEscapeInPopover(perform: onCancel)
    }

    /// Everyone already on the page, on either side of a link, except the member being edited.
    private var onPage: Set<Person.ID> {
        Set([page.id] + model.family.entries(for: page.id).filter { $0.id != entry?.id }.compactMap(\.person?.id))
    }

    private var relationMenu: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Relation").font(.small).foregroundStyle(Palette.secondary)
            Menu {
                Picker("Relation", selection: $draft.relation) {
                    ForEach(FamilyRelation.allCases, id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                HStack(spacing: 8) {
                    Text(draft.relation.title)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(.tiny).accessibilityHidden(true)
                }
                .font(.bodyText)
                .padding(.vertical, 6)
                .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
                .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel("Relation, \(draft.relation.title)")
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A name, with the people in Allies it fits below it. Up and Down walk through them and Return
/// takes one; without one Return submits.
struct PersonNameField: View {
    @Environment(AppModel.self) private var model
    @Binding var name: String
    /// The person the name stands for. Any other name than theirs drops the link.
    @Binding var linkedID: Person.ID?
    /// Never offered.
    let excluded: Set<Person.ID>
    let onSubmit: () -> Void
    let onCancel: () -> Void

    @State private var highlighted = -1
    @FocusState private var focused: Bool

    var body: some View {
        let suggestions = suggestions
        FlowField("Name", text: $name, placeholder: "Name") {
            if suggestions.indices.contains(highlighted) { choose(suggestions[highlighted]) } else { onSubmit() }
        }
        .focused($focused)
        .onAppear { focused = true }
        .onChange(of: name) { _, _ in
            highlighted = -1
            if let linkedID, model.library.person(linkedID)?.name != name { self.linkedID = nil }
        }
        .onKeyPress(.downArrow) {
            if !suggestions.isEmpty { highlighted = min(highlighted + 1, suggestions.count - 1) }
            return .handled
        }
        .onKeyPress(.upArrow) {
            highlighted = max(highlighted - 1, -1)
            return .handled
        }
        .onKeyPress(.escape) {
            onCancel()
            return .handled
        }
        if !suggestions.isEmpty {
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
    }

    /// Up to 4 people whose name begins with the typed words.
    private var suggestions: [Person] {
        let words = folded(name).split(whereSeparator: \.isWhitespace)
        guard focused, linkedID == nil, !words.isEmpty else { return [] }
        return Array(model.library.people.lazy.filter { candidate in
            guard !excluded.contains(candidate.id) else { return false }
            let nameWords = folded(candidate.name).split { !$0.isLetter && !$0.isNumber }
            return nameWords.count >= words.count && zip(words, nameWords).allSatisfy { $1.hasPrefix($0) }
        }.prefix(4))
    }

    private func choose(_ candidate: Person) {
        name = candidate.name
        linkedID = candidate.id
        highlighted = -1
    }

    private func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .lowercased()
    }
}

/// The three small fields for a birthday: day, month menu and year. Empty means unknown. Used by the
/// family editor and the person editor.
struct BirthdayField: View {
    /// What the fields say. `exists` is false for half a date and for a day that never comes.
    static func read(
        day: String, month: Int, year: String, today: CalendarDay
    ) -> (birthday: Birthday?, exists: Bool) {
        let day = day.trimmingCharacters(in: .whitespacesAndNewlines)
        let typed = Self.readYear(year, today: today)
        if day.isEmpty, month == 0, typed.number == nil, typed.counts { return (nil, true) }
        guard typed.counts, let day = Int(day),
              let birthday = Birthday(day: day, month: month, year: typed.number) else { return (nil, false) }
        return (birthday, true)
    }

    /// The year, nil when none was written. "25" is not a year.
    static func readYear(_ text: String, today: CalendarDay) -> (number: Int?, counts: Bool) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let number = Int(text)
        return (number, number.map { (1850...(today.year + 1)).contains($0) } ?? text.isEmpty)
    }

    @Binding var day: String
    @Binding var month: Int
    @Binding var year: String
    let onSubmit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Birthday").font(.small).foregroundStyle(Palette.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                smallField("Day", text: $day, placeholder: "Day")
                monthMenu
                smallField("Year", text: $year, placeholder: "Year")
                Spacer(minLength: 0)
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
            .onSubmit { onSubmit() }
    }

    private var monthMenu: some View {
        Menu {
            Picker("Month", selection: $month) {
                Text("Month").tag(0)
                ForEach(Array(Self.monthNames.enumerated()), id: \.offset) { index, name in
                    Text(name).tag(index + 1)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 8) {
                Text(month == 0 ? "Month" : Self.monthNames[month - 1])
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1).truncationMode(.tail)
                Image(systemName: "chevron.up.chevron.down").font(.tiny).accessibilityHidden(true)
            }
            .font(.bodyText)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel("Month, \(month == 0 ? "Month" : Self.monthNames[month - 1])")
    }

    private static let monthNames: [String] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_GB")
        return calendar.monthSymbols
    }()
}

/// What a birthday still needs, or why it cannot be. Half a date is no mistake while it is written,
/// so only a day that never comes is red.
struct BirthdayHint: View {
    @Environment(AppModel.self) private var model
    let day: String
    let month: Int
    let year: String

    var body: some View {
        if !BirthdayField.read(day: day, month: month, year: year, today: model.today).exists {
            Text(words).font(.small).foregroundStyle(words == Self.never ? Palette.problem : Palette.secondary)
                .onChange(of: words, initial: true) { _, words in
                    if words == Self.never { AccessibilityNotification.Announcement(words).post() }
                }
        }
    }

    private var words: String {
        if Int(day.trimmingCharacters(in: .whitespacesAndNewlines)) == nil || month == 0 {
            return "A birthday needs a day and a month."
        }
        return BirthdayField.readYear(year, today: model.today).counts
            ? Self.never : "Write the year in full, or leave it out."
    }

    private static let never = "That day does not exist."
}
