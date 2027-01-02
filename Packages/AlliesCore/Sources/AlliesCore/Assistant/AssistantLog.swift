import Foundation

/// One thing an assistant added. Only ids and days are kept, never the words of a note.
public struct AssistantChange: Identifiable, Hashable, Codable, Sendable {
    public struct FollowUp: Hashable, Codable, Sendable {
        public let before: CalendarDay?
        public let after: CalendarDay?

        public init(before: CalendarDay?, after: CalendarDay?) {
            self.before = before
            self.after = after
        }
    }

    public enum Kind: Hashable, Codable, Sendable {
        case added
        case note(Interaction.ID, followUp: FollowUp?)
        case followUp(FollowUp)
    }

    public let id: UUID
    public let assistant: String
    public let personID: Person.ID
    public let made: Date
    public let kind: Kind

    public init(id: UUID = UUID(), assistant: String, personID: Person.ID, made: Date, kind: Kind) {
        self.id = id
        self.assistant = assistant
        self.personID = personID
        self.made = made
        self.kind = kind
    }
}

/// What assistants did, newest first, so the owner can look at each thing and take it back.
public struct AssistantLog: Hashable, Codable, Sendable {
    public private(set) var changes: [AssistantChange]
    public private(set) var unseen: Int
    public static let limit = 100
    /// Only the newest changes are kept.
    private static let kept = 500

    public init() {
        changes = []
        unseen = 0
    }

    /// Whether enough unseen changes still stand for the owner to look at.
    public func isFull(in library: Library) -> Bool {
        guard unseen >= Self.limit else { return false }
        let standing = Set(standing(in: library).map(\.id))
        return changes.prefix(unseen).filter { standing.contains($0.id) }.count >= Self.limit
    }

    public mutating func add(_ change: AssistantChange) {
        changes.insert(change, at: 0)
        if changes.count > Self.kept { changes.removeLast(changes.count - Self.kept) }
        unseen = min(unseen + 1, changes.count)
    }

    public mutating func markSeen() {
        unseen = 0
    }

    public mutating func remove(_ id: AssistantChange.ID) {
        guard let index = changes.firstIndex(where: { $0.id == id }) else { return }
        changes.remove(at: index)
        // The unseen changes are the newest ones, so taking one back can free a place.
        if index < unseen { unseen -= 1 }
    }

    /// The owner has changed this note, so it is theirs now and is no longer offered to take back.
    public mutating func ownerChanged(_ entry: Interaction.ID) {
        for change in changes {
            guard case .note(let id, followUp: _) = change.kind, id == entry else { continue }
            remove(change.id)
        }
    }

    /// The changes that still stand in `library`, newest first.
    public func standing(in library: Library) -> [AssistantChange] {
        changes.filter { change in
            guard let person = library.person(change.personID) else { return false }
            switch change.kind {
            case .added: return true
            case .note(let id, followUp: _): return person.history.contains { $0.id == id }
            case .followUp(let followUp): return person.followUp == followUp.after
            }
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // One damaged change is left out; the rest stays.
        let decoded = (try? container.decode([LossyChange].self, forKey: .changes))?.compactMap(\..change) ?? []
        changes = Array(decoded.prefix(Self.kept))
        unseen = min(max(0, (try? container.decode(Int.self, forKey: .unseen)) ?? 0), changes.count)
    }

    private enum CodingKeys: String, CodingKey { case changes, unseen }
}

/// A change that may be damaged: an unreadable one reads as nil and is skipped, never fatal.
private struct LossyChange: Decodable {
    let change: AssistantChange?

    init(from decoder: any Decoder) throws {
        change = try? AssistantChange(from: decoder)
    }
}

extension Library {
    /// Takes back one change that still stands. Whatever the owner changed since is left alone.
    public mutating func takeBack(_ change: AssistantChange, now: Date) {
        guard let person = person(change.personID) else { return }
        switch change.kind {
        case .added:
            deletePerson(change.personID, now: now)
        case .note(let id, followUp: let followUp):
            guard person.history.contains(where: { $0.id == id }) else { return }
            deleteInteraction(id, for: change.personID, now: now)
            if let followUp, self.person(change.personID)?.followUp == followUp.after {
                setFollowUp(followUp.before, for: change.personID, now: now)
            }
        case .followUp(let followUp):
            guard person.followUp == followUp.after else { return }
            setFollowUp(followUp.before, for: change.personID, now: now)
        }
    }
}
