import Foundation

/// One introduction, as plain data: who brought whom together with whom, and when.
public struct IntroductionRecord: Identifiable, Hashable, Sendable {
    /// The same on every run.
    public let id: String
    /// Nil when the owner made it.
    public let introducer: PersonLink?
    public let person: PersonLink
    /// Nil when the person was introduced to the owner.
    public let to: PersonLink?
    /// The day of the note. For somebody the owner was introduced to, the first day in their history.
    public let day: CalendarDay?
    public let note: String
}

/// Every introduction in the library, read from "Met through" and from the notes that stand on
/// several pages. Any question can be asked of this one list: who introduced the owner to most
/// people, or whom the owner brought together in a year.
public enum Introductions {
    /// Newest first, those without a day last.
    public static func all(_ people: [Person]) -> [IntroductionRecord] {
        let living = people.filter { $0.deleted == nil }
        let names = Dictionary(living.map { ($0.id, $0.name) }, uniquingKeysWith: { _, latest in latest })
        // Today's name of whoever is still there, the name of that time for anybody else.
        func current(_ link: PersonLink) -> PersonLink {
            PersonLink(personID: link.personID, name: link.personID.flatMap { names[$0] } ?? link.name)
        }

        var records = living.compactMap { person in
            person.metThrough.map { link in
                IntroductionRecord(
                    id: "to-owner-\(person.id)", introducer: current(link),
                    person: PersonLink(personID: person.id, name: person.name), to: nil,
                    day: person.history.map(\.day).min(), note: ""
                )
            }
        }
        // Such a note stands in the history of everybody it names. The page where it was written
        // links to most of them, so it comes first, and each pair counts once.
        var seen: Set<[String]> = []
        let entries = living.flatMap { person in
            person.history.filter { !$0.introduced.isEmpty }.map { (page: person, entry: $0) }
        }.sorted { a, b in
            if a.entry.introduced.count != b.entry.introduced.count { return a.entry.introduced.count > b.entry.introduced.count }
            return (a.page.name, a.page.id.uuidString) < (b.page.name, b.page.id.uuidString)
        }
        for (page, entry) in entries {
            for other in entry.introduced {
                let pair = [page.id.uuidString, other.personID?.uuidString ?? other.name].sorted()
                guard seen.insert([entry.id.uuidString] + pair).inserted else { continue }
                records.append(IntroductionRecord(
                    id: "by-owner-\(entry.id)-\(pair.joined(separator: "-"))", introducer: nil,
                    person: current(other), to: PersonLink(personID: page.id, name: page.name),
                    day: entry.day, note: entry.text
                ))
            }
        }
        return records.sorted { a, b in
            if a.day != b.day { return a.day.map { day in b.day.map { day > $0 } ?? true } ?? false }
            let comparison = Text.compare(a.person.name, b.person.name)
            return comparison == .orderedSame ? a.id < b.id : comparison == .orderedAscending
        }
    }
}
