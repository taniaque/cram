import Foundation

/// Someone in your network, with everything that belongs to them.
///
/// One person is one record: one file on disk now, one iCloud record later. `modified` and
/// `deleted` exist so two devices can agree on the latest version without a server.
public struct Person: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var name: String
    public var role: String
    public var organisation: String
    public var emails: [String]
    public var phones: [String]
    public var linkedIn: String
    /// An unreadable one reads as nil, and a deleted record is cleared of it.
    public var birthday: Birthday?
    /// A small square picture. An unreadable one reads as nil, and a deleted record is cleared of it.
    public var photo: Data?
    /// A person is in one group at most. The group gives their circle its colour.
    public var groupID: PersonGroup.ID?
    public var tags: [String]
    public var followUp: CalendarDay?
    /// How often to follow up, or nil when the owner has not chosen a rhythm.
    public var rhythm: Rhythm?
    /// "Don’t suggest": Allies starts nothing by itself for this person. A follow-up the owner sets
    /// still counts.
    public var isQuiet: Bool
    /// "Hide from assistants": an assistant never learns this person is in Allies. The owner sees
    /// everything as before. An unreadable one hides the person, and a deleted record is cleared of it.
    public var isPrivate: Bool
    public var caresAbout: String
    public var promised: String
    /// The family members on this person's record.
    public var family: [FamilyMember]
    /// Through whom the owner met this person, if they said so. An unreadable one reads as nil,
    /// and a deleted record is cleared of it.
    public var metThrough: PersonLink?
    /// Always newest first.
    public private(set) var history: [Interaction]
    public var created: Date
    public var modified: Date
    /// Set when the person was deleted. Kept so a later sync does not bring them back.
    public var deleted: Date?

    public init(
        id: UUID = UUID(), name: String, role: String = "", organisation: String = "",
        emails: [String] = [], phones: [String] = [], linkedIn: String = "",
        birthday: Birthday? = nil, photo: Data? = nil,
        groupID: PersonGroup.ID? = nil, tags: [String] = [], followUp: CalendarDay? = nil,
        rhythm: Rhythm? = nil,
        isQuiet: Bool = false, isPrivate: Bool = false,
        caresAbout: String = "", promised: String = "", family: [FamilyMember] = [],
        metThrough: PersonLink? = nil,
        history: [Interaction] = [],
        created: Date = Date(), modified: Date? = nil, deleted: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.role = role
        self.organisation = organisation
        self.emails = emails
        self.phones = phones
        self.linkedIn = linkedIn
        self.birthday = birthday
        self.photo = photo
        self.groupID = groupID
        self.tags = tags
        self.followUp = followUp
        self.rhythm = rhythm
        self.isQuiet = isQuiet
        self.isPrivate = isPrivate
        self.caresAbout = caresAbout
        self.promised = promised
        self.family = family
        self.metThrough = metThrough
        self.history = history.sorted(by: Interaction.newestFirst)
        self.created = created
        self.modified = modified ?? created
        self.deleted = deleted
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        role = try container.decodeIfPresent(String.self, forKey: .role) ?? ""
        organisation = try container.decodeIfPresent(String.self, forKey: .organisation) ?? ""
        emails = try container.decodeIfPresent([String].self, forKey: .emails) ?? []
        phones = try container.decodeIfPresent([String].self, forKey: .phones) ?? []
        linkedIn = try container.decodeIfPresent(String.self, forKey: .linkedIn) ?? ""
        // An unreadable birthday reads as nil.
        birthday = (try? container.decodeIfPresent(Birthday.self, forKey: .birthday)) ?? nil
        photo = (try? container.decodeIfPresent(Data.self, forKey: .photo)) ?? nil
        groupID = try container.decodeIfPresent(UUID.self, forKey: .groupID)
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        followUp = try container.decodeIfPresent(CalendarDay.self, forKey: .followUp)
        // A rhythm in words we do not know means no rhythm, never an unreadable record.
        rhythm = (try? container.decodeIfPresent(Rhythm.self, forKey: .rhythm)) ?? nil
        isQuiet = (try? container.decodeIfPresent(Bool.self, forKey: .isQuiet)) ?? false
        isPrivate = container.contains(.isPrivate) && (try? container.decode(Bool.self, forKey: .isPrivate)) != false
        caresAbout = try container.decodeIfPresent(String.self, forKey: .caresAbout) ?? ""
        promised = try container.decodeIfPresent(String.self, forKey: .promised) ?? ""
        // A missing list reads as []; one damaged member is skipped, never fatal.
        family = (try? container.decode([LossyFamilyMember].self, forKey: .family))?.compactMap(\.member) ?? []
        // An unreadable link reads as nil.
        metThrough = try? container.decodeIfPresent(PersonLink.self, forKey: .metThrough)
        let decodedHistory = try container.decodeIfPresent([Interaction].self, forKey: .history) ?? []
        history = decodedHistory.sorted(by: Interaction.newestFirst)
        let decodedCreated = try container.decodeIfPresent(Date.self, forKey: .created)
        let decodedModified = try container.decodeIfPresent(Date.self, forKey: .modified)
        let fallback = decodedModified ?? decodedCreated ?? Date(timeIntervalSince1970: 0)
        created = decodedCreated ?? fallback
        modified = decodedModified ?? fallback
        deleted = try container.decodeIfPresent(Date.self, forKey: .deleted)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, role, organisation, emails, phones, linkedIn, birthday, photo, groupID, tags, followUp
        case isQuiet = "quiet"
        case isPrivate = "private"
        case rhythm, caresAbout, promised, family, metThrough, history, created, modified, deleted
    }

    public var initials: String { Initials.from(name) }

    /// The name to use in "What happened with Amina?".
    public var firstName: String { name.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? name }

    public var lastInteraction: Interaction? { history.first }

    /// Since when they have not answered: the first day of the newest entries that got no reply.
    /// Nil as soon as anything else has happened after them.
    public var noReplySince: CalendarDay? {
        guard history.first?.noReply == true else { return nil }
        return history.prefix { $0.noReply }.map(\.day).min()
    }

    /// Adds an entry, or replaces the one with the same id.
    public mutating func record(_ interaction: Interaction) {
        history.removeAll { $0.id == interaction.id }
        history.append(interaction)
        history.sort(by: Interaction.newestFirst)
    }

    public mutating func removeInteraction(_ id: Interaction.ID) {
        history.removeAll { $0.id == id }
    }
}

