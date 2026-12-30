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
    /// Days from `today` on, earliest first, follow-ups and birthdays together; on one day the
    /// follow-up comes first. `today` only counts while it is before `hour`.
    public static func plan(_ people: [Person], today: CalendarDay, currentHour: Int, hour: Int = 9, limit: Int = 60) -> [Reminder] {
        let due = people.compactMap { person -> (person: Person, day: CalendarDay)? in
            guard person.deleted == nil, let followUp = person.followUp else { return nil }
            return (person, followUp)
        }
        var followUps: [CalendarDay: [Person]] = [:]
        for entry in due where entry.day > today || (entry.day == today && currentHour < hour) {
            followUps[entry.day, default: []].append(entry.person)
        }
        var birthdays: [CalendarDay: [BirthdayEntry]] = [:]
        for entry in Birthdays.all(people) {
            let next = entry.birthday.next(from: today)
            // An expected baby has no birthday yet, and the day of birth itself (age 0) neither.
            if let age = entry.birthday.turning(on: next), age == 0 { continue }
            if next > today || (next == today && currentHour < hour) {
                birthdays[next, default: []].append(entry)
            }
        }
        var reminders: [Reminder] = []
        for day in Set(followUps.keys).union(birthdays.keys).sorted() {
            if let waiting = followUps[day] {
                reminders.append(reminder(for: waiting, on: day, hour: hour))
            }
            if let entries = birthdays[day] {
                reminders.append(birthdayReminder(for: entries, on: day, hour: hour))
            }
        }
        reminders = Array(reminders.prefix(max(0, limit)))
        // The sentence about late people stays with the first follow-up reminder, never a birthday.
        if let firstIndex = reminders.firstIndex(where: { $0.id.hasPrefix("followup-") }) {
            let first = reminders[firstIndex]
            let lateCount = due.filter { entry in
                entry.day < first.day && (entry.day < today || currentHour >= hour)
            }.count
            if lateCount > 0 {
                let late = lateCount == 1 ? "1 other is late." : "\(lateCount) others are late."
                let body = first.body.isEmpty ? late : first.body + " " + late
                reminders[firstIndex] = Reminder(
                    id: first.id, day: first.day, hour: first.hour,
                    title: first.title, body: body, people: first.people)
            }
        }
        return reminders
    }

    /// Any follow-up or birthday among the living; stops at the first.
    public static func hasSomethingToRemember(_ people: [Person]) -> Bool {
        if people.contains(where: { $0.deleted == nil && ($0.followUp != nil || $0.birthday != nil) }) {
            return true
        }
        return !Birthdays.all(people).isEmpty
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

    /// One notification per day for birthdays too, with only the next birthday of each entry.
    private static func birthdayReminder(for entries: [BirthdayEntry], on day: CalendarDay, hour: Int) -> Reminder {
        let sorted = entries.sorted { Text.compare($0.name, $1.name) == .orderedAscending }
        let title: String
        if sorted.count == 1 {
            title = birthdayTitle(sorted[0], on: day)
        } else if sorted.count == 2 {
            title = "\(firstName(sorted[0].name)) and \(firstName(sorted[1].name)) have birthdays today"
        } else {
            let others = sorted.count - 2
            let tail = others == 1 ? "1 other" : "\(others) others"
            title = "\(firstName(sorted[0].name)), \(firstName(sorted[1].name)) and \(tail) have birthdays today"
        }
        let body: String
        if sorted.count == 1, let only = sorted.first {
            body = birthdayBody(only)
        } else {
            let names = sorted.map(\.name)
            let shown = names.prefix(5).joined(separator: ", ")
            body = names.count > 5 ? "\(shown) and \(names.count - 5) more" : shown
        }
        return Reminder(
            id: "birthday-\(day)", day: day, hour: hour, title: title, body: body,
            people: sorted.map { $0.person.id })
    }

    /// "Leo turns 2 today", or "Leo has a birthday today" without a year. A contact is named in full.
    private static func birthdayTitle(_ entry: BirthdayEntry, on day: CalendarDay) -> String {
        if let age = entry.birthday.turning(on: day) {
            return "\(entry.name) turns \(age) today"
        }
        return "\(entry.name) has a birthday today"
    }

    /// The relation as in FamilyText, with the page's name in full: "Amina Okello's child." A name
    /// that ends in s gets only the apostrophe, and a sibling reads "brother or sister".
    private static func birthdayBody(_ entry: BirthdayEntry) -> String {
        guard let member = entry.member else { return soloBody(entry.person) }
        if member.relation == .sibling { return "brother or sister." }
        let name = entry.person.name
        let apostrophe = name.lowercased().hasSuffix("s") ? "'" : "'s"
        return "\(name)\(apostrophe) \(member.relation.rawValue)."
    }

    private static func firstName(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? name
    }

    /// Only the role and organisation. A reminder can be read on a locked screen, so it never
    /// holds text from a note.
    private static func soloBody(_ person: Person) -> String {
        let place = [person.role, person.organisation].filter { !$0.isEmpty }.joined(separator: ", ")
        return place.isEmpty ? "" : "\(place)."
    }
}
