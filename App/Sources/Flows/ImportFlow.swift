import AppKit
import AlliesCore
import Foundation
import SwiftUI

struct ImportFlow: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    @Environment(\.dismiss) private var dismiss

    @State private var step: Step
    @State private var plan: ImportPlan?
    @State private var existing: [Person]
    @State private var source: Source
    @State private var decisions: [Int: ImportPlan.Decision]
    @State private var selectedGroup: PersonGroup.ID?
    @State private var loading = false
    @State private var readID = UUID()
    @State private var problem: Problem?
    @State private var search = ""
    @State private var dropping = false
    @State private var result = ""
    @State private var showingLeaveConfirmation = false
    @State private var summary: ImportSummary?
    @State private var unnamedCards = 0
    @State private var filledDetails: [Int: String] = [:]
    @State private var hasReviewChanges = false
    @State private var comparedAgain = false
    @FocusState private var searchFocused: Bool

    private var decisionsBinding: Binding<[Int: ImportPlan.Decision]> {
        Binding {
            decisions
        } set: { answers in
            if decisions != answers {
                hasReviewChanges = true
                comparedAgain = false
            }
            decisions = answers
        }
    }

    private enum Step: Equatable { case choose, review, done }
    enum Source: Equatable { case contacts, linkedIn }
    private enum Problem: Equatable {
        case contactsDenied, contactsRestricted, contactsUnreadable, notLinkedIn, emptyFile, cutOff, unreadable
    }

    init() {
        _step = State(initialValue: .choose)
        _plan = State(initialValue: nil)
        _existing = State(initialValue: [])
        _source = State(initialValue: .linkedIn)
        _decisions = State(initialValue: [:])
    }

    private init(step: Step, plan: ImportPlan, existing: [Person], source: Source) {
        _step = State(initialValue: step)
        _plan = State(initialValue: plan)
        _existing = State(initialValue: existing)
        _source = State(initialValue: source)
        _decisions = State(initialValue: plan.startingDecisions(leavingNewOut: source == .contacts))
    }

    static func sample() -> ImportFlow {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let group = PersonGroup(name: "Work", colour: .teal, order: 0, modified: date)
        let people = [
            Person(name: "Amina Okello", role: "Investment director", organisation: "Baobab Growth Fund", emails: ["amina@example.com"], groupID: group.id, created: date, modified: date),
            Person(name: "Jonas Lindqvist", organisation: "Norrsken Advisory", created: date, modified: date),
        ]
        let candidates = [
            ImportCandidate(name: "Priya Nair", role: "Founder", organisation: "Kheti Finance", emails: ["priya@example.com"]),
            ImportCandidate(name: "Amina Okello", organisation: "Baobab Growth Fund", emails: ["amina@baobab.example"]),
            ImportCandidate(name: "Jonas Lindqvist", organisation: "Norrsken Advisory"),
            ImportCandidate(name: "Mei Tanaka", role: "Head of sourcing", organisation: "Harbour Textiles"),
        ]
        let plan = ImportPlan(candidates: candidates, existing: people)
        return ImportFlow(step: .review, plan: plan, existing: people, source: .linkedIn)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if step == .choose || step == .review {
                    Button(step == .review && hasReviewChanges ? "Leave review" : "Cancel") { requestLeave() }
                        .buttonStyle(.plain)
                        .font(.bodyText)
                        .foregroundStyle(Palette.ink)
                }
                Spacer()
                if step == .done {
                    Button("Done") { dismiss() }
                        .buttonStyle(ActionButtonStyle(height: 32))
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            Divider()
            switch step {
            case .choose: chooseStep
            case .review: reviewStep
            case .done: doneStep
            }
        }
        .frame(width: 640, height: 560)
        .background(Palette.background)
        .onEscape {
            if searchFocused, !search.isEmpty { search = "" } else { requestLeave() }
        }
        .onChange(of: decisions, initial: true) { old, _ in
            refreshSummary()
            refreshDetails(since: old)
        }
        .onChange(of: selectedGroup) { _, _ in refreshSummary() }
        .confirmationDialog("Leave this review?", isPresented: $showingLeaveConfirmation, titleVisibility: .visible) {
            Button("Leave review", role: .destructive) { dismiss() }
            Button("Keep reviewing", role: .cancel) {}
        } message: {
            Text("Your answers will be discarded. Nothing has been added to Allies.")
        }
    }

    private var chooseStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Bring in the people you already know")
                        .font(.pageTitle)
                        .foregroundStyle(Palette.ink)
                    Text("Choose who to add. Allies will show you anything that looks like someone already here before changing your library.")
                        .font(.bodyText)
                        .foregroundStyle(Palette.secondary)
                }
                VStack(spacing: 0) {
                    sourceRow("From Contacts on this Mac", symbol: "person.crop.circle") {
                        let id = beginReading()
                        source = .contacts
                        Task { await importContacts(id) }
                    }
                    Divider().padding(.vertical, 18)
                    VStack(alignment: .leading, spacing: 14) {
                        Text("From LinkedIn").font(.sectionTitle)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("On LinkedIn, open Settings.")
                            Text("Choose Data privacy, then Get a copy of your data.")
                            Text("Select Connections and download the CSV file.")
                        }
                        .font(.bodyText)
                        .foregroundStyle(Palette.secondary)
                        HStack {
                            Button { chooseLinkedInFile() } label: {
                                Label("Choose file", systemImage: "folder")
                            }
                            .buttonStyle(PillButtonStyle())
                            Text("or drop Connections.csv here")
                                .font(.small)
                                .foregroundStyle(Palette.secondary)
                        }
                    }
                    .padding(.vertical, 18)
                }
                if dropping {
                    Text("Drop the Connections.csv file to read it.")
                        .font(.bodyStrong)
                        .foregroundStyle(Palette.action)
                }
                if loading { loadingLine }
                if let problem { problemLine(problem) }
            }
            .padding(28)
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            loadLinkedIn(url)
            return true
        } isTargeted: { dropping = $0 }
    }

    private func sourceRow(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.sectionTitle)
            Button(action: action) { Label("Choose from Contacts", systemImage: symbol) }
                .buttonStyle(PillButtonStyle())
                .disabled(loading)
        }
    }

    private func requestLeave() {
        if step == .review, hasReviewChanges {
            showingLeaveConfirmation = true
        } else {
            dismiss()
        }
    }

    private var loadingLine: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text(source == .contacts ? "Reading your Contacts…" : "Reading your LinkedIn file…")
                .font(.small)
                .foregroundStyle(Palette.secondary)
        }
    }

    private func problemLine(_ problem: Problem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(message(for: problem)).font(.bodyText).foregroundStyle(Palette.ink)
            if problem == .contactsDenied {
                Button("Open System Settings") { openContactsSettings() }
                    .buttonStyle(PillButtonStyle())
            } else {
                Button(problem == .emptyFile ? "Choose another file" : "Choose a LinkedIn file") { chooseLinkedInFile() }
                    .buttonStyle(PillButtonStyle())
            }
        }
    }

    private var reviewStep: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Here is what will happen").font(.listTitle).foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                if source == .contacts, !existing.contains(where: { $0.deleted == nil }) {
                    Text("Start with five people who matter to you. You can bring in the others at any time.")
                        .font(.bodyText).foregroundStyle(Palette.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Palette.ink).accessibilityHidden(true)
                    TextField("Find someone", text: $search)
                        .textFieldStyle(.plain)
                        .font(.bodyText)
                        .foregroundStyle(Palette.ink)
                        .focused($searchFocused)
                        .accessibilityLabel("Find someone")
                }
                    .padding(.horizontal, 10)
                    .frame(height: 38)
                    .background(Palette.field, in: RoundedRectangle(cornerRadius: Metrics.fieldRadius))
                    .overlay(RoundedRectangle(cornerRadius: Metrics.fieldRadius)
                        .strokeBorder(searchFocused ? Palette.action : Palette.line))
                HStack(spacing: 8) {
                    Text("Group for new people").font(.small).foregroundStyle(Palette.secondary)
                    Menu {
                        Button("No group") { chooseGroup(nil) }
                        ForEach(model.library.groups) { group in
                            Button { chooseGroup(group.id) } label: {
                                if model.library.group(selectedGroup)?.id == group.id {
                                    Label(group.name, systemImage: "checkmark")
                                } else {
                                    Text(group.name)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if let colour = model.library.group(selectedGroup)?.colour {
                                Circle().fill(colour.dot).frame(width: 10, height: 10)
                            }
                            Text(model.library.group(selectedGroup)?.name ?? "No group")
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Image(systemName: "chevron.up.chevron.down").font(.tiny)
                        }
                        .font(.small)
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    Spacer()
                }
            }
            .padding(24)
            Divider()
            ScrollView {
                if let plan {
                    ImportReview(
                        plan: plan, existing: existing, decisions: decisionsBinding, source: source,
                        search: search, filledDetails: filledDetails, unnamedCards: unnamedCards
                    )
                        .padding(24)
                }
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    if comparedAgain {
                        Text(Self.comparedAgainText)
                    }
                    if !comparedAgain || unresolved > 0 {
                        Text(unresolved == 0 ? "Ready." : "\(unresolved) possible \(unresolved == 1 ? "match will" : "matches will") be left out.")
                    }
                }
                .font(.small)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 16)
                Button(importButtonTitle) { addPeople() }
                    .buttonStyle(ActionButtonStyle())
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(model.isReadOnly || (summary.map { $0.added == 0 && $0.updated == 0 } ?? true))
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
    }

    private var doneStep: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: Metrics.circleLarge / 2))
                .foregroundStyle(Palette.doneText)
                .accessibilityHidden(true)
            Text(result).font(.listTitle).foregroundStyle(Palette.ink)
            Text("Your people and follow-ups are up to date.")
                .font(.bodyText)
                .foregroundStyle(Palette.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var additionCount: Int { summary?.added ?? 0 }

    private var updateCount: Int { summary?.updated ?? 0 }

    private func refreshSummary() {
        guard let plan else { summary = nil; return }
        summary = model.library.summary(plan, decisions: decisions, group: selectedGroup, now: Date())
    }

    /// Names what the import fills in for everyone who is already here. After an answer only the
    /// rows with another answer than `old` are worked out again.
    private func refreshDetails(since old: [Int: ImportPlan.Decision]? = nil) {
        guard let plan else { filledDetails = [:]; return }
        let now = Date()
        let peopleByID = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var details = old == nil ? [:] : filledDetails
        for item in plan.items {
            if let old, details[item.id] != nil, old[item.id] == decisions[item.id] { continue }
            let id: Person.ID?
            switch item.outcome {
            case .same(let value), .unchanged(let value): id = value
            default: id = nil
            }
            guard let id, let person = peopleByID[id] else { continue }
            var decision = decisions[item.id] ?? .skip
            if decisions[item.id] == nil, case .same = item.outcome { decision = .merge(person.id) }
            if case .skip = decision {
                details[item.id] = filledDetails(person: person, merged: person)
                continue
            }
            let rowPlan = ImportPlan(candidates: [item.candidate], existing: [person])
            let merged = rowPlan.apply([0: decision], existing: [person], now: now).first ?? person
            details[item.id] = filledDetails(person: person, merged: merged)
        }
        filledDetails = details
    }

    private func filledDetails(person: Person, merged: Person) -> String {
        var filled: [String] = []
        var changed: [String] = []
        if person.name != merged.name { filled.append("name") }
        if person.role != merged.role { filled.append("role") }
        if person.organisation != merged.organisation { filled.append("organisation") }
        if person.linkedIn != merged.linkedIn { filled.append("LinkedIn") }
        if person.birthday != merged.birthday { filled.append("birthday") }
        if person.photo != nil, merged.photo != person.photo { changed.append("the photo") }
        else if person.photo != merged.photo { filled.append("photo") }
        if person.emails != merged.emails { filled.append("email address") }
        if person.phones != merged.phones { filled.append("phone number") }
        guard !filled.isEmpty || !changed.isEmpty else { return "Already up to date" }
        if filled.isEmpty { return "Will change \(changed.joined(separator: " and "))" }
        if changed.isEmpty {
            if filled.count == 1 { return "Will fill in \(filled[0])" }
            return "Will fill in \(filled.dropLast().joined(separator: ", ")) and \(filled.last ?? "")"
        }
        let joined = filled + changed
        return "Will fill in \(joined.dropLast().joined(separator: ", ")) and change \(joined.last ?? "")"
    }

    private func chooseGroup(_ id: PersonGroup.ID?) {
        guard selectedGroup != id else { return }
        selectedGroup = id
        hasReviewChanges = true
    }

    private var importButtonTitle: String {
        var parts: [String] = []
        if additionCount > 0 { parts.append("Add \(additionCount) \(additionCount == 1 ? "person" : "people")") }
        if updateCount > 0 { parts.append("\(updateCount == 1 ? "Update 1 person" : "Update \(updateCount) people")") }
        return parts.count == 2 ? "\(parts[0]), update \(updateCount)" : parts.first ?? "Nothing to import"
    }

    private var unresolved: Int {
        (plan?.items ?? []).filter { item in
            guard case .perhaps = item.outcome else { return false }
            if case .merge? = decisions[item.id] { return false }
            if case .add? = decisions[item.id] { return false }
            return true
        }.count
    }

    private func beginReading() -> UUID {
        let id = UUID()
        readID = id
        loading = true
        problem = nil
        return id
    }

    private func finishReading(_ id: UUID) {
        if readID == id { loading = false }
    }

    private func importContacts(_ id: UUID) async {
        defer { finishReading(id) }
        do {
            let imported = try await ContactsService().importCandidates()
            guard readID == id else { return }
            await finishReading(imported.candidates, source: .contacts, id: id, unnamedCards: imported.unnamedCards)
        } catch ContactsService.ContactsError.denied {
            if readID == id { problem = .contactsDenied }
        } catch ContactsService.ContactsError.restricted {
            if readID == id { problem = .contactsRestricted }
        } catch {
            if readID == id { problem = .contactsUnreadable }
        }
    }

    private func chooseLinkedInFile() {
        let id = beginReading()
        Task {
            guard let url = await FileService.chooseLinkedInCSV() else {
                finishReading(id)
                return
            }
            guard readID == id else { return }
            loadLinkedIn(url)
        }
    }

    private func loadLinkedIn(_ url: URL) {
        let id = beginReading()
        guard url.pathExtension.lowercased() == "csv" else {
            loading = false
            problem = .notLinkedIn
            return
        }
        search = ""
        let scoped = url.startAccessingSecurityScopedResource()
        Task {
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            defer { finishReading(id) }
            do {
                let candidates = try await Task.detached(priority: .userInitiated) {
                    let data = try Data(contentsOf: url)
                    guard !data.isEmpty else { throw LinkedInExport.Problem.empty }
                    return try LinkedInExport.read(data)
                }.value
                guard readID == id else { return }
                await finishReading(candidates, source: .linkedIn, id: id)
            } catch LinkedInExport.Problem.empty {
                if readID == id { problem = .emptyFile }
            } catch LinkedInExport.Problem.cutOff {
                if readID == id { problem = .cutOff }
            } catch LinkedInExport.Problem.notText, LinkedInExport.Problem.noHeader {
                if readID == id { problem = .notLinkedIn }
            } catch {
                if readID == id { problem = .unreadable }
            }
        }
    }

    private func finishReading(
        _ candidates: [ImportCandidate], source: Source, id: UUID, unnamedCards: Int = 0
    ) async {
        // Match against the library as it is when the file has been read.
        let people = model.library.people
        let result = await Task.detached(priority: .userInitiated) {
            ImportPlan(candidates: candidates, existing: people)
        }.value
        guard readID == id else { return }
        plan = result
        existing = people
        self.source = source
        decisions = result.startingDecisions(leavingNewOut: source == .contacts)
        search = ""
        self.unnamedCards = unnamedCards
        hasReviewChanges = false
        comparedAgain = false
        step = .review
        refreshSummary()
        refreshDetails()
    }

    private static let comparedAgainText = "Your people have changed, so Allies compared them again. Look once more."

    private func addPeople() {
        guard let plan, !model.isReadOnly else { return }
        // A quick note or an assistant can add somebody while this is open. The owner sees the new
        // matches before anything is saved.
        let people = model.library.people
        let again = plan.matchedAgain(to: people, keeping: decisions, leavingNewOut: source == .contacts)
        guard again.plan.items.map(\.outcome) == plan.items.map(\.outcome) else {
            self.plan = again.plan
            existing = people
            decisions = again.decisions
            comparedAgain = true
            refreshSummary()
            refreshDetails()
            AccessibilityNotification.Announcement(Self.comparedAgainText).post()
            return
        }
        refreshSummary()
        guard let summary else { return }
        model.apply(plan, decisions: decisions, group: selectedGroup)
        result = summary.resultText
        window.forgetSearch()
        model.search = ""
        model.filter = .everyone
        step = .done
    }

    private func message(for problem: Problem) -> String {
        switch problem {
        case .contactsDenied:
            "Allies cannot read Contacts. Turn on Allies in System Settings › Privacy & Security › Contacts, then try again."
        case .contactsRestricted:
            "This Mac does not allow apps to read Contacts. Import a LinkedIn Connections file instead."
        case .contactsUnreadable:
            "Allies could not read Contacts. Try again, or import a LinkedIn Connections file instead."
        case .notLinkedIn:
            "This is not a LinkedIn Connections file. On LinkedIn, choose Settings › Data privacy › Get a copy of your data › Connections."
        case .emptyFile:
            "This file has no people in it. Choose a Connections file with at least one person."
        case .cutOff:
            "This file is cut off at the end. Download it from LinkedIn again."
        case .unreadable:
            "Allies could not read this file. Try choosing it again."
        }
    }

    private func openContactsSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Contacts") {
            NSWorkspace.shared.open(url)
        }
    }
}

