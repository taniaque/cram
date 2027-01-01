import Foundation

/// One member of a person's family list: a partner who is a contact too, or a baby who is only
/// a name and a birthday. `personID` is set when the member is someone in Allies as well; `name`
/// is then the name at that moment, shown only if that person is deleted later.
public struct FamilyMember: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var relation: FamilyRelation
    public var personID: Person.ID?
    public var name: String
    public var birthday: Birthday?
    public var note: String

    public init(
        id: UUID = UUID(), relation: FamilyRelation, personID: Person.ID? = nil,
        name: String, birthday: Birthday? = nil, note: String = ""
    ) {
        self.id = id
        self.relation = relation
        self.personID = personID
        self.name = name
        self.birthday = birthday
        self.note = note
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        // An unknown word in a file reads as relative.
        relation = (try? container.decodeIfPresent(FamilyRelation.self, forKey: .relation)) ?? .relative
        personID = try container.decodeIfPresent(UUID.self, forKey: .personID)
        name = try container.decode(String.self, forKey: .name)
        // An unreadable birthday reads as nil.
        birthday = (try? container.decodeIfPresent(Birthday.self, forKey: .birthday)) ?? nil
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
    }

    private enum CodingKeys: String, CodingKey {
        case id, relation, personID, name, birthday, note
    }
}

public enum FamilyRelation: String, CaseIterable, Codable, Sendable {
    case partner, child, parent, sibling, relative

    /// Seen from the other side a child is a parent and back; the other relations stay.
    public var inverse: FamilyRelation {
        switch self {
        case .child: return .parent
        case .parent: return .child
        case .partner, .sibling, .relative: return self
        }
    }

    public var title: String {
        switch self {
        case .partner: return "Partner"
        case .child: return "Child"
        case .parent: return "Parent"
        case .sibling: return "Brother or sister"
        case .relative: return "Relative"
        }
    }

    /// An unknown word in a file reads as relative.
    public init(from decoder: any Decoder) throws {
        let box = try decoder.singleValueContainer()
        self = FamilyRelation(rawValue: try box.decode(String.self)) ?? .relative
    }
}

/// A birthday, with a year when it is known. Stored as one string, "2025-11-03" or "--11-03".
public struct Birthday: Hashable, Codable, Sendable {
    public let month: Int
    public let day: Int
    public let year: Int?

    /// Refuses dates that do not exist: 30 February, and 29 February in a year that is not a leap year.
    public init?(day: Int, month: Int, year: Int? = nil) {
        if let year, month == 2, day == 29, !Self.isLeap(year) { return nil }
        guard CalendarDay(year: year ?? 2000, month: month, day: day) != nil else { return nil }
        self.month = month
        self.day = day
        self.year = year
    }

    /// Day and month are needed. The year is dropped when missing, 1604 (what Apple writes for
    /// "no year") or before 1850.
    public init?(_ components: DateComponents) {
        guard let month = components.month, let day = components.day else { return nil }
        let year: Int?
        if let candidate = components.year, candidate != 1604, candidate >= 1850 {
            year = candidate
        } else {
            year = nil
        }
        self.init(day: day, month: month, year: year)
    }

    /// The next birthday on or after `today`; today counts. 29 February falls on 28 February in
    /// other years. A birthday that lies in the future with its year gives that very day.
    public func next(from today: CalendarDay) -> CalendarDay {
        if let year, let born = occurrence(in: year), born >= today { return born }
        if let thisYear = occurrence(in: today.year), thisYear >= today { return thisYear }
        return occurrence(in: today.year + 1) ?? today
    }

    /// The age reached on `day`, nil without a year.
    public func turning(on day: CalendarDay) -> Int? {
        guard let year else { return nil }
        var age = day.year - year
        if let birthday = occurrence(in: day.year), birthday > day { age -= 1 }
        return age
    }

    /// The birthday in `year`, moved to 28 February when 29 February does not exist there.
    private func occurrence(in year: Int) -> CalendarDay? {
        if month == 2, day == 29, !Self.isLeap(year) {
            return CalendarDay(year: year, month: 2, day: 28)
        }
        return CalendarDay(year: year, month: month, day: day)
    }

    private static func isLeap(_ year: Int) -> Bool {
        year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
    }
}

extension Birthday: CustomStringConvertible {
    public var description: String {
        func pad(_ n: Int, _ width: Int) -> String {
            let text = String(n)
            return String(repeating: "0", count: max(0, width - text.count)) + text
        }
        if let year {
            return "\(pad(year, 4))-\(pad(month, 2))-\(pad(day, 2))"
        }
        return "--\(pad(month, 2))-\(pad(day, 2))"
    }

    public init?(_ text: String) {
        if text.hasPrefix("--") {
            let parts = text.dropFirst(2).split(separator: "-", omittingEmptySubsequences: false)
            guard parts.count == 2, let month = Int(parts[0]), let day = Int(parts[1]) else { return nil }
            self.init(day: day, month: month)
        } else {
            let parts = text.split(separator: "-", omittingEmptySubsequences: false)
            guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
            self.init(day: day, month: month, year: year)
        }
    }
}

extension Birthday {
    public init(from decoder: any Decoder) throws {
        let box = try decoder.singleValueContainer()
        let text = try box.decode(String.self)
        guard let birthday = Birthday(text) else {
            throw DecodingError.dataCorruptedError(in: box, debugDescription: "Not a birthday: \(text)")
        }
        self = birthday
    }

    public func encode(to encoder: any Encoder) throws {
        var box = encoder.singleValueContainer()
        try box.encode(description)
    }
}
