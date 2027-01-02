import Accessibility
import AlliesCore
import SwiftUI

struct PersonEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @Environment(\.dismiss) private var dismiss

    @State private var draft: Person
    private let original: Person?
    @State private var emailRows: [DetailRow]
    @State private var phoneRows: [DetailRow]
    @State private var tagText = ""
    @State private var birthdayDay = ""
    @State private var birthdayMonth = 0
    @State private var birthdayYear = ""
    @State private var knownTags: [String] = []
    @State private var knownNames: [String: [Person]] = [:]
    @State private var showingSuggestions = false
    @State private var showingContacts = false
    @State private var showingNewGroup = false
    @State private var confirmation: Confirmation?
    @State private var showingConfirmation = false
    @FocusState private var focused: Field?

    private struct DetailRow: Identifiable, Equatable {
        let id = UUID()
        var text: String
    }

    private enum Field: Hashable { case name, role, organisation, tags, email(UUID), phone(UUID), linkedIn, caresAbout, promised, followUp }
    private enum Confirmation: Equatable { case discard, showDuplicate, delete }

    init(person: Person?) {
        let draft = person ?? Person(name: "")
        _draft = State(initialValue: draft)
        _emailRows = State(initialValue: draft.emails.map(DetailRow.init))
        _phoneRows = State(initialValue: draft.phones.map(DetailRow.init))
        _birthdayDay = State(initialValue: draft.birthday.map { String($0.day) } ?? "")
        _birthdayMonth = State(initialValue: draft.birthday?.month ?? 0)
        _birthdayYear = State(initialValue: draft.birthday?.year.map { String($0) } ?? "")
        original = person
        isNew = person == nil
    }

    private let isNew: Bool
    private var groups: [PersonGroup] { model.library.groups }

    private var duplicate: Person? {
        guard isNew, let sameName = knownNames[normalised(draft.name)] else { return nil }
        let organisation = normalised(draft.organisation)
        return sameName.first { normalised($0.organisation) == organisation } ?? sameName.first
    }

    private var tagSuggestions: [String] {
        let query = normalised(tagText)
        let existing = Set(draft.tags.map(normalised))
        return knownTags.filter { tag in
            guard !existing.contains(normalised(tag)) else { return false }
            return query.isEmpty || normalised(tag).contains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .top, spacing: 14) {
                        if draft.photo != nil {
                            VStack(alignment: .leading, spacing: 6) {
                                PersonCircle(person: draft, size: 52)
                                Button("Remove photo") { draft.photo = nil }
                                    .buttonStyle(.plain)
                                    .font(.small)
                                    .foregroundStyle(Palette.action)
                            }
                        }
                        FlowField("Name", text: $draft.name, placeholder: "Full name", onSubmit: save)
                            .focused($focused, equals: .name)
                            .submitLabel(.done)
                    }
                    FlowField("Role", text: $draft.role, placeholder: "What they do", onSubmit: save)
                        .focused($focused, equals: .role)
                    FlowField("Organisation", text: $draft.organisation, placeholder: "Where they work", onSubmit: save)
                        .focused($focused, equals: .organisation)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Group").font(.small).foregroundStyle(Palette.secondary)
                        Menu {
                            Picker("Group", selection: $draft.groupID) {
                                Text("No group").tag(PersonGroup.ID?.none)
                                ForEach(groups) { group in
                                    Text(group.name).tag(PersonGroup.ID?.some(group.id))
                                }
                            }
                            .pickerStyle(.inline)
                            .labelsHidden()
                            Divider()
                            Button("New group") { showingNewGroup = true }
                        } label: {
                            HStack(spacing: 8) {
                                if let colour = draftGroupColour {
                                    Circle().fill(colour.dot).frame(width: 10, height: 10).accessibilityHidden(true)
                                }
                                Text(draftGroupName)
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
                        .accessibilityLabel("Group, \(draftGroupName)")
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    tags
                    duplicateNotice

                    BirthdayField(day: $birthdayDay, month: $birthdayMonth, year: $birthdayYear, onSubmit: save)
                    BirthdayHint(day: birthdayDay, month: birthdayMonth, year: birthdayYear)

                    DisclosureGroup("Contact details", isExpanded: $showingContacts) {
                        VStack(alignment: .leading, spacing: 20) {
                            detailRows("Email addresses", noun: "Email", rows: $emailRows, placeholder: "name@example.com", focus: Field.email)
                            detailRows("Phone numbers", noun: "Phone", rows: $phoneRows, placeholder: "+44 20 7946 0000", focus: Field.phone)
                            FlowField("LinkedIn", text: $draft.linkedIn, placeholder: "Profile link", onSubmit: save)
                                .focused($focused, equals: .linkedIn)
                        }
                        .padding(.top, 18)
                    }
                    .font(.bodyText)
                    .foregroundStyle(Palette.ink)

                    FlowEditor("Cares about", text: $draft.caresAbout, placeholder: "What matters to them")
                        .focused($focused, equals: .caresAbout)
                    FlowEditor("You promised", text: $draft.promised, placeholder: "What you said you would do")
                        .focused($focused, equals: .promised)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Next follow-up").font(.small).foregroundStyle(Palette.secondary)
                        if draft.followUp == nil {
                            Button("Set a follow-up") {
                                draft.followUp = model.today.adding(months: 1)
                                focused = .followUp
                            }
                            .buttonStyle(.plain)
                            .font(.bodyText)
                            .foregroundStyle(Palette.action)
                            .accessibilityHint("One month from today, you can change it")
                        } else {
                            HStack {
                                DatePicker("Next follow-up", selection: followUpBinding, displayedComponents: .date)
                                    .datePickerStyle(.field)
                                    .labelsHidden()
                                    .accessibilityLabel("Next follow-up")
                                    .focused($focused, equals: .followUp)
                                Button("Clear") { draft.followUp = nil }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(Palette.secondary)
                            }
                        }
                    }
                    if !isNew {
                        Button("Delete person", role: .destructive) {
                            confirmation = .delete
                            showingConfirmation = true
                        }
                        .buttonStyle(.plain)
                        .font(.bodyText)
                        .foregroundStyle(Palette.problem)
                        .padding(.top, 10)
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 480)
        .frame(maxHeight: 540)
        .background(Palette.background)
        .onAppear {
            let people = model.library.people
            var names: [String: [Person]] = [:]
            for person in people { names[normalised(person.name), default: []].append(person) }
            // Ordered, so the same name always names the same person.
            knownNames = names.mapValues { sameName in
                sameName.sorted {
                    $0.organisation == $1.organisation
                        ? $0.id.uuidString < $1.id.uuidString
                        : $0.organisation.localizedStandardCompare($1.organisation) == .orderedAscending
                }
            }
            knownTags = Set(people.flatMap(\.tags).map(cleaned)).filter { !$0.isEmpty }
                .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            showingContacts = !draft.emails.isEmpty || !draft.phones.isEmpty || !draft.linkedIn.isEmpty
            focused = .name
        }
        .onExitCommand { requestCancel() }
        .onChange(of: duplicateWords) { _, words in
            if let words { AccessibilityNotification.Announcement(words).post() }
        }
        .confirmationDialog(confirmationTitle, isPresented: $showingConfirmation, titleVisibility: .visible) {
            if confirmation != .delete {
                Button("Discard changes", role: .destructive) {
                    if confirmation == .showDuplicate { showDuplicate() } else { dismiss() }
                }
                Button("Keep editing", role: .cancel) {}
            } else if confirmation == .delete {
                Button("Delete", role: .destructive) {
                    model.delete(person: draft.id)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            }
        } message: {
            if confirmation == .delete {
                Text("Their notes and history go too. You can undo this until you quit.")
            } else {
                Text("Your changes have not been saved.")
            }
        }
        .sheet(isPresented: $showingNewGroup) { GroupEditor(group: nil) { draft.groupID = $0 } }
    }

    private var header: some View {
        SheetHeader(title: isNew ? "New person" : "Edit person",
                    canSave: !sanitisedName.isEmpty && typedBirthday.exists,
                    cancel: requestCancel, save: save)
    }

    private var tags: some View {
        VStack(alignment: .leading, spacing: 10) {
            FlowField("Tags", text: $tagText, placeholder: "Add a tag", onSubmit: { addTag() })
                .focused($focused, equals: .tags)
            if !draft.tags.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(Array(draft.tags.enumerated()), id: \.offset) { _, tag in
                        HStack(spacing: 5) {
                            Text(tag).font(.small).lineLimit(1).truncationMode(.tail)
                            Button { removeTag(tag) } label: {
                                Image(systemName: "xmark").font(.system(size: Metrics.circleSmall * 0.25, weight: .semibold))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(tag)")
                        }
                        .foregroundStyle(Palette.ink)
                    }
                }
            }
            if showingSuggestions && focused == .tags && !tagSuggestions.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(tagSuggestions.prefix(5), id: \.self) { tag in
                        Button(tag) { addTag(tag) }
                            .buttonStyle(.plain)
                            .foregroundStyle(Palette.ink)
                            .frame(maxWidth: 400, alignment: .leading)
                            .lineLimit(1).truncationMode(.tail)
                            .padding(.vertical, 7)
                    }
                }
                .font(.bodyText)
                .overlay(alignment: .top) { Divider() }
            }
        }
        .onChange(of: tagText) {
            showingSuggestions = true
            if tagText.contains(",") {
                let parts = tagText.split(separator: ",", omittingEmptySubsequences: false)
                let remainder = String(parts.last ?? "")
                for part in parts.dropLast() { addTag(String(part)) }
                tagText = remainder
            }
        }
    }

    private func detailRows(
        _ title: String, noun: String, rows: Binding<[DetailRow]>, placeholder: String, focus: @escaping (DetailRow.ID) -> Field
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.small).foregroundStyle(Palette.secondary)
            ForEach(Array(rows.wrappedValue.enumerated()), id: \.element.id) { index, row in
                let position = "\(noun) \(index + 1) of \(rows.wrappedValue.count)"
                let label = row.text.isEmpty ? position : "\(position): \(row.text)"
                HStack(spacing: 8) {
                    FlowField("", text: Binding(
                        get: { rows.wrappedValue.first { $0.id == row.id }?.text ?? "" },
                        set: { text in
                            guard let at = rows.wrappedValue.firstIndex(where: { $0.id == row.id }) else { return }
                            rows.wrappedValue[at].text = text
                        }
                    ), placeholder: placeholder, label: label, onSubmit: save)
                        .focused($focused, equals: focus(row.id))
                    Button { rows.wrappedValue.removeAll { $0.id == row.id } } label: {
                        Image(systemName: "minus.circle").accessibilityHidden(true)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.secondary)
                    .accessibilityLabel("Remove \(noun.lowercased()) \(index + 1)")
                }
            }
            Button {
                let row = DetailRow(text: "")
                rows.wrappedValue.append(row)
                focused = focus(row.id)
            } label: {
                Text("Add \(noun.lowercased())")
            }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.action)
        }
    }

    private var duplicateWords: String? {
        guard let duplicate else { return nil }
        return duplicate.organisation.isEmpty
            ? "\(duplicate.name) is already in Allies"
            : "\(duplicate.name) at \(duplicate.organisation) is already in Allies"
    }

    private var duplicateNotice: some View {
        Group {
            if let words = duplicateWords {
                VStack(alignment: .leading, spacing: 6) {
                    Text(words)
                        .font(.small)
                        .foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Show") {
                        if hasDetailsBesidesName { requestShowDuplicate() } else { showDuplicate() }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.action)
                }
            }
        }
    }

    private var draftGroupColour: GroupColour? { draft.groupID.flatMap { id in groups.first { $0.id == id }?.colour } }

    private var draftGroupName: String {
        model.library.group(draft.groupID)?.name ?? "No group"
    }

    private func showDuplicate() {
        guard let duplicate else { return }
        model.filter = .everyone
        model.search = ""
        dismiss()
        Task { @MainActor in model.selection = duplicate.id }
    }

    private var sanitisedName: String {
        draft.name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private var followUpBinding: Binding<Date> {
        Binding {
            (draft.followUp ?? model.today).date(hour: 12)
        } set: { date in
            draft.followUp = CalendarDay(date)
        }
    }

    private var typedBirthday: (birthday: Birthday?, exists: Bool) {
        BirthdayField.read(day: birthdayDay, month: birthdayMonth, year: birthdayYear, today: model.today)
    }

    private var birthdayChanged: Bool {
        !typedBirthday.exists || typedBirthday.birthday != original?.birthday
    }

    private func save() {
        guard !sanitisedName.isEmpty, typedBirthday.exists else { return }
        draft.name = sanitisedName
        draft.birthday = typedBirthday.birthday
        draft.role = cleaned(draft.role)
        draft.organisation = cleaned(draft.organisation)
        draft.linkedIn = cleaned(draft.linkedIn)
        draft.caresAbout = cleaned(draft.caresAbout)
        draft.promised = cleaned(draft.promised)
        draft.emails = cleanValues(emailRows.map(\.text))
        draft.phones = cleanValues(phoneRows.map(\.text))
        draft.tags = cleanedTags(draft.tags)
        addTag()
        // Only what this sheet edits, so a note saved meanwhile stays.
        var record = isNew ? draft : model.library.person(draft.id) ?? draft
        record.name = draft.name
        record.role = draft.role
        record.organisation = draft.organisation
        record.emails = draft.emails
        record.phones = draft.phones
        record.linkedIn = draft.linkedIn
        record.birthday = draft.birthday
        record.photo = draft.photo
        record.groupID = draft.groupID
        record.tags = draft.tags
        // A follow-up a quick note or an assistant set meanwhile stays, unless this sheet changed it.
        if isNew || draft.followUp != original?.followUp { record.followUp = draft.followUp }
        record.caresAbout = draft.caresAbout
        record.promised = draft.promised
        guard model.save(record) else { return }
        if isNew {
            // A search shows its results, not the library view the new person must appear in.
            window.forgetSearch()
            model.search = ""
            if !model.list.sections(model.filter, search: model.search).contains(where: { section in
                section.people.contains { $0.id == draft.id }
            }) {
                model.filter = .everyone
            }
            dismiss()
            Task { @MainActor in model.selection = draft.id }
        } else {
            dismiss()
        }
    }

    private func addTag(_ value: String? = nil) {
        let tag = cleaned(value ?? tagText)
        tagText = ""
        showingSuggestions = false
        guard !tag.isEmpty else { return }
        let key = normalised(tag)
        guard !draft.tags.contains(where: { normalised($0) == key }) else { return }
        if let existing = knownTags.first(where: { normalised($0) == key }) {
            draft.tags.append(existing)
        } else {
            draft.tags.append(tag)
        }
    }

    private func cleanedTags(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        return tags.map(cleaned).filter { tag in
            guard !tag.isEmpty else { return false }
            return seen.insert(normalised(tag)).inserted
        }
    }

    private func removeTag(_ tag: String) { draft.tags.removeAll { $0 == tag } }

    private func cleanValues(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.map(cleaned).filter { value in
            guard !value.isEmpty else { return false }
            return seen.insert(value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)).inserted
        }
    }

    private func cleaned(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func requestCancel() {
        if hasChanges {
            confirmation = .discard
            showingConfirmation = true
        } else {
            dismiss()
        }
    }

    private func requestShowDuplicate() {
        confirmation = .showDuplicate
        showingConfirmation = true
    }

    private var confirmationTitle: String {
        confirmation == .delete ? "Delete \(draft.name)?" : "Discard your changes?"
    }

    private var hasDetailsBesidesName: Bool {
        !draft.role.isEmpty || !draft.organisation.isEmpty
            || !tagText.isEmpty || !draft.tags.isEmpty || !draft.linkedIn.isEmpty
            || !draft.caresAbout.isEmpty || !draft.promised.isEmpty || draft.groupID != nil
            || draft.followUp != nil || birthdayChanged || emailRows.contains { !$0.text.isEmpty }
            || phoneRows.contains { !$0.text.isEmpty }
    }

    private var hasChanges: Bool {
        guard let original else {
            return !draft.name.isEmpty || hasDetailsBesidesName
        }
        return draft.name != original.name || draft.role != original.role
            || draft.organisation != original.organisation || draft.linkedIn != original.linkedIn
            || draft.caresAbout != original.caresAbout || draft.promised != original.promised
            || birthdayChanged
            || draft.tags != original.tags || emailRows.map(\.text) != original.emails
            || phoneRows.map(\.text) != original.phones || draft.groupID != original.groupID
            || draft.followUp != original.followUp || draft.photo != original.photo || !tagText.isEmpty
    }
}

private func normalised(_ text: String) -> String {
    text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        .split(whereSeparator: \.isWhitespace).joined(separator: " ")
}
