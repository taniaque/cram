import CramCore
import SwiftUI

/// A person without leaving the day behind.
struct PersonCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let person: Person
    let openProfile: () -> Void

    private var entry: BirthdayEntry? {
        model.day.week.first?.birthdays.first { $0.person.id == person.id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                PersonCircle(initials: person.initials, colour: model.library.group(person.groupID)?.colour, size: 52)
                VStack(alignment: .leading, spacing: 4) {
                    Text(person.name).font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                    let subtitle = [person.role, person.organisation].filter { !$0.isEmpty }.joined(separator: ", ")
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.small).foregroundStyle(Palette.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if person.emails.isEmpty && person.phones.isEmpty && person.linkedIn.isEmpty {
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    ContactDetails(person: person, showsEdit: false, oneLine: true)
                }.frame(height: 18)
            }
            if let entry {
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: "gift.fill").font(.system(size: 13)).foregroundStyle(Palette.rose)
                        .accessibilityHidden(true)
                    Text(Birthdays.today(entry, today: model.today))
                        .font(.bodyStrong).foregroundStyle(Palette.rose)
                }
            }
            if !person.promised.isEmpty {
                HStack(alignment: .top, spacing: 9) {
                    PromiseKeepButton(person: person).padding(.top, 2)
                    Text(person.promised).font(.bodyStrong).foregroundStyle(Palette.ink)
                        .lineLimit(3).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let last = person.lastInteraction {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(last.kind.title), \(DueText.date(last.day, today: model.today))")
                        .font(.small).foregroundStyle(Palette.secondary)
                    Text(last.text).font(.bodyText).foregroundStyle(Palette.ink)
                        .lineLimit(4).multilineTextAlignment(.leading)
                }
            }
            FollowUpLine(person: person)
            Divider().overlay(Palette.line)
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
                .accessibilityElement(children: .contain)
                Spacer(minLength: 8)
                Button("Open full profile", action: openProfile)
                    .buttonStyle(.plain).font(.small).foregroundStyle(Palette.action)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(width: 340)
        .popoverSurface()
        .onChange(of: model.library.person(person.id)) { _, fresh in
            if fresh == nil { dismiss() }
        }
    }
}

/// A plain button with a card of its own, pointing back at it.
struct PersonCardButton<Label: View>: View {
    @Environment(AppModel.self) private var model
    let person: Person
    #if os(macOS)
    var arrowEdge: Edge = .bottom
    #else
    var arrowEdge: Int = 0
    #endif
    let openProfile: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var presented = false

    var body: some View {
        Button { presented = true } label: {
            HStack(alignment: .firstTextBaseline, spacing: 9) { label() }
                .font(.bodyText)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        #if os(macOS)
        .popover(isPresented: $presented, arrowEdge: arrowEdge) { card }
        #else
        .popover(isPresented: $presented) { card }
        #endif
        .onChange(of: model.library.person(person.id)) { _, fresh in
            if fresh == nil { presented = false }
        }
        .onAppear {
            if let id = PersonCardOpening.requestedID, id == person.id { presented = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: PersonCardOpening.name)) { note in
            if note.object as? Person.ID == person.id { presented = true }
        }
    }
    @ViewBuilder private var card: some View {
        if let fresh = model.library.person(person.id) {
            PersonCard(person: fresh) {
                presented = false
                openProfile()
            }
        }
    }
}

/// Only Snapshots sends this, to photograph a card without a normal-use flag.
enum PersonCardOpening {
    static let name = Notification.Name("CramSnapshotPersonCard")
    static var requestedID: Person.ID?
    static func request(_ id: Person.ID) {
        requestedID = id
        NotificationCenter.default.post(name: name, object: id)
    }
}
