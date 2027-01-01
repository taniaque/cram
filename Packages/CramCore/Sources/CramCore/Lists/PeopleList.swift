import Foundation

public enum PeopleFilter: Hashable, Sendable {
    case today, due, upcoming, everyone, noReply, group(PersonGroup.ID)
}

extension PeopleFilter {
    /// Whether the person belongs to this filter, ignoring search.
    func matches(_ person: Person, today: CalendarDay) -> Bool {
        switch self {
        case .today, .due: person.followUp.map { $0 <= today } ?? false
        case .upcoming: person.followUp.map { $0 > today } ?? false
        case .everyone: true
        case .noReply: person.noReplySince != nil
        case .group(let id): person.groupID == id
        }
    }
}

public enum DueSection: Int, CaseIterable, Sendable {
    case waiting, today, nextTwoWeeks, later, noDate, quiet

    public var title: String {
        switch self {
        case .waiting: return "Waiting"
        case .today: return "Today"
        case .nextTwoWeeks: return "Next two weeks"
        case .later: return "Later"
        case .noDate: return "No date yet"
        case .quiet: return "Not suggested"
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
    private let noReplyCount: Int
    private let groupCounts: [PersonGroup.ID: Int]
    private let today: CalendarDay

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
        todayCount = entries.filter { PeopleFilter.today.matches($0.person, today: today) }.count
        upcomingCount = entries.filter { PeopleFilter.upcoming.matches($0.person, today: today) }.count
        everyoneCount = entries.count
        noReplyCount = entries.filter { PeopleFilter.noReply.matches($0.person, today: today) }.count
        groupCounts = entries.reduce(into: [:]) { counts, entry in
            if let id = entry.person.groupID { counts[id, default: 0] += 1 }
        }
    }

    public func sections(_ filter: PeopleFilter, search: String = "") -> [PeopleSection] {
        let words = Self.words(search)
        if !search.allSatisfy(\.isWhitespace) && words.isEmpty { return [] }
        let filtered = dueSorted.filter { entry in
            if !words.isEmpty { return words.allSatisfy { word in entry.searchWords.contains { $0.hasPrefix(word) } } }
            return filter.matches(entry.person, today: today)
        }
        var sections: [DueSection: [Person]] = [:]
        for entry in filtered {
            let section: DueSection
            if let due = entry.person.followUp {
                let days = due.days(until: today)
                if days > 0 { section = .waiting }
                else if days == 0 { section = .today }
                else if days >= -14 { section = .nextTwoWeeks }
                else { section = .later }
            } else {
                section = entry.person.isQuiet ? .quiet : .noDate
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
        case .today, .due: return todayCount
        case .upcoming: return upcomingCount
        case .everyone: return everyoneCount
        case .noReply: return noReplyCount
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
