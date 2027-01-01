import AlliesCore
import SwiftUI

/// What the owner said about a name in a note that tells of an introduction.
enum IntroductionChoice: Equatable {
    case person(Person.ID)
    case ignored
}

/// A name in a note that tells of an introduction, and whom it means.
struct Introduction: Identifiable {
    let match: IntroductionMatch
    /// Nil while the name fits several people and none is chosen.
    let person: Person?
    let ignored: Bool

    var id: String { match.phrase }
}

extension WindowState {
    func introductions(in text: String, on page: Person, library: Library) -> [Introduction] {
        IntroductionFinder.find(in: text, on: page, people: library.people).map { match in
            let choice = introductionChoices[page.id]?[match.phrase]
            let person = if case .person(let chosen) = choice {
                // Never somebody else, should the chosen one be deleted meanwhile.
                match.candidates.first { $0.id == chosen }
            } else {
                match.candidates.count == 1 ? match.candidates[0] : nil
            }
            return Introduction(match: match, person: person, ignored: choice == .ignored)
        }
    }
}

/// Somebody a note names as the one who introduced the owner, and what the owner said about it.
struct IntroducedByHint: Identifiable {
    let found: IntroducedBy
    let ignored: Bool

    /// Its place among the choices, beside the phrases of the other introductions.
    var id: String { "by \(found.introducer.id) \(found.newcomer.id)" }
    var words: String {
        ignored ? "Not kept as an introduction" : "\(found.introducer.name) introduced you to \(found.newcomer.name)"
    }
}

extension WindowState {
    func introducedBy(in text: String, on page: Person, library: Library) -> [IntroducedByHint] {
        IntroductionFinder.introducers(in: text, on: page, people: library.people).map { found in
            let hint = IntroducedByHint(found: found, ignored: false)
            return introductionChoices[page.id]?[hint.id] == .ignored ? IntroducedByHint(found: found, ignored: true) : hint
        }
    }
}

/// The lines under a note: the follow-up Allies has understood, and on whose page the note stands too.
struct NoteHints: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    let text: String
    let person: Person?
    let introductions: [Introduction]
    var introducedBy: [IntroducedByHint] = []
    var notice: String?
    var announcesChanges = true
    @Binding var ignoredPhrase: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FollowUpHint(text: text, notice: notice, announcesChanges: announcesChanges, ignoredPhrase: $ignoredPhrase)
            ForEach(introductions) { introduction in
                let words = words(for: introduction)
                FlowLayout(spacing: 12) {
                    (Text(words.first).foregroundStyle(words.colour) + Text(words.then).foregroundStyle(Palette.secondary))
                        .fixedSize(horizontal: false, vertical: true)
                    answers(to: introduction)
                }
                .font(.small)
                .buttonStyle(.plain)
            }
            ForEach(introducedBy) { hint in
                FlowLayout(spacing: 12) {
                    Text(hint.words)
                        .foregroundStyle(hint.ignored ? Palette.secondary : Palette.action)
                        .fixedSize(horizontal: false, vertical: true)
                    quiet(hint.ignored ? "Use it" : "Ignore",
                          label: hint.ignored ? "Keep who introduced you" : "Don’t keep who introduced you") {
                        guard let person else { return }
                        window.introductionChoices[person.id, default: [:]][hint.id] = hint.ignored ? nil : .ignored
                    }
                }
                .font(.small)
                .buttonStyle(.plain)
            }
        }
        .modifier(LiveAnnouncement(
            message: (introductions.map { words(for: $0).first + words(for: $0).then } + introducedBy.map(\.words))
                .joined(separator: ". "),
            enabled: announcesChanges
        ))
    }

    private func words(for introduction: Introduction) -> (first: String, colour: Color, then: String) {
        guard let other = introduction.person else {
            return ("Which \(introduction.match.phrase)?", Palette.secondary, "")
        }
        if introduction.ignored { return ("Not on \(other.name)’s page", Palette.secondary, "") }
        let earlier = person.flatMap { model.library.introductions(between: $0.id, and: other.id).first }
        return (
            "Also on \(other.name)’s page", Palette.action,
            earlier.map { ", introduced already on \(DueText.date($0.day, today: model.today))" } ?? ""
        )
    }

    @ViewBuilder private func answers(to introduction: Introduction) -> some View {
        let candidates = introduction.match.candidates
        if let other = introduction.person {
            if candidates.count > 1 {
                quiet("Change", label: "Change who \(introduction.match.phrase) is") { choose(nil, for: introduction) }
            } else if introduction.ignored {
                quiet("Use it", label: "Put the note on \(other.name)’s page too") { choose(nil, for: introduction) }
            } else {
                quiet("Ignore", label: "Keep the note off \(other.name)’s page") { choose(.ignored, for: introduction) }
            }
        } else {
            ForEach(candidates) { candidate in
                Button { choose(.person(candidate.id), for: introduction) } label: {
                    HStack(spacing: 4) {
                        Text(candidate.name).foregroundStyle(Palette.action)
                        if candidates.contains(where: { $0.id != candidate.id && $0.name == candidate.name }) {
                            Text(candidate.organisation).foregroundStyle(Palette.secondary)
                        }
                    }
                }
            }
        }
    }

    private func quiet(_ title: String, label: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action).foregroundStyle(Palette.secondary).accessibilityLabel(label)
    }

    private func choose(_ choice: IntroductionChoice?, for introduction: Introduction) {
        guard let person else { return }
        window.introductionChoices[person.id, default: [:]][introduction.match.phrase] = choice
    }
}

