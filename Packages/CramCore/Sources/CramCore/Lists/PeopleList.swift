import Foundation

public enum PeopleFilter: Hashable, Sendable {
    case today, upcoming, everyone, group(PersonGroup.ID)
}

extension PeopleFilter {
    /// Whether the person belongs to this filter, ignoring search.
    func matches(_ person: Person, today: CalendarDay) -> Bool {
        switch self {
        case .today: person.followUp.map { $0 <= today } ?? false
        case .upcoming: person.followUp.map { $0 > today } ?? false
        case .everyone: true
        case .group(let id): person.groupID == id
        }
    }
}

public enum DueSection: Int, CaseIterable, Sendable {
    case late, today, nextTwoWeeks, later, noDate

    public var title: String {
        switch self {
        case .late: return "Late"
        case .today: return "Today"
        case .nextTwoWeeks: return "Next two weeks"
        case .later: return "Later"
        case .noDate: return "No date yet"
        }
    }
}

public struct PeopleSection: Identifiable, Equatable, Sendable {
    public let id: DueSection
    public let people: [Person]
}

public struct PeopleList: Sendable {
    private struct Entry {
        let person: Person
        let searchWords: [String]
    }

    private let dueSorted: [Entry]
    private let todayCount: Int
    private let upcomingCount: Int
    private let everyoneCount: Int
    private let groupCounts: [PersonGroup.ID: Int]
    private let today: CalendarDay
    /// Who has a birthday today, their own or a member's on their page.
    private let birthdaysToday: [Person.ID: [BirthdayEntry]]
    /// Who is in Today only because of a birthday, so not when something is logged today already.
    private let hereForBirthday: Set<Person.ID>

    public init(people: [Person], groups: [PersonGroup], today: CalendarDay) {
        self.today = today
        let groupNames = Dictionary(groups.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let entries = people.filter { $0.deleted == nil }.map { person in
            let fields = [person.name, person.organisation, person.role,
                          person.groupID.flatMap { groupNames[$0] } ?? ""] + person.tags
            return Entry(person: person, searchWords: fields.flatMap(Self.searchWords))
        }
        dueSorted = entries.sorted { a, b in
            switch (a.person.followUp, b.person.followUp) {
            case let (left?, right?):
                if left != right { return left < right }
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): break
            }
            let comparison = Text.compare(a.person.name, b.person.name)
            if comparison != .orderedSame { return comparison == .orderedAscending }
            return a.person.id.uuidString < b.person.id.uuidString
        }
        var birthdays: [Person.ID: [BirthdayEntry]] = [:]
        for entry in Birthdays.all(entries.map(\.person))
        where entry.birthday.next(from: today) == today && Birthdays.hasCome(entry.birthday, on: today) {
            birthdays[entry.person.id, default: []].append(entry)
        }
        // Once something is logged today, the owner has congratulated them and they leave Today.
        let birthdayOnly: Set<Person.ID> = Set(entries.compactMap { entry -> Person.ID? in
            guard birthdays[entry.person.id] != nil,
                  !entry.person.history.contains(where: { $0.day == today }),
                  !(entry.person.followUp.map { $0 <= today } ?? false)
            else { return nil }
            return entry.person.id
        })
        birthdaysToday = birthdays
        hereForBirthday = birthdayOnly
        todayCount = entries.filter {
            PeopleFilter.today.matches($0.person, today: today) || birthdayOnly.contains($0.person.id)
        }.count
        upcomingCount = entries.filter { PeopleFilter.upcoming.matches($0.person, today: today) }.count
        everyoneCount = entries.count
        groupCounts = entries.reduce(into: [:]) { counts, entry in
            if let id = entry.person.groupID { counts[id, default: 0] += 1 }
        }
    }

    /// The birthday words for that person today, two entries joined with ", "; nil for everyone else.
    public func birthday(for id: Person.ID) -> String? {
        guard let entries = birthdaysToday[id], !entries.isEmpty else { return nil }
        return entries
            .sorted { Text.compare($0.name, $1.name) == .orderedAscending }
            .map { Birthdays.today($0, today: today) }
            .joined(separator: ", ")
    }

    /// True for those who are in Today only because of a birthday.
    public func isHereForBirthday(_ id: Person.ID) -> Bool {
        hereForBirthday.contains(id)
    }

    private func matches(_ filter: PeopleFilter, _ person: Person) -> Bool {
        if filter == .today {
            return PeopleFilter.today.matches(person, today: today) || hereForBirthday.contains(person.id)
        }
        return filter.matches(person, today: today)
    }

    public func sections(_ filter: PeopleFilter, search: String = "") -> [PeopleSection] {
        let words = Self.words(search)
        if !search.allSatisfy(\.isWhitespace) && words.isEmpty { return [] }
        let filtered = dueSorted.filter { entry in
            if !words.isEmpty { return words.allSatisfy { word in entry.searchWords.contains { $0.hasPrefix(word) } } }
            return matches(filter, entry.person)
        }
        var sections: [DueSection: [Person]] = [:]
        for entry in filtered {
            let section: DueSection
            if let due = entry.person.followUp {
                let days = due.days(until: today)
                if days > 0 { section = .late }
                else if days == 0 { section = .today }
                // A birthday today stands in Today unless the follow-up is late or due today.
                else if hereForBirthday.contains(entry.person.id) { section = .today }
                else if days >= -14 { section = .nextTwoWeeks }
                else { section = .later }
            } else if hereForBirthday.contains(entry.person.id) {
                section = .today
            } else {
                section = .noDate
            }
            sections[section, default: []].append(entry.person)
        }
        return DueSection.allCases.compactMap { section in
            guard let people = sections[section], !people.isEmpty else { return nil }
            return PeopleSection(id: section, people: people)
        }
    }

    public func count(_ filter: PeopleFilter) -> Int {
        switch filter {
        case .today: return todayCount
        case .upcoming: return upcomingCount
        case .everyone: return everyoneCount
        case .group(let id): return groupCounts[id, default: 0]
        }
    }

    /// An apostrophe does not split a word, so "ohara" and "o'hara" both find O'Hara; "hara" does too.
    private static func searchWords(_ text: String) -> [String] {
        let words = words(text)
        return words + text.split(whereSeparator: \.isWhitespace).filter { $0.contains { "'’".contains($0) } }
            .map { Text.folded(String($0)).filter { $0.isLetter || $0.isNumber } }
    }

    private static func words(_ text: String) -> [String] {
        return Text.folded(text).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
}
