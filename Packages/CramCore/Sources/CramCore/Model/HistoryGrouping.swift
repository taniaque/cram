import Foundation

/// A run of history entries. Only years before the current one need a heading.
public struct HistorySection: Hashable, Sendable {
    public let year: Int?
    public private(set) var entries: [Interaction]

    init(year: Int?, entries: [Interaction]) {
        self.year = year
        self.entries = entries
    }
}

public enum HistoryGrouping {
    public static func sections(_ history: [Interaction], today: CalendarDay) -> [HistorySection] {
        var sections: [HistorySection] = []
        for entry in history {
            let year = entry.day.year == today.year ? nil : entry.day.year
            if let last = sections.last, last.year == year {
                let index = sections.count - 1
                sections[index] = HistorySection(year: year, entries: last.entries + [entry])
            } else {
                sections.append(HistorySection(year: year, entries: [entry]))
            }
        }
        return sections
    }
}
