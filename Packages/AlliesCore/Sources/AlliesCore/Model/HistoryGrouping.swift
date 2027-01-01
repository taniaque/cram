import Foundation

/// A run of history entries. Only years before the current one need a heading.
public struct HistorySection: Hashable, Sendable {
    public let year: Int?
    public internal(set) var entries: [Interaction]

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
            if let last = sections.indices.last, sections[last].year == year {
                sections[last].entries.append(entry)
            } else {
                sections.append(HistorySection(year: year, entries: [entry]))
            }
        }
        return sections
    }
}
