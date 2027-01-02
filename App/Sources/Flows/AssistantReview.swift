import AppKit
import AlliesCore
import SwiftUI

/// What assistants added and the pictures they suggest, so the owner can look at each thing and
/// take it back. Opening it marks the log as seen.
struct AssistantReview: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var deleteQuestion: AssistantChange?
    /// The pictures on the screen. One that arrives while the owner looks waits behind a button, so
    /// that none is ever used unseen.
    @State private var shown: [PictureSuggestion] = []

    private var pictures: [PictureSuggestion] {
        let waiting = Set(model.waitingPictures)
        return shown.filter(waiting.contains)
    }
    private var morePictures: Int { model.waitingPictures.count - pictures.count }
    private var changes: [AssistantChange] { model.standingAssistantChanges }

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.waitingPictures.isEmpty && changes.isEmpty {
                Spacer()
                EmptyStateView(
                    symbol: "person.2", title: "Nothing yet",
                    message: "Everything an assistant adds shows up here, and you can take it back.")
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        if !model.waitingPictures.isEmpty { picturePart }
                        if !changes.isEmpty { addedPart }
                    }
                    .padding(24)
                }
            }
        }
        .frame(width: 640, height: 560)
        .background(Palette.background)
        .onAppear {
            shown = model.waitingPictures
            model.markAssistantsSeen()
        }
        // What came while the sheet was open has been seen too.
        .onDisappear { model.markAssistantsSeen() }
        .confirmationDialog(deleteTitle, isPresented: Binding(
            get: { deleteQuestion != nil },
            set: { if !$0 { deleteQuestion = nil } }
        ), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let change = deleteQuestion { model.takeBack(change) }
                deleteQuestion = nil
            }
            Button("Cancel", role: .cancel) { deleteQuestion = nil }
        } message: {
            Text("Their notes and history go too. You can undo this until you quit.")
        }
    }

    private var header: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("From assistants").font(.composerTitle).foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                HStack {
                    Spacer()
                    Button("Close") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                        .buttonStyle(.plain)
                        .font(.bodyText)
                        .foregroundStyle(Palette.ink)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            Divider()
        }
    }

    // MARK: Pictures

    private var picturePart: some View {
        let most = pictures.map { lines(for: $0).count }.max() ?? 0
        return VStack(alignment: .leading, spacing: 16) {
            Text("Pictures").font(.sectionTitle).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top), count: 3), spacing: 24
            ) {
                ForEach(pictures) { suggestion in
                    pictureCell(suggestion, lineCount: most)
                }
            }
            if morePictures > 0 {
                Button(morePictures == 1 ? "Show 1 more" : "Show \(morePictures) more") { shown = model.waitingPictures }
                    .buttonStyle(PillButtonStyle())
            }
            if !pictures.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Button(pictureButtonTitle) { model.use(pictures) }
                        .buttonStyle(ActionButtonStyle())
                        .keyboardShortcut(.return, modifiers: .command)
                    Text("Take out wrong ones first. People share names.")
                        .font(.small)
                        .foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var pictureButtonTitle: String {
        pictures.count == 1 ? "Use this picture" : "Use these \(pictures.count) pictures"
    }

    @ViewBuilder
    private func pictureCell(_ suggestion: PictureSuggestion, lineCount: Int) -> some View {
        if let person = model.library.person(suggestion.personID) {
            VStack(alignment: .center, spacing: 6) {
                suggestedCircle(suggestion, person: person)
                Text(person.name).font(.bodyText).foregroundStyle(Palette.ink).lineLimit(1)
                    .frame(maxWidth: .infinity)
                let words = lines(for: suggestion)
                ForEach(0..<max(lineCount, words.count), id: \.self) { index in
                    // A shorter cell ends in blank lines, so that the buttons of a row stand level.
                    Text(index < words.count ? words[index] : " ")
                        .font(.small).foregroundStyle(Palette.secondary)
                        .lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(index >= words.count)
                }
                Button("Not them") { model.refusePicture(person.id) }
                    .buttonStyle(PillButtonStyle())
                    .padding(.top, 4)
                    .accessibilityLabel("Not them, \(person.name)")
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// What tells two people of one name apart, and where the picture comes from.
    private func lines(for suggestion: PictureSuggestion) -> [String] {
        guard let person = model.library.person(suggestion.personID) else { return [] }
        return [person.role, person.organisation, "from \(suggestion.site)",
                person.photo == nil ? "" : "Replaces their picture"].filter { !$0.isEmpty }
    }

    /// The suggested picture in a circle, not the person's present one.
    private func suggestedCircle(_ suggestion: PictureSuggestion, person: Person) -> some View {
        Group {
            if let image = NSImage(data: suggestion.picture) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 96, height: 96)
                    .clipShape(.circle)
                    .overlay { Circle().strokeBorder(Palette.line, lineWidth: 1) }
            } else {
                InitialsCircle(initials: person.initials, colour: nil, size: 96)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Added

    private var addedPart: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Added").font(.sectionTitle).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            ForEach(changes) { change in
                changeRow(change)
            }
        }
    }

    @ViewBuilder
    private func changeRow(_ change: AssistantChange) -> some View {
        if let person = model.library.person(change.personID) {
            HStack(alignment: .top, spacing: 14) {
                Button {
                    dismiss()
                    model.open(person.id)
                } label: {
                    HStack(alignment: .top, spacing: 14) {
                        PersonCircle(person: person, size: Metrics.circleSmall)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(line(for: change, person: person))
                                .font(.bodyText).foregroundStyle(Palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text([person.role, person.organisation].filter { !$0.isEmpty }.joined(separator: ", "))
                                .font(.small).foregroundStyle(Palette.secondary).lineLimit(1)
                            if let detail = detail(for: change, person: person) {
                                Text(detail)
                                    .font(.small).foregroundStyle(Palette.secondary)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if let followUp = movedFollowUp(for: change, person: person) {
                                Text(followUp)
                                    .font(.small).foregroundStyle(Palette.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open \(person.name)")
                Button("Take back") { takeBack(change, person: person) }
                    .buttonStyle(PillButtonStyle())
                    .accessibilityLabel("Take back, \(person.name)")
            }
            .padding(.vertical, 6)
        }
    }

    private func line(for change: AssistantChange, person: Person) -> String {
        switch change.kind {
        case .added: return "\(change.assistant) added \(person.name)"
        case .note: return "\(change.assistant) wrote about \(person.name)"
        case .followUp: return "\(change.assistant) set a follow-up with \(person.name)"
        }
    }

    /// The note's own words, or the day a follow-up was set to, as DueText writes it.
    private func detail(for change: AssistantChange, person: Person) -> String? {
        switch change.kind {
        case .added:
            return nil
        case .note(let id, followUp: _):
            return person.history.first { $0.id == id }?.text
        case .followUp(let followUp):
            guard let day = followUp.after else { return "No follow-up set" }
            return DueText.date(day, today: model.today)
        }
    }

    /// The day a note moved the follow-up to, while that day still stands.
    private func movedFollowUp(for change: AssistantChange, person: Person) -> String? {
        guard case .note(_, followUp: let followUp) = change.kind,
              let after = followUp?.after, person.followUp == after else { return nil }
        return "Next follow-up \(DueText.date(after, today: model.today))"
    }

    private func takeBack(_ change: AssistantChange, person: Person) {
        if case .added = change.kind, ownerHasWrittenSince(change, person: person) {
            deleteQuestion = change
        } else {
            model.takeBack(change)
        }
    }

    /// Taking back somebody who was added asks first once the owner has written in their history
    /// or changed them since the assistant added them.
    private func ownerHasWrittenSince(_ change: AssistantChange, person: Person) -> Bool {
        // A stored time may be rounded.
        person.modified.timeIntervalSince(change.made) > 1
    }

    private var deleteTitle: String {
        guard let change = deleteQuestion,
              let person = model.library.person(change.personID) else { return "Delete?" }
        return "Delete \(person.name)?"
    }
}
