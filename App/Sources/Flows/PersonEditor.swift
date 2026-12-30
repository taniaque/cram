import CramCore
import SwiftUI

struct PersonEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var draft: Person
    private let original: Person?
    @State private var emailRows: [DetailRow]
    @State private var phoneRows: [DetailRow]
    @State private var tagText = ""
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
    private enum Confirmation: Equatable { case discard, delete }

    init(person: Person?) {
        let draft = person ?? Person(name: "")
        _draft = State(initialValue: draft)
        _emailRows = State(initialValue: draft.emails.map(DetailRow.init))
        _phoneRows = State(initialValue: draft.phones.map(DetailRow.init))
        original = person
        isNew = person == nil
    }

    private let isNew: Bool
    private var groups: [PersonGroup] { model.library.groups }
    private var usedTags: [String] {
        Set(model.library.people.flatMap(\.tags)).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private var duplicate: Person? {
        guard isNew else { return nil }
        let name = normalised(draft.name)
        guard !name.isEmpty else { return nil }
        return model.library.people.first { normalised($0.name) == name }
    }

    private var tagSuggestions: [String] {
        let query = normalised(tagText)
        let existing = Set(draft.tags.map(normalised))
        return usedTags.filter { tag in
            guard !existing.contains(normalised(tag)) else { return false }
            return query.isEmpty || normalised(tag).contains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    FlowField("Name", text: $draft.name, placeholder: "Full name", onSubmit: save)
                        .focused($focused, equals: .name)
                        .submitLabel(.done)
                    FlowField("Role", text: $draft.role, placeholder: "What they do", onSubmit: save)
                        .focused($focused, equals: .role)
                    FlowField("Organisation", text: $draft.organisation, placeholder: "Where they work", onSubmit: save)
                        .focused($focused, equals: .organisation)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Group").font(.small).foregroundStyle(Palette.secondary)
                        Menu {
                            Button("No group") { draft.groupID = nil }
                            ForEach(groups) { group in
                                Button { draft.groupID = group.id } label: {
                                    HStack(spacing: 8) {
                                        Circle().fill(group.colour.dot).frame(width: 10, height: 10)
                                        Text(group.name)
                                        if group.colour == draftGroupColour {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                            Divider()
                            Button("New group") { showingNewGroup = true }
                        } label: {
                            HStack(spacing: 8) {
                                if let colour = draftGroupColour {
                                    Circle().fill(colour.dot).frame(width: 10, height: 10)
                                }
                                Text(model.library.group(draft.groupID)?.name ?? "No group")
                                    .foregroundStyle(Palette.ink)
                                Spacer()
                                Image(systemName: "chevron.up.chevron.down").font(.tiny)
                            }
                            .font(.bodyText)
                            .padding(.vertical, 6)
                            .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
                        }
                        .menuStyle(.button)
                        .buttonStyle(.plain)
                        .menuIndicator(.hidden)
                        .fixedSize()
                    }

                    tags
                    duplicateNotice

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
                        HStack {
                            DatePicker("Next follow-up", selection: followUpBinding, displayedComponents: .date)
                                .datePickerStyle(.field)
                                .labelsHidden()
                                .accessibilityLabel("Next follow-up")
                                .focused($focused, equals: .followUp)
                            if draft.followUp != nil {
                                Button("Clear") { draft.followUp = nil }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(Palette.secondary)
                            }
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.visible)
        }
        .frame(width: 480)
        .frame(maxHeight: 540)
        .background(Palette.background)
        .onAppear {
            showingContacts = !draft.emails.isEmpty || !draft.phones.isEmpty || !draft.linkedIn.isEmpty
            focused = .name
        }
        .onExitCommand { requestCancel() }
        .confirmationDialog(confirmationTitle, isPresented: $showingConfirmation, titleVisibility: .visible) {
            if confirmation == .discard {
                Button("Discard changes", role: .destructive) { dismiss() }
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
        .sheet(isPresented: $showingNewGroup) { GroupEditor(group: nil) }
    }

    private var header: some View {
        HStack {
            Button("Cancel") { requestCancel() }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(.plain)
                .foregroundStyle(Palette.ink)
            Spacer()
            Text(isNew ? "New person" : "Edit person")
                .font(.composerTitle)
                .foregroundStyle(Palette.ink)
            Spacer()
            Button("Save") { save() }
                .buttonStyle(DoneButtonStyle())
                .disabled(sanitisedName.isEmpty)
            if !isNew {
                Button("Delete", role: .destructive) {
                    confirmation = .delete
                    showingConfirmation = true
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.late)
                .padding(.leading, 12)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var tags: some View {
        VStack(alignment: .leading, spacing: 10) {
            FlowField("Tags", text: $tagText, placeholder: "Add a tag", onSubmit: { addTag() })
                .focused($focused, equals: .tags)
            if !draft.tags.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(Array(draft.tags.enumerated()), id: \.offset) { _, tag in
                        HStack(spacing: 5) {
                            Text(tag).font(.small)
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
                            .frame(maxWidth: .infinity, alignment: .leading)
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
                        Image(systemName: "minus.circle")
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

    private var duplicateNotice: some View {
        Group {
            if let duplicate {
                VStack(alignment: .leading, spacing: 6) {
                    Text("You already have an \(duplicate.name)\(duplicate.organisation.isEmpty ? "" : " at \(duplicate.organisation)")")
                        .font(.small)
                        .foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Show") {
                        model.filter = .everyone
                        model.search = ""
                        model.selection = duplicate.id
                        dismiss()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.action)
                }
            }
        }
    }

    private var draftGroupColour: GroupColour? { draft.groupID.flatMap { id in groups.first { $0.id == id }?.colour } }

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

    private func save() {
        guard !sanitisedName.isEmpty else { return }
        draft.name = sanitisedName
        draft.role = cleaned(draft.role)
        draft.organisation = cleaned(draft.organisation)
        draft.linkedIn = cleaned(draft.linkedIn)
        draft.caresAbout = cleaned(draft.caresAbout)
        draft.promised = cleaned(draft.promised)
        draft.emails = cleanValues(emailRows.map(\.text))
        draft.phones = cleanValues(phoneRows.map(\.text))
        draft.tags = draft.tags.filter { !$0.isEmpty }
        addTag()
        model.save(draft)
        dismiss()
    }

    private func addTag(_ value: String? = nil) {
        let tag = cleaned(value ?? tagText)
        tagText = ""
        showingSuggestions = false
        guard !tag.isEmpty else { return }
        let key = normalised(tag)
        guard !draft.tags.contains(where: { normalised($0) == key }) else { return }
        if let existing = usedTags.first(where: { normalised($0) == key }) {
            draft.tags.append(existing)
        } else {
            draft.tags.append(tag)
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

    private var confirmationTitle: String {
        confirmation == .delete ? "Delete \(draft.name)?" : "Discard your changes?"
    }

    private var hasChanges: Bool {
        guard let original else {
            return !draft.name.isEmpty || !draft.role.isEmpty || !draft.organisation.isEmpty
                || !tagText.isEmpty || !draft.tags.isEmpty || !draft.linkedIn.isEmpty
                || !draft.caresAbout.isEmpty || !draft.promised.isEmpty || draft.groupID != nil
                || draft.followUp != nil || emailRows.contains { !$0.text.isEmpty }
                || phoneRows.contains { !$0.text.isEmpty }
        }
        return draft.name != original.name || draft.role != original.role
            || draft.organisation != original.organisation || draft.linkedIn != original.linkedIn
            || draft.caresAbout != original.caresAbout || draft.promised != original.promised
            || draft.tags != original.tags || emailRows.map(\.text) != original.emails
            || phoneRows.map(\.text) != original.phones || draft.groupID != original.groupID
            || draft.followUp != original.followUp || !tagText.isEmpty
    }
}

private func normalised(_ text: String) -> String {
    text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        .split(whereSeparator: \.isWhitespace).joined(separator: " ")
}
