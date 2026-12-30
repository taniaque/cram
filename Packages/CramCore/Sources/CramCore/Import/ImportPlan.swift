import Foundation

public struct ImportPlan: Sendable {
    public private(set) var items: [Item]

    public struct Item: Identifiable, Sendable {
        public let id: Int
        public let candidate: ImportCandidate
        public let outcome: Outcome
    }

    public enum Outcome: Hashable, Sendable {
        case new
        case same(Person.ID)
        case perhaps(Person.ID)
        case unchanged(Person.ID)
    }

    public enum Decision: Sendable {
        case add, merge(Person.ID), skip
    }

    public init(candidates: [ImportCandidate], existing: [Person]) {
        let index = PersonIndex(existing: existing)
        let candidates = CandidateDedup.deduplicated(candidates)
        items = candidates.enumerated().map { position, candidate in
            Item(id: position, candidate: candidate, outcome: index.outcome(for: candidate))
        }
    }

    /// The people to save. Items without a decision use the default: new adds, same merges, perhaps and unchanged skip.
    public func apply(_ decisions: [Int: Decision], existing: [Person], now: Date) -> [Person] {
        var activeByID: [Person.ID: Person] = [:]
        for person in existing where person.deleted == nil {
            if activeByID[person.id] == nil { activeByID[person.id] = person }
        }

        var updates: [Person.ID: Person] = [:]
        var additions: [Person] = []
        for item in items {
            let decision = decisions[item.id] ?? Self.defaultDecision(for: item.outcome)
            switch decision {
            case .add:
                additions.append(Self.newPerson(from: item.candidate, now: now))
            case .merge(let id):
                guard let original = activeByID[id] else { continue }
                let current = updates[id] ?? original
                let merged = Self.merging(item.candidate, into: current, now: now)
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
        Person(
            name: candidate.name,
            role: candidate.role,
            organisation: candidate.organisation,
            emails: ImportKeys.uniqueValues(candidate.emails) { ImportKeys.emailKey($0) },
            phones: ImportKeys.uniqueValues(candidate.phones) { ImportKeys.phoneKey($0) },
            linkedIn: candidate.linkedIn,
            created: now,
            modified: now
        )
    }

    private static func merging(_ candidate: ImportCandidate, into person: Person, now: Date) -> Person {
        var result = person
        if ImportKeys.isBlank(result.name), !ImportKeys.isBlank(candidate.name) { result.name = candidate.name }
        if ImportKeys.isBlank(result.role), !ImportKeys.isBlank(candidate.role) { result.role = candidate.role }
        if ImportKeys.isBlank(result.organisation), !ImportKeys.isBlank(candidate.organisation) {
            result.organisation = candidate.organisation
        }
        if ImportKeys.isBlank(result.linkedIn), !ImportKeys.isBlank(candidate.linkedIn) { result.linkedIn = candidate.linkedIn }
        ImportKeys.appendUnique(candidate.emails, to: &result.emails) { ImportKeys.emailKey($0) }
        ImportKeys.appendUnique(candidate.phones, to: &result.phones) { ImportKeys.phoneKey($0) }
        if result != person { result.modified = now }
        return result
    }
}
