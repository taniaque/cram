import CramCore
import SwiftUI

/// The welcome an empty library shows, on the Today screen and in the list.
struct LibraryWelcome: View {
    @Environment(WindowState.self) private var window

    var body: some View {
        VStack(spacing: 14) {
            EmptyStateView(symbol: "person.2", title: "Start with the people you already know",
                           message: "Bring them in from Contacts or add someone yourself.")
            HStack(spacing: 10) {
                Button("Import") { window.sheet = .importPeople }
                Button("Add someone") { window.sheet = .person(nil) }
            }
            .buttonStyle(PillButtonStyle())
        }
    }
}

/// What Today shows before anybody is in Cram.
struct TodayWelcome: View {
    @Environment(WindowState.self) private var window

    private var examples: [DayPlan.Waiting] {
        let plan = DayPlan(people: SampleData.library.people, today: SampleData.day)
        return ["Amina Okello", "Mei Tanaka"].compactMap { name in
            plan.waiting.first { $0.person.name == name }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Who would you like to hear from more often?")
                .font(.sectionTitle).foregroundStyle(Palette.ink)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 30)
            Text("Start with five people. Each morning Cram tells you who to talk to, what you last talked about and what you promised.")
                .font(.bodyText).foregroundStyle(Palette.secondary)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 520, alignment: .leading)
                .padding(.top, 12)
            FlowLayout(spacing: 10) {
                Button("Add someone") { window.sheet = .person(nil) }
                    .buttonStyle(ActionButtonStyle())
                Button("Bring in from Contacts or LinkedIn") { window.sheet = .importPeople }
                    .buttonStyle(PillButtonStyle())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 20)
            Text("Everything stays on this Mac.")
                .font(.small).foregroundStyle(Palette.secondary)
                .padding(.top, 14)
            Rectangle().fill(Palette.line).frame(height: 1)
                .padding(.top, 44)
            example
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// An illustration, not a list of people to choose.
    private var example: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("For example").font(.sectionTitle).foregroundStyle(Palette.secondary)
                .padding(.top, 24).padding(.bottom, 4)
            ForEach(Array(examples.enumerated()), id: \.element.id) { index, waiting in
                WaitingSummary(waiting: waiting) { PersonName(person: waiting.person) }
                    .padding(.vertical, 18)
                    .overlay(alignment: .bottom) {
                        if index < examples.count - 1 {
                            Rectangle().fill(Palette.line).frame(height: 1)
                        }
                    }
            }
        }
        .allowsHitTesting(false)
        .focusable(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("For example, " + examples.map(label).joined(separator: ". "))
    }

    private func label(_ waiting: DayPlan.Waiting) -> String {
        var parts = [waiting.person.name, waiting.person.organisation]
        if let birthday = waiting.birthday { parts.append(birthday) }
        if let last = waiting.last, !last.text.isEmpty { parts.append(last.text) }
        let context = waitingContext(for: waiting)
        if !context.isEmpty { parts.append(context) }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// The name in bold and the organisation after it.
struct PersonName: View {
    let person: Person

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(person.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.ink)
                .layoutPriority(1)
            Text(person.organisation).font(.bodyText).foregroundStyle(Palette.secondary)
        }
        .lineLimit(1)
    }
}

/// The circle and words of a waiting line. The name is supplied by the caller so that a real line
/// keeps its own accessibility actions, while an example can be entirely passive.
struct WaitingSummary<Name: View>: View {
    let waiting: DayPlan.Waiting
    @ViewBuilder let name: () -> Name

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            PersonCircle(person: waiting.person, size: 56)
            VStack(alignment: .leading, spacing: 4) {
                name()
                if let birthday = waiting.birthday {
                    BirthdayWords(words: birthday)
                }
                if let last = waiting.last, !last.text.isEmpty {
                    Text(last.text).font(.bodyText).foregroundStyle(Palette.ink)
                        .multilineTextAlignment(.leading).lineLimit(2)
                }
                let context = waitingContext(for: waiting)
                if !context.isEmpty {
                    Text(context).font(.small).foregroundStyle(Palette.secondary)
                        .multilineTextAlignment(.leading).lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private func waitingContext(for waiting: DayPlan.Waiting) -> String {
    var words = waiting.last?.ago ?? ""
    if !waiting.person.promised.isEmpty {
        if !words.isEmpty { words += ". " }
        words += "You promised: \(waiting.person.promised)"
    }
    return words
}