private extension ImportSummary {
    var resultText: String {
        var parts: [String] = []
        if added > 0 { parts.append("\(added) \(added == 1 ? "person" : "people") added") }
        if updated > 0 { parts.append(added > 0 ? "\(updated) updated" : "\(updated) \(updated == 1 ? "person" : "people") updated") }
        return parts.isEmpty ? "Nothing has changed" : parts.joined(separator: ", ")
    }
}

private struct ImportReview: View {
    let plan: ImportPlan
    let existing: [Person]
    @Binding var decisions: [Int: ImportPlan.Decision]
    let source: ImportFlow.Source
    let search: String
    let filledDetails: [Int: String]
    let unnamedCards: Int

    var body: some View {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let peopleByID = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let items = plan.items.filter { item in
            guard !query.isEmpty else { return true }
            return [item.candidate.name, item.candidate.role, item.candidate.organisation]
                .joined(separator: " ").localizedCaseInsensitiveContains(query)
                || item.candidate.emails.contains { $0.localizedCaseInsensitiveContains(query) }
                || item.candidate.linkedIn.localizedCaseInsensitiveContains(query)
        }
        let new = items.filter { if case .new = $0.outcome { return true }; return false }
        let perhaps = items.filter { if case .perhaps = $0.outcome { return true }; return false }
        let already = items.filter { item in
            switch item.outcome {
            case .same, .unchanged: return true
            default: return false
            }
        }
        LazyVStack(alignment: .leading, spacing: 28) {
            if !new.isEmpty {
                section("New", count: new.count) {
                    HStack(spacing: 14) {
                        Button("Choose all") { setAll(new, add: true) }
                        Button("Choose none") { setAll(new, add: false) }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.action)
                    .font(.small)
                    ForEach(new) { item in newRow(item) }
                }
            }
            if !perhaps.isEmpty {
                section("Perhaps someone you know", count: perhaps.count) {
                    ForEach(perhaps) { item in perhapsRow(item, peopleByID: peopleByID) }
                }
            }
            if !already.isEmpty {
                section("Already here", count: already.count) {
                    ForEach(already) { item in alreadyRow(item, peopleByID: peopleByID) }
                }
            }
            if items.isEmpty {
                Text(query.isEmpty ? "There is nobody in this file." : "No one matches “\(query)”.")
                    .font(.bodyText).foregroundStyle(Palette.secondary)
            }
            if source == .contacts, unnamedCards > 0 {
                Text(unnamedCards == 1
                     ? "1 card without a person's name was left out."
                     : "\(unnamedCards) cards without a person's name were left out.")
                    .font(.small)
                    .foregroundStyle(Palette.secondary)
            }
        }
    }