/// Names that open their pages, one after the other. Somebody who is not in Allies is plain text.
struct LinkedNames: View {
    @Environment(AppModel.self) private var model
    var lead: String?
    let links: [PersonLink]
    @State private var showsAll = false

    var body: some View {
        let shown = showsAll ? links : Array(links.prefix(6))
        FlowLayout(spacing: 4) {
            if let lead { Text(lead).foregroundStyle(Palette.secondary) }
            ForEach(Array(shown.enumerated()), id: \.offset) { index, link in
                HStack(spacing: 0) {
                    name(link)
                    if index < links.count - 1 { Text(",").foregroundStyle(Palette.secondary).accessibilityHidden(true) }
                }
            }
            if shown.count < links.count {
                Button("and \(links.count - shown.count) more") { showsAll = true }.foregroundStyle(Palette.secondary)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func name(_ link: PersonLink) -> some View {
        if let person = link.personID.flatMap({ model.library.person($0) }) {
            Button(person.name) { model.open(person.id) }.foregroundStyle(Palette.action)
                .accessibilityAddTraits(.isLink)
        } else {
            Text(link.name).foregroundStyle(Palette.ink)
        }
    }
}

/// "Met through" in "Before you meet": who introduced the owner to this person.
struct MetThroughRow: View {
    @Environment(AppModel.self) private var model
    let person: Person
    @State private var editing = false
    @State private var name = ""
    @State private var linkedID: Person.ID?
    /// What the popover opened with, so a click beside it saves only a real change.
    @State private var openedName = ""
    @State private var openedLinkedID: Person.ID?

    var body: some View {
        Group {
            if let link = person.metThrough {
                line(link)
            } else {
                EditableText(value: "Add who introduced you", empty: true, action: edit)
            }
        }
        .popover(isPresented: isOpen) {
            MetThroughEditor(
                page: person, name: $name, linkedID: $linkedID,
                onSave: save, onRemove: remove, onCancel: close
            )
        }
        .onDisappear(perform: leave)
        .onReceive(NotificationCenter.default.publisher(for: .alliesWillQuit)) { _ in leave() }
    }

    private func line(_ link: PersonLink) -> some View {
        Group {
            if link.personID.flatMap({ model.library.person($0) }) == nil {
                EditableText(value: link.name, action: edit)
            } else {
                LinkedNames(links: [link]).font(.bodyText)
            }
        }
        .contextMenu {
            Button("Edit", action: edit)
            Button("Remove", role: .destructive) { model.setMetThrough(nil, for: person.id) }
        }
        .accessibilityActions {
            Button("Edit", action: edit)
            Button("Remove") { model.setMetThrough(nil, for: person.id) }
        }
    }

    private func edit() {
        leave()
        guard !model.isReadOnly else { return }
        // leave() may just have saved, so the page is read again.
        guard let page = model.library.person(person.id) else { return }
        name = page.metThrough.map { model.library.name(of: $0) } ?? ""
        linkedID = page.metThrough?.personID
        openedName = name
        openedLinkedID = linkedID
        editing = true
    }

    /// SwiftUI sets it to false when a click beside the popover closes it.
    private var isOpen: Binding<Bool> {
        Binding(get: { editing }, set: { if !$0 { leave() } })
    }

    private func store() -> Bool {
        let typed = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !typed.isEmpty else { return false }
        // The link to a deleted contact stays, because undo can bring them back.
        let id = linkedID ?? (typed == openedName ? openedLinkedID : nil)
        model.setMetThrough(PersonLink(personID: id, name: typed), for: person.id)
        return true
    }

    /// Once the editor has closed, a late Return must not save again.
    private func save() {
        guard editing, store() else { return }
        close()
    }

    /// A click beside the popover, or quitting, keeps the name that was typed.
    private func leave() {
        guard editing else { return }
        if name != openedName || linkedID != openedLinkedID { _ = store() }
        close()
    }

    private func remove() {
        guard editing else { return }
        close()
        model.setMetThrough(nil, for: person.id)
    }

    private func close() { editing = false }
}

struct MetThroughEditor: View {
    let page: Person
    @Binding var name: String
    @Binding var linkedID: Person.ID?
    let onSave: () -> Void
    let onRemove: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PersonNameField(
                name: $name, linkedID: $linkedID,
                excluded: [page.id], onSubmit: onSave, onCancel: onCancel
            )
            HStack {
                if page.metThrough != nil {
                    Button("Remove", role: .destructive, action: onRemove)
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.problem)
                }
                Spacer()
                Button("Save", action: onSave)
                    .buttonStyle(ActionButtonStyle(height: 32))
                    .disabled(name.allSatisfy(\.isWhitespace))
            }
        }
        .padding(20)
        .frame(width: 300)
        .popoverSurface()
        .onEscapeInPopover(perform: onCancel)
    }
}
