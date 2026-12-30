import AppKit
import CramCore
import SwiftUI

struct PersonHeader: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window
    let person: Person
    @State private var checkID = 0

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 22) { circle; words; gotInTouch }
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 22) { circle; words }
                gotInTouch
            }
        }
    }

    private var circle: some View {
        PersonCircle(initials: person.initials, colour: model.library.group(person.groupID)?.colour,
                     size: Metrics.circleLarge)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(person.name)
                .font(.pageTitle).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Group {
                if !subtitle.isEmpty {
                    Text(subtitle).font(.bodyText).foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                contactDetails
            }
            // Only the name decides whether the button fits beside it; these lines may wrap.
            .frame(minWidth: 0, idealWidth: 200, maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var gotInTouch: some View {
        Button {
            model.gotInTouch(person.id)
            checkID += 1
        } label: {
            HStack(spacing: 7) {
                AnimatedCheckMark().id(checkID)
                Text("Got in touch")
            }
        }
        .buttonStyle(DoneButtonStyle())
        .fixedSize()
        .disabled(model.isReadOnly)
        .accessibilityElement(children: .contain)
    }

    private var contactDetails: some View {
        ContactDetails(person: person, showsEdit: true)
    }

    private var subtitle: String {
        [person.role, person.organisation].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

struct ContactDetails: View {
    @Environment(WindowState.self) private var window
    let person: Person
    var showsEdit = true
    var oneLine = false

    var body: some View {
        Group {
            if oneLine {
                HStack(spacing: 14) { details }
            } else {
                FlowLayout(spacing: 14) { details }
            }
        }
        .buttonStyle(.plain)
        .font(.small)
        .foregroundStyle(Palette.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var details: some View {
        ForEach(Array(person.emails.prefix(2).enumerated()), id: \.offset) { _, email in
            ContactDetail(text: email, url: ContactLinks.email(email), label: "Email \(email)")
        }
        ForEach(Array(person.phones.prefix(2).enumerated()), id: \.offset) { _, phone in
            ContactDetail(text: phone, url: ContactLinks.phone(phone), label: "Call \(phone)")
        }
        if !person.linkedIn.isEmpty {
            ContactDetail(text: "LinkedIn", url: ContactLinks.linkedIn(person.linkedIn),
                          label: "Open LinkedIn profile", copyText: person.linkedIn)
        }
        if showsEdit {
            let hidden = max(0, person.emails.count - 2) + max(0, person.phones.count - 2)
            if hidden > 0 {
                Button("\(hidden) more") { window.sheet = .person(person) }
                    .foregroundStyle(Palette.action)
            }
            Button("Edit") { window.sheet = .person(person) }
                .foregroundStyle(Palette.action)
        }
    }
}

struct ContactDetail: View {
    @Environment(\.openURL) private var openURL
    @State private var hovering = false
    let text: String
    let url: URL?
    let label: String
    var copyText: String?

    var body: some View {
        Group {
            if let url {
                Button { openURL(url) } label: {
                    Text(text).fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(hovering ? Palette.action : Palette.secondary)
                }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
                .accessibilityLabel(label)
                .accessibilityAddTraits(.isLink)
            } else {
                Text(text).fixedSize(horizontal: false, vertical: true)
            }
        }
        .contextMenu { Button("Copy") { copy(copyText ?? text) } }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

struct AnimatedCheckMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false

    var body: some View {
        CheckMark()
            .trim(from: 0, to: reduceMotion || drawn ? 1 : 0)
            .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .opacity(reduceMotion ? (drawn ? 1 : 0) : 1)
            .frame(width: 14, height: 12)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(reduceMotion ? .easeOut(duration: 0.12)
                             : .spring(response: 0.35, dampingFraction: 0.7)) {
                    drawn = true
                }
            }
    }
}

private struct CheckMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.35, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}