    private func section<Content: View>(_ title: String, count: Int, @ViewBuilder content: () -> Content) -> some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title).font(.sectionTitle).foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("\(count)").font(.small).foregroundStyle(Palette.secondary)
            }
            content()
        }
    }

    private func newRow(_ item: ImportPlan.Item) -> some View {
        let chosen = isChosen(item.id)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                candidateName(item.candidate)
                Spacer()
                Toggle("Add \(item.candidate.name)", isOn: Binding {
                    chosen
                } set: { decisions[item.id] = $0 ? .add : .skip })
                    .toggleStyle(.checkbox)
                    .labelsHidden()
            }
            if item.entries > 1 { joinedLine(item.entries) }
        }
        .padding(.vertical, 5)
    }

    private func joinedLine(_ count: Int) -> some View {
        Text("\(count) entries joined")
            .font(.small)
            .foregroundStyle(Palette.secondary)
    }

    private func answer(
        _ title: String, chosen: Bool, label: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if chosen { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)) }
                Text(title)
            }
        }
        .accessibilityLabel(label)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func perhapsRow(_ item: ImportPlan.Item, peopleByID: [Person.ID: Person]) -> some View {
        let id: Person.ID?
        if case .perhaps(let value) = item.outcome { id = value } else { id = nil }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 18) {
                personLabel(id.flatMap { peopleByID[$0] }, heading: "In Allies")
                candidateLabel(item.candidate, heading: source == .contacts ? "From Contacts" : "From LinkedIn")
            }
            HStack {
                Text("Same person?").font(.bodyStrong)
                Spacer()
                if let id {
                    let name = peopleByID[id]?.name ?? item.candidate.name
                    let combines = if case .merge = decisions[item.id] { true } else { false }
                    answer("Yes, combine", chosen: combines, label: "Yes, combine with \(name)") {
                        decisions[item.id] = .merge(id)
                    }
                    answer("No, add as new", chosen: decisions[item.id] == .add,
                           label: "No, add \(item.candidate.name) as new") {
                        decisions[item.id] = .add
                    }
                }
            }
            .font(.small)
            .buttonStyle(.plain)
            .foregroundStyle(answerColour(item.id))
            if let person = id.flatMap({ peopleByID[$0] }), detailsDiffer(item.candidate, person) {
                detailsConflict(item.candidate, person: person, usesFile: usesFile(item.id)) {
                    decisions[item.id] = .merge(person.id, useFileDetails: !usesFile(item.id))
                }
            }
            if item.entries > 1 { joinedLine(item.entries) }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Divider() }
    }

    private func personLabel(_ person: Person?, heading: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(heading).font(.tiny).foregroundStyle(Palette.secondary)
            if let person {
                Text(person.name).font(.bodyStrong).lineLimit(2)
                if !person.organisation.isEmpty {
                    Text(person.organisation).font(.small).foregroundStyle(Palette.secondary).lineLimit(2)
                }
            } else {
                Text("No longer in Allies").font(.small).foregroundStyle(Palette.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func candidateLabel(_ candidate: ImportCandidate, heading: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(heading).font(.tiny).foregroundStyle(Palette.secondary)
            Text(candidate.name).font(.bodyStrong).lineLimit(2)
            if !candidate.organisation.isEmpty {
                Text(candidate.organisation).font(.small).foregroundStyle(Palette.secondary).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func alreadyRow(_ item: ImportPlan.Item, peopleByID: [Person.ID: Person]) -> some View {
        let person = existingID(item).flatMap { peopleByID[$0] }
        let addedAsNew = decisions[item.id] == .add
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.candidate.name).font(.bodyStrong)
                if item.entries > 1 { joinedLine(item.entries) }
                if let person,
                   item.candidate.name.trimmingCharacters(in: .whitespacesAndNewlines)
                       != person.name.trimmingCharacters(in: .whitespacesAndNewlines) {
                    Text("In Allies as \(person.name)")
                        .font(.small)
                        .foregroundStyle(Palette.secondary)
                }
                if addedAsNew {
                    Text("Will be added as someone new")
                        .font(.small)
                        .foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let person, detailsDiffer(item.candidate, person) {
                    detailsConflict(item.candidate, person: person, usesFile: usesFile(item.id)) {
                        decisions[item.id] = .merge(person.id, useFileDetails: !usesFile(item.id))
                    }
                } else {
                    Text(filledDetails[item.id] ?? "No longer in Allies")
                        .font(.small)
                        .foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            Button {
                decisions[item.id] = addedAsNew ? nil : .add
            } label: {
                Text(addedAsNew ? "Same person" : "Not the same person")
            }
            .buttonStyle(.plain)
            .font(.small)
            .foregroundStyle(Palette.action)
            .accessibilityLabel("\(addedAsNew ? "Same person" : "Not the same person"), \(person?.name ?? item.candidate.name)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 5)
    }

    private func usesFile(_ id: Int) -> Bool {
        if case .merge(_, useFileDetails: true)? = decisions[id] { return true }
        return false
    }

    private func detailsDiffer(_ candidate: ImportCandidate, _ person: Person) -> Bool {
        !ImportPlan.differences(candidate, person).isEmpty
    }

    /// The differing fields as one side writes them: "Director, OldCo, 3 May 1985".
    private func written(
        _ differences: [ImportPlan.Difference], role: String, organisation: String, linkedIn: String, birthday: Birthday?
    ) -> String {
        differences.map { difference in
            switch difference {
            case .role: role.trimmingCharacters(in: .whitespacesAndNewlines)
            case .organisation: organisation.trimmingCharacters(in: .whitespacesAndNewlines)
            case .linkedIn: linkedInText(linkedIn.trimmingCharacters(in: .whitespacesAndNewlines))
            case .birthday: birthday.map(birthdayText) ?? ""
            }
        }.joined(separator: ", ")
    }

    /// A LinkedIn address without its scheme and www.
    private func linkedInText(_ profile: String) -> String {
        var value = profile
        if let scheme = value.range(of: "://") { value = String(value[scheme.upperBound...]) }
        if value.hasPrefix("//") { value.removeFirst(2) }
        while value.hasPrefix("www.") { value.removeFirst(4) }
        return value
    }

    /// "3 May 1985", or "3 May" without a year.
    private func birthdayText(_ birthday: Birthday) -> String {
        let day = CalendarDay(year: birthday.year ?? 2000, month: birthday.month, day: birthday.day)
        let utc = TimeZone(identifier: "UTC")!
        let formatter = DateFormatter()
        formatter.locale = DueText.english
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        formatter.calendar = calendar
        formatter.timeZone = utc
        formatter.setLocalizedDateFormatFromTemplate(birthday.year == nil ? "d MMMM" : "d MMMM yyyy")
        return formatter.string(from: day?.date(hour: 0, in: utc) ?? Date(timeIntervalSince1970: 0))
    }

    private func detailsConflict(
        _ candidate: ImportCandidate, person: Person, usesFile: Bool, action: @escaping () -> Void
    ) -> some View {
        let differences = ImportPlan.differences(candidate, person)
        let inAllies = written(differences, role: person.role, organisation: person.organisation,
                             linkedIn: person.linkedIn, birthday: person.birthday)
        let inFile = written(differences, role: candidate.role, organisation: candidate.organisation,
                             linkedIn: candidate.linkedIn, birthday: candidate.birthday)
        return VStack(alignment: .leading, spacing: 6) {
            Text("In Allies: \(inAllies).")
                .font(.small)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("In the file: \(inFile).")
                .font(.small)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(usesFile ? "Uses the file" : "Use the file") { action() }
                .buttonStyle(.plain)
                .font(.small)
                .foregroundStyle(usesFile ? Palette.doneText : Palette.action)
                .accessibilityLabel("\(usesFile ? "Uses" : "Use") the file’s \(differenceWords(differences)) for \(person.name)")
        }
    }

    private func differenceWords(_ differences: [ImportPlan.Difference]) -> String {
        let words = differences.map {
            switch $0 {
            case .role: "role"
            case .organisation: "organisation"
            case .linkedIn: "LinkedIn profile"
            case .birthday: "birthday"
            }
        }
        return words.formatted(.list(type: .and).locale(DueText.english))
    }

    private func candidateName(_ candidate: ImportCandidate) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(candidate.name).font(.bodyText).lineLimit(1)
            if !candidate.organisation.isEmpty {
                Text(candidate.organisation).font(.small).foregroundStyle(Palette.secondary).lineLimit(1)
            }
        }
    }

    private func existingID(_ item: ImportPlan.Item) -> Person.ID? {
        switch item.outcome {
        case .same(let id), .unchanged(let id): id
        default: nil
        }
    }

    private func isChosen(_ id: Int) -> Bool {
        decisions[id] != .skip
    }

    private func setAll(_ items: [ImportPlan.Item], add: Bool) {
        var updated = decisions
        for item in items { updated[item.id] = add ? .add : .skip }
        decisions = updated
    }

    private func answerColour(_ id: Int) -> Color {
        switch decisions[id] {
        case .merge?: return Palette.doneText
        case .add?: return Palette.action
        default: return Palette.secondary
        }
    }
}
