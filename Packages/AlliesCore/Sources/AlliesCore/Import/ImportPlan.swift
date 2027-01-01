import Foundation

/// A person as read from an import file, before matching against the library.
public struct ImportCandidate: Hashable, Sendable {
    public var name: String
    public var role: String
    public var organisation: String
    public var emails: [String]
    public var phones: [String]
    public var linkedIn: String
    public var birthday: Birthday?
    public var photo: Data?

    public init(
        name: String, role: String = "", organisation: String = "",
        emails: [String] = [], phones: [String] = [], linkedIn: String = "",
        birthday: Birthday? = nil, photo: Data? = nil
    ) {
        self.name = name
        self.role = role
        self.organisation = organisation
        self.emails = emails
        self.phones = phones
        self.linkedIn = linkedIn
        self.birthday = birthday
        self.photo = photo
    }
}

public struct ImportPlan: Sendable {
    public private(set) var items: [Item]

    public struct Item: Identifiable, Sendable {
        public let id: Int
        public let candidate: ImportCandidate
        public let outcome: Outcome
        /// How many entries of the file were joined into this one, 1 when nothing was joined.
        public let entries: Int
    }

    public enum Outcome: Hashable, Sendable {
        case new
        case same(Person.ID)
        case perhaps(Person.ID)
        case unchanged(Person.ID)
    }

    public enum Decision: Equatable, Sendable {
        case add, merge(Person.ID, useFileDetails: Bool = false), skip
    }

    /// Which of the four fields the review compares differ between a candidate and a person.
    public enum Difference: Hashable, Sendable {
        case role, organisation, linkedIn, birthday
    }

    /// The fields that both fill and do not agree on, so the owner can see them and "use the file" can take them.
    public static func differences(_ candidate: ImportCandidate, _ person: Person) -> [Difference] {
        func differ(_ first: String, _ second: String) -> Bool {
            let first = first.trimmingCharacters(in: .whitespacesAndNewlines)
            let second = second.trimmingCharacters(in: .whitespacesAndNewlines)
            return !first.isEmpty && !second.isEmpty && first != second
        }
        var result: [Difference] = []
        if differ(candidate.role, person.role) { result.append(.role) }
        if differ(candidate.organisation, person.organisation) { result.append(.organisation) }
        if ImportKeys.linkedInProfilesConflict(person.linkedIn, candidate.linkedIn) {
            result.append(.linkedIn)
        }
        if let birthday = candidate.birthday, person.birthday != nil, person.birthday != birthday {
            result.append(.birthday)
        }
        return result
    }

    public init(candidates: [ImportCandidate], existing: [Person]) {
        let index = PersonIndex(existing: existing)
        // No name, no person: a candidate blank after trimming is left out, whatever the source.
        let groups = CandidateDedup.deduplicated(candidates.filter { !ImportKeys.isBlank($0.name) })
        items = groups.enumerated().map { position, group in
            Item(
                id: position, candidate: group.candidate,
                outcome: index.outcome(for: group.candidate), entries: group.entries
            )
        }
    }

    /// The answers a review begins with. Contacts leaves everybody new out until the owner ticks them.
    public func startingDecisions(leavingNewOut: Bool) -> [Int: Decision] {
        guard leavingNewOut else { return [:] }
        return Dictionary(uniqueKeysWithValues: items.filter { $0.outcome == .new }.map { ($0.id, .skip) })
    }

    /// The same rows against the library as it is now. An answer is kept where the row still says what
    /// it said, and a row the owner left out stays out. That a new row was left out from the start is
    /// no answer, so it is filled in like the others once the person is in Allies.
    public func matchedAgain(
        to existing: [Person], keeping decisions: [Int: Decision], leavingNewOut: Bool = false
    ) -> (plan: ImportPlan, decisions: [Int: Decision]) {
        let index = PersonIndex(existing: existing)
        var plan = self
        var kept: [Int: Decision] = [:]
        plan.items = items.map { item in
            let outcome = index.outcome(for: item.candidate)
            let nobodyChose = leavingNewOut && item.outcome == .new
            if let decision = decisions[item.id],
               outcome == item.outcome || (decision == .skip && !nobodyChose) {
                kept[item.id] = decision
            } else if leavingNewOut, outcome == .new {
                kept[item.id] = .skip
            }
            return Item(id: item.id, candidate: item.candidate, outcome: outcome, entries: item.entries)
        }
        return (plan, kept)
    }

    /// The people to save. Items without a decision use the default: new adds, same merges, perhaps and unchanged skip.
    public func apply(_ decisions: [Int: Decision], existing: [Person], now: Date) -> [Person] {
        let activeByID = Dictionary(
            existing.filter { $0.deleted == nil }.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var updates: [Person.ID: Person] = [:]
        var additions: [Person] = []
        for item in items {
            let decision = decisions[item.id] ?? Self.defaultDecision(for: item.outcome)
            switch decision {
            case .add:
                additions.append(Self.newPerson(from: item.candidate, now: now))
            case .merge(let id, let useFileDetails):
                guard let original = activeByID[id] else { continue }
                let current = updates[id] ?? original
                let merged = Self.merging(
                    item.candidate, into: current, useFileDetails: useFileDetails, now: now
                )
                if merged != current { updates[id] = merged }
            case .skip:
                break
            }
        }

        var result: [Person] = []
        var emitted: Set<Person.ID> = []
        for person in existing where person.deleted == nil {
            guard emitted.insert(person.id).inserted else { continue }
            if let updated = updates[person.id], updated != person {
                result.append(updated)
            }
        }
        result.append(contentsOf: additions)
        return result
    }

    private static func defaultDecision(for outcome: Outcome) -> Decision {
        switch outcome {
        case .new: .add
        case .same(let id): .merge(id)
        case .perhaps, .unchanged: .skip
        }
    }

    private static func newPerson(from candidate: ImportCandidate, now: Date) -> Person {
        var phones: [String] = []
        ImportKeys.appendNewPhones(candidate.phones, to: &phones)
        return Person(
            name: candidate.name,
            role: candidate.role,
            organisation: candidate.organisation,
            emails: ImportKeys.uniqueValues(candidate.emails) { ImportKeys.emailKey($0) },
            phones: phones,
            linkedIn: candidate.linkedIn,
            birthday: candidate.birthday,
            photo: candidate.photo,
            created: now,
            modified: now
        )
    }

    private static func merging(
        _ candidate: ImportCandidate, into person: Person, useFileDetails: Bool, now: Date
    ) -> Person {
        var result = person
        var changed = false
        // Only what the review showed as different changes, and only when it asks for the file's versions.
        if useFileDetails {
            for difference in differences(candidate, person) {
                switch difference {
                case .role: result.role = candidate.role
                case .organisation: result.organisation = candidate.organisation
                case .linkedIn: result.linkedIn = candidate.linkedIn
                case .birthday: result.birthday = candidate.birthday
                }
                changed = true
            }
        }
        if result.fill(from: candidate) { changed = true }
        if changed { result.modified = now }
        return result
    }
}
