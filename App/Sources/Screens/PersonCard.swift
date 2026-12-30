import CramCore
import SwiftUI

/// What matters about a person right now, for the places where their whole page is too much.
struct PersonCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let person: Person
    let openProfile: () -> Void

    private var subtitle: String {
        [person.role, person.organisation].filter { !$0.isEmpty }.joined(separator: ", ")
    }
    private var birthdays: [BirthdayEntry] {
        model.day.week.first?.birthdays.filter { $0.person.id == person.id } ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                PersonCircle(person: person, size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(person.name).font(.system(size: 19, weight: .semibold)).foregroundStyle(Palette.ink)
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.small).foregroundStyle(Palette.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(birthdays, id: \.member?.id) { entry in
                BirthdayWords(words: Birthdays.today(entry, today: model.today))
            }
            if !(person.emails + person.phones + [person.linkedIn]).allSatisfy(\.isEmpty) {
                ContactDetails(person: person, showsEdit: false)
            }
            if let last = person.lastInteraction {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Last time, \(DueText.date(last.day, today: model.today))")
                        .font(.small).foregroundStyle(Palette.secondary)
                    Text(last.text).font(.bodyText).foregroundStyle(Palette.ink).lineLimit(4)
                }
            }
            if !person.promised.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("You promised").font(.small).foregroundStyle(Palette.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(person.promised).font(.bodyText).foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        PromiseKeepButton(person: person)
                    }
                }
            }
            FollowUpLine(person: person)
            HStack {
                Button {
                    model.gotInTouch(person.id)
                    dismiss()
                } label: {
                    HStack(spacing: 7) {
                        AnimatedCheckMark()
                        Text("Got in touch")
                    }
                }
                .buttonStyle(DoneButtonStyle())
                .disabled(model.isReadOnly)
                Spacer(minLength: 8)
                Button("Open full profile", action: openProfile)
                    .buttonStyle(.plain).font(.small).foregroundStyle(Palette.action)
            }
            .padding(.top, 2)
        }
        .padding(20)
        .frame(width: 340, alignment: .leading)
        .popoverSurface()
    }
}

/// "Turns 38 today", with the present that stands for birthdays everywhere on Today.
struct BirthdayWords: View {
    let words: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "gift.fill").font(.system(size: 13)).accessibilityHidden(true)
            Text(words).font(.bodyStrong)
        }
        .foregroundStyle(Palette.roseText)
    }
}

/// Shows a person's card, pointing at what was clicked.
struct PersonCardButton<Label: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    let person: Person
    let openProfile: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var open = false

    var body: some View {
        Button { open = true } label: { label() }
            .buttonStyle(.plain)
            .popover(isPresented: $open, arrowEdge: .bottom) {
                // Read anew, because a promise can be kept or the day moved on the card itself.
                if let person = model.library.person(person.id) {
                    PersonCard(person: person) {
                        open = false
                        openProfile()
                    }
                }
            }
            .onChange(of: model.library.person(person.id) == nil) { _, gone in
                if gone { open = false }
            }
            .onAppear {
                guard window.cardInSnapshot == person.id else { return }
                window.cardInSnapshot = nil
                open = true
            }
    }
}
