import AppKit
import CramCore
import SwiftUI

struct PersonHeader: View {
    let person: Person

    var body: some View {
        HStack(alignment: .center, spacing: 22) { circle; words }
    }

    private var circle: some View {
        PersonCircle(person: person, size: Metrics.circleLarge)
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
            .frame(minWidth: 0, idealWidth: 200, maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var contactDetails: some View {
        ContactDetails(person: person)
    }

    private var subtitle: String {
        [person.role, person.organisation].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// Email, phone and LinkedIn as links.
struct ContactDetails: View {
    @Environment(WindowState.self) private var window
    let person: Person
    var showsEdit = true

    var body: some View {
        FlowLayout(spacing: 14) { details }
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

private struct ContactDetail: View {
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


