import Foundation

public enum PeopleFilter: Hashable, Sendable {
    case today, upcoming, everyone, group(PersonGroup.ID)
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

    public init(people: [Person], groups: [PersonGroup], today: CalendarDay) {
        self.today = today
        let groupNames = Dictionary(groups.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let entries = people.filter { $0.deleted == nil }.map { person in
            let fields = [person.name, person.organisation, person.role,
                          person.groupID.flatMap { groupNames[$0] } ?? ""] + person.tags
            return Entry(person: person, searchWords: fields.flatMap(Self.words))
        }
        let nameOrder = PersonNameOrder()
        dueSorted = entries.sorted { a, b in
            switch (a.person.followUp, b.person.followUp) {
            case let (left?, right?):
                if left != right { return left < right }
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): break
            }
            let comparison = nameOrder.compare(a.person.name, right: b.person.name)
            if comparison != .orderedSame { return comparison == .orderedAscending }
            return a.person.id.uuidString < b.person.id.uuidString
        }
        todayCount = entries.filter { entry in
            guard let due = entry.person.followUp else { return false }
            return due <= today
        }.count
        upcomingCount = entries.filter { entry in
            guard let due = entry.person.followUp else { return false }
            return due > today
        }.count
        everyoneCount = entries.count
        groupCounts = entries.reduce(into: [:]) { counts, entry in
            if let id = entry.person.groupID { counts[id, default: 0] += 1 }
        }
    }

    public func sections(_ filter: PeopleFilter, search: String = "") -> [PeopleSection] {
        let words = Self.words(search)
        if !search.allSatisfy(\.isWhitespace) && words.isEmpty { return [] }
        let filtered = dueSorted.filter { entry in
            if !words.isEmpty { return words.allSatisfy { word in entry.searchWords.contains { $0.hasPrefix(word) } } }
            switch filter {
            case .today:
                guard let due = entry.person.followUp else { return false }
                return due <= today
            case .upcoming:
                guard let due = entry.person.followUp else { return false }
                return due > today
            case .everyone: return true
            case .group(let id): return entry.person.groupID == id
            }
        }
        var sections: [DueSection: [Person]] = [:]
        for entry in filtered {
            let section: DueSection
            if let due = entry.person.followUp {
                let days = due.days(until: today)
                if days > 0 { section = .late }
                else if days == 0 { section = .today }
                else if days >= -14 { section = .nextTwoWeeks }
                else { section = .later }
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

    private static func words(_ text: String) -> [String] {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                                  locale: Locale(identifier: "en"))
        return folded.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
}

private struct PersonNameOrder {
    func compare(_ left: String, right: String) -> ComparisonResult {
        left.compare(right, options: [.numeric, .caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en"))
    }
}
