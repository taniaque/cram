import Foundation

/// Gives every person whose follow-up day has passed a new day, spread over the two weeks from today.
public enum CatchUp {
    /// The new day for each of them in `people`, keyed by id. `people` is everyone living;
    /// only those whose follow-up is before `today` get a day. The days on offer are
    /// `today` and the thirteen days after it, minus the days `isWeekend` marks, or all fourteen
    /// when that leaves none. The longest waiting goes first, ties by name then id, and each one
    /// takes the offered day with the fewest follow-ups already on it, the earliest of equals.
    public static func days(
        for people: [Person], today: CalendarDay, isWeekend: (CalendarDay) -> Bool
    ) -> [Person.ID: CalendarDay] {
        let living = people.filter { $0.deleted == nil }
        let passed = living.compactMap { person -> (Person, CalendarDay)? in
            guard let followUp = person.followUp, followUp < today else { return nil }
            return (person, followUp)
        }
        let ordered = passed.sorted { a, b in
            if a.1 != b.1 { return a.1 < b.1 }
            let comparison = Text.compare(a.0.name, b.0.name)
            if comparison != .orderedSame { return comparison == .orderedAscending }
            return a.0.id.uuidString < b.0.id.uuidString
        }
        let all = (0..<14).map { today.adding(days: $0) }
        let offered = all.filter { !isWeekend($0) }
        let daysOnOffer = offered.isEmpty ? all : offered
        var counts: [CalendarDay: Int] = [:]
        for person in living {
            if let followUp = person.followUp { counts[followUp, default: 0] += 1 }
        }
        var result: [Person.ID: CalendarDay] = [:]
        for (person, _) in ordered {
            guard let day = daysOnOffer.min(by: { a, b in
                (counts[a, default: 0], a) < (counts[b, default: 0], b)
            }) else { continue }
            result[person.id] = day
            counts[day, default: 0] += 1
        }
        return result
    }
}

extension Library {
    /// Sets each person's follow-up to their day in `days`. Unknown and deleted ids are ignored,
    /// and nothing else about the people changes.
    public mutating func setFollowUps(_ days: [Person.ID: CalendarDay], now: Date) {
        for (id, day) in days {
            setFollowUp(day, for: id, now: now)
        }
    }
}
