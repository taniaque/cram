import Foundation

/// One notification waiting for a day. There is one per day, not one per person, so a busy day does not flood the Mac.
public struct Reminder: Identifiable, Hashable, Sendable {
    /// "followup-2027-01-13", the same for the same day on every run.
    public let id: String
    public let day: CalendarDay
    public let hour: Int
    public let title: String
    public let body: String
    public let people: [Person.ID]
}

public enum ReminderPlanner {
    /// Days from `today` on, earliest first. `today` only counts while it is before `hour`.
    public static func plan(_ people: [Person], today: CalendarDay, currentHour: Int, hour: Int = 9, limit: Int = 60) -> [Reminder] {
        let due = people.compactMap { person -> (person: Person, day: CalendarDay)? in
            guard person.deleted == nil, let followUp = person.followUp else { return nil }
            return (person, followUp)
        }
        var byDay: [CalendarDay: [Person]] = [:]
        for entry in due where entry.day > today || (entry.day == today && currentHour < hour) {
            byDay[entry.day, default: []].append(entry.person)
        }
        var reminders = byDay.keys.sorted().prefix(max(0, limit)).map { day in
            reminder(for: byDay[day] ?? [], on: day, hour: hour)
        }
        if let first = reminders.first {
            let lateCount = due.filter { entry in
                entry.day < first.day && (entry.day < today || currentHour >= hour)
            }.count
            if lateCount > 0 {
                let late = lateCount == 1 ? "1 other is late." : "\(lateCount) others are late."
                let body = first.body.isEmpty ? late : first.body + " " + late
                reminders[0] = Reminder(
                    id: first.id, day: first.day, hour: first.hour,
                    title: first.title, body: body, people: first.people)
            }
        }
        return reminders
    }

    private static func reminder(for people: [Person], on day: CalendarDay, hour: Int) -> Reminder {
        let sorted = people.sorted { Text.compare($0.name, $1.name) == .orderedAscending }
        let title: String
        if sorted.count == 1 {
            title = "Follow up with \(sorted[0].name)"
        } else if sorted.count == 2 {
            title = "Follow up with \(sorted[0].firstName) and \(sorted[1].firstName)"
        } else {
            let others = sorted.count - 2
            let tail = others == 1 ? "1 other" : "\(others) others"
            title = "Follow up with \(sorted[0].firstName), \(sorted[1].firstName) and \(tail)"
        }
        let body: String
        if sorted.count == 1, let only = sorted.first {
            body = soloBody(only)
        } else {
            let names = sorted.map(\.name)
            let shown = names.prefix(5).joined(separator: ", ")
            body = names.count > 5 ? "\(shown) and \(names.count - 5) more" : shown
        }
        return Reminder(
            id: "followup-\(day)", day: day, hour: hour, title: title, body: body,
            people: sorted.map(\.id))
    }

    private static func soloBody(_ person: Person) -> String {
        var parts: [String] = []
        let place = [person.role, person.organisation].filter { !$0.isEmpty }.joined(separator: ", ")
        if !place.isEmpty { parts.append("\(place).") }
        if !person.promised.isEmpty {
            guard let last = person.promised.last else { return parts.joined(separator: " ") }
            let end = ".?!".contains(last) ? "" : "."
            parts.append("You promised: \(person.promised)\(end)")
        }
        return parts.joined(separator: " ")
    }
}