/// Somebody in Allies, or only a name: the name is the one at that moment and is shown only when
/// the person is gone.
public struct PersonLink: Hashable, Codable, Sendable {
    public var personID: Person.ID?
    public var name: String

    public init(personID: Person.ID? = nil, name: String) {
        self.personID = personID
        self.name = name
    }
}

/// One entry in a person's history.
public struct Interaction: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var day: CalendarDay
    public var text: String
    public var kind: InteractionKind
    /// True once you have corrected the type, so editing the text never changes it again.
    public var kindIsChosen: Bool
    /// Orders entries made on the same day.
    public var created: Date
    /// The others this entry introduces, empty by default. The page where the note was written
    /// links to everyone; each of them links back to the page only.
    public var introduced: [PersonLink]
    /// No answer came to this. It is kept for this person only, not for others the entry names.
    public var noReply: Bool

    public init(
        id: UUID = UUID(), day: CalendarDay, text: String, kind: InteractionKind,
        kindIsChosen: Bool = false, created: Date = Date(), introduced: [PersonLink] = [],
        noReply: Bool = false
    ) {
        self.id = id
        self.day = day
        self.text = text
        self.kind = kind
        self.kindIsChosen = kindIsChosen
        self.created = created
        self.introduced = introduced
        self.noReply = noReply
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        day = try container.decode(CalendarDay.self, forKey: .day)
        text = try container.decode(String.self, forKey: .text)
        kind = try container.decodeIfPresent(String.self, forKey: .kind)
            .flatMap(InteractionKind.init(rawValue:)) ?? .note
        kindIsChosen = try container.decodeIfPresent(Bool.self, forKey: .kindIsChosen) ?? false
        created = try container.decodeIfPresent(Date.self, forKey: .created)
            ?? Date(timeIntervalSince1970: 0)
        introduced = (try? container.decodeIfPresent([LossyPersonLink].self, forKey: .introduced))?.compactMap(\.link) ?? []
        noReply = (try? container.decodeIfPresent(Bool.self, forKey: .noReply)) ?? false
    }

    private enum CodingKeys: String, CodingKey {
        case id, day, text, kind, kindIsChosen, created, introduced, noReply
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(day, forKey: .day)
        try container.encode(text, forKey: .text)
        try container.encode(kind, forKey: .kind)
        try container.encode(kindIsChosen, forKey: .kindIsChosen)
        try container.encode(created, forKey: .created)
        // Written only when not empty, so an ordinary note keeps its old shape.
        if !introduced.isEmpty { try container.encode(introduced, forKey: .introduced) }
        if noReply { try container.encode(noReply, forKey: .noReply) }
    }

    static func newestFirst(_ a: Interaction, _ b: Interaction) -> Bool {
        (a.day, a.created, a.id.uuidString) > (b.day, b.created, b.id.uuidString)
    }
}

public enum InteractionKind: String, CaseIterable, Codable, Sendable {
    case call, meal, email, meeting, note
}

public struct PersonGroup: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var name: String
    public var colour: GroupColour
    /// Position in the sidebar.
    public var order: Int
    public var modified: Date
    public var deleted: Date?

    public init(
        id: UUID = UUID(), name: String, colour: GroupColour, order: Int = 0,
        modified: Date = Date(), deleted: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.colour = colour
        self.order = order
        self.modified = modified
        self.deleted = deleted
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        colour = try container.decodeIfPresent(String.self, forKey: .colour)
            .flatMap(GroupColour.init(rawValue:)) ?? .slate
        order = try container.decodeIfPresent(Int.self, forKey: .order) ?? 0
        modified = try container.decodeIfPresent(Date.self, forKey: .modified)
            ?? Date(timeIntervalSince1970: 0)
        deleted = try container.decodeIfPresent(Date.self, forKey: .deleted)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, colour, order, modified, deleted
    }
}

/// Named rather than stored as numbers, so light and dark mode can each use a tuned shade.
public enum GroupColour: String, CaseIterable, Codable, Sendable {
    case violet, teal, coral, blue, green, amber, rose, slate
}

/// One member of a family list that may be damaged: a bad member decodes to nil and is skipped.
private struct LossyFamilyMember: Decodable {
    let member: FamilyMember?

    init(from decoder: any Decoder) throws {
        member = try? FamilyMember(from: decoder)
    }
}

/// One link in an introduction that may be damaged: a bad link decodes to nil and is skipped.
private struct LossyPersonLink: Decodable {
    let link: PersonLink?

    init(from decoder: any Decoder) throws {
        link = try? PersonLink(from: decoder)
    }
}
