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
    /// A person is in one group at most. The group gives their circle its colour.
    public var groupID: PersonGroup.ID?
    public var tags: [String]
    public var followUp: CalendarDay?
    public var caresAbout: String
    public var promised: String
    /// Always newest first.
    public private(set) var history: [Interaction]
    public var created: Date
    public var modified: Date
    /// Set when the person was deleted. Kept so a later sync does not bring them back.
    public var deleted: Date?

    public init(
        id: UUID = UUID(), name: String, role: String = "", organisation: String = "",
        emails: [String] = [], phones: [String] = [], linkedIn: String = "",
        groupID: PersonGroup.ID? = nil, tags: [String] = [], followUp: CalendarDay? = nil,
        caresAbout: String = "", promised: String = "", history: [Interaction] = [],
        created: Date = Date(), modified: Date? = nil, deleted: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.role = role
        self.organisation = organisation
        self.emails = emails
        self.phones = phones
        self.linkedIn = linkedIn
        self.groupID = groupID
        self.tags = tags
        self.followUp = followUp
        self.caresAbout = caresAbout
        self.promised = promised
        self.history = history.sorted(by: Interaction.newestFirst)
        self.created = created
        self.modified = modified ?? created
        self.deleted = deleted
    }

    public var initials: String { Initials.from(name) }

    /// The name to use in "What happened with Amina?".
    public var firstName: String { name.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? name }

    public var lastInteraction: Interaction? { history.first }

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

    public init(
        id: UUID = UUID(), day: CalendarDay, text: String, kind: InteractionKind,
        kindIsChosen: Bool = false, created: Date = Date()
    ) {
        self.id = id
        self.day = day
        self.text = text
        self.kind = kind
        self.kindIsChosen = kindIsChosen
        self.created = created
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
}

/// Named rather than stored as numbers, so light and dark mode can each use a tuned shade.
public enum GroupColour: String, CaseIterable, Codable, Sendable {
    case violet, teal, coral, blue, green, amber, rose, slate
}
