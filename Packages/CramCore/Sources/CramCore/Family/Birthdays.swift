import Foundation

/// One birthday in the network: a contact's own, or a family member who is no contact, like a baby.
public struct BirthdayEntry: Hashable, Sendable {
    /// Whose page opens.
    public let person: Person
    /// Nil when it is the contact's own birthday.
    public let member: FamilyMember?
    public let name: String
    public let birthday: Birthday

    public init(person: Person, member: FamilyMember?, name: String, birthday: Birthday) {
        self.person = person
        self.member = member
        self.name = name
        self.birthday = birthday
    }
}

public enum Birthdays {
    /// Living contacts with a birthday of their own, and members with a stored birthday whose
    /// contact is living but has none of their own, or no living contact at all. The same baby
    /// typed on the pages of two partners, or stored for the same linked contact on two pages,
    /// counts once, with the person whose name sorts first.
    public static func all(_ people: [Person]) -> [BirthdayEntry] {
        let living = people.filter { $0.deleted == nil }
        let livingByID = Dictionary(living.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var entries: [BirthdayEntry] = []
        for person in living where !person.isQuiet {
            if let birthday = person.birthday {
                entries.append(BirthdayEntry(
                    person: person, member: nil, name: person.name, birthday: birthday))
            }
        }
        // A partner link is stored on either side; file both directions as one pair.
        var partnerPairs = Set<[Person.ID]>()
        for person in living {
            for member in person.family where member.relation == .partner {
                guard let personID = member.personID else { continue }
                partnerPairs.insert(Self.pair(person.id, personID))
            }
        }
        func partners(_ first: Person.ID, _ second: Person.ID) -> Bool {
            partnerPairs.contains(Self.pair(first, second))
        }
        var members: [BirthdayEntry] = []
        // A linked contact with a birthday of their own counts as a contact, not as a member.
        var linkedWithBirthday: Set<Person.ID> = []
        for person in living {
            for member in person.family {
                guard let personID = member.personID, let contact = livingByID[personID] else { continue }
                // A quiet contact's own or stored birthday is never suggested, on either page.
                if contact.isQuiet { linkedWithBirthday.insert(personID) }
                if contact.birthday != nil { linkedWithBirthday.insert(personID) }
            }
        }
        for person in living where !person.isQuiet {
            for member in person.family {
                guard let birthday = member.birthday else { continue }
                if let personID = member.personID, linkedWithBirthday.contains(personID) { continue }
                members.append(BirthdayEntry(
                    person: person, member: member, name: member.name, birthday: birthday))
            }
        }
        // The same baby on both partners' pages, or stored for the same linked contact on two
        // pages, counts once, under the name that sorts first.
        var unique: [BirthdayEntry] = []
        // Only names on the same day of the year are compared, so a large library stays quick.
        var positions: [Int: [Int]] = [:]
        for entry in members {
            let day = entry.birthday.month * 100 + entry.birthday.day
            let twin = positions[day, default: []].first { position in
                let other = unique[position]
                guard !entry.name.isEmpty && Text.folded(other.name) == Text.folded(entry.name)
                else { return false }
                if let first = other.member?.personID, let second = entry.member?.personID, first == second {
                    return Self.compatible(other.birthday, entry.birthday)
                }
                return partners(other.person.id, entry.person.id)
                    && Self.compatible(other.birthday, entry.birthday)
            }
            if let twin {
                let current = unique[twin]
                if current.birthday.year == nil && entry.birthday.year != nil {
                    unique[twin] = entry
                } else if current.birthday.year == entry.birthday.year,
                          Text.compare(entry.person.name, current.person.name) == .orderedAscending {
                    unique[twin] = entry
                }
            } else {
                positions[day, default: []].append(unique.count)
                unique.append(entry)
            }
        }
        return (entries + unique).sorted {
            Text.compare($0.name, $1.name) == .orderedAscending
        }
    }

    /// For the person's page, the date first: "3 November, 40 years old", without a year
    /// "3 November". From tomorrow to 30 days ahead the weekday: "Saturday 9 January, turns 41",
    /// or "Tomorrow, turns 41" / "Today, turns 41", without a year without the age.
    public static func line(
        _ birthday: Birthday, today: CalendarDay, locale: Locale = DueText.english
    ) -> String {
        let next = birthday.next(from: today)
        let days = today.days(until: next)
        // The age reached on the next birthday; 0 is the day of birth itself, which says nothing yet.
        let turns = birthday.turning(on: next).flatMap { $0 > 0 ? $0 : nil }
        if days == 0 {
            return turns.map { "Today, turns \($0)" } ?? "Today"
        }
        if days == 1 {
            return turns.map { "Tomorrow, turns \($0)" } ?? "Tomorrow"
        }
        if days <= 30 {
            let when = DueText.dateWithWeekday(next, today: today, locale: locale)
            return turns.map { "\(when), turns \($0)" } ?? when
        }
        // Far away the date is written as it is, so 29 February stays 29 February.
        if let written = CalendarDay(year: 2000, month: birthday.month, day: birthday.day) {
            let date = FamilyText.date(written, locale)
            if let age = birthday.turning(on: today), age > 0 {
                return "\(date), \(age) years old"
            }
            return date
        }
        return DueText.date(next, today: today, locale: locale)
    }

    /// For a row in the list: "Turns 41 today" or "Birthday today" for a contact,
    /// "Leo turns 2 today" or "Leo's birthday" for a member.
    public static func today(_ entry: BirthdayEntry, today: CalendarDay) -> String {
        let age = entry.birthday.turning(on: today)
        if entry.member != nil {
            if let age { return "\(entry.name) turns \(age) today" }
            let apostrophe = entry.name.lowercased().hasSuffix("s") ? "'" : "'s"
            return "\(entry.name)\(apostrophe) birthday"
        }
        if let age { return "Turns \(age) today" }
        return "Birthday today"
    }

    /// A birthday whose year lies in the future has not come yet, and the day of birth itself
    /// (age 0) does not count either.
    static func hasCome(_ birthday: Birthday, on day: CalendarDay) -> Bool {
        guard let year = birthday.year,
              let born = CalendarDay(year: year, month: birthday.month, day: birthday.day)
        else { return true }
        return born < day
    }

    /// The member's relation with the page's name in full, as in the reminder body:
    /// "Amina Okello's child". A name that ends in s gets only the apostrophe.
    static func memberDetail(_ entry: BirthdayEntry) -> String {
        guard let member = entry.member else { return "" }
        let relation = member.relation == .sibling ? "brother or sister" : member.relation.rawValue
        let name = entry.person.name
        let apostrophe = name.lowercased().hasSuffix("s") ? "'" : "'s"
        return "\(name)\(apostrophe) \(relation)"
    }

    /// "Leo turns 2 today", or "Leo has a birthday today" without a year, as in the reminder title.
    static func title(_ entry: BirthdayEntry, on day: CalendarDay) -> String {
        if let age = entry.birthday.turning(on: day) {
            return "\(entry.name) turns \(age) today"
        }
        return "\(entry.name) has a birthday today"
    }

    /// A missing year contradicts nothing; a different day or a different known year does.
    private static func compatible(_ first: Birthday, _ second: Birthday) -> Bool {
        guard first.month == second.month, first.day == second.day else { return false }
        return first.year == nil || second.year == nil || first.year == second.year
    }

    private static func pair(_ first: Person.ID, _ second: Person.ID) -> [Person.ID] {
        [first, second].sorted { $0.uuidString < $1.uuidString }
    }
}
