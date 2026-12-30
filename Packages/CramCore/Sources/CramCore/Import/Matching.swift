import Foundation

/// One way an imported candidate and an existing person can be filed under the same key.
enum MatchKey: Hashable {
    case email(String)
    case profile(String)
    case phone(surname: String, lastNineDigits: String)
    case name(String)
    case nameOrganisation(name: String, organisation: String)
    case surnameOrganisationInitial(surname: String, organisation: String, initial: Character)
    /// People whose first name is only that initial, so a longer first name does not match them by initial alone.
    case surnameOrganisationSingleInitial(surname: String, organisation: String, initial: Character)
    case surnameOrganisationFirstName(surname: String, organisation: String)
}

/// The normalised pieces of a name and organisation that match keys are built from.
struct NameParts {
    let name: String
    let surname: String
    let first: String
    let organisation: String

    init(name: String, organisation: String) {
        self.name = ImportKeys.nameKey(name)
        let words = self.name.split(separator: " ")
        surname = words.last.map(String.init) ?? ""
        first = words.first.map(String.init) ?? ""
        self.organisation = ImportKeys.organisationKey(organisation)
    }
}

/// The email and phone keys for one contact list; phone keys also need the surname.
private func emailKeys(_ emails: [String]) -> [MatchKey] {
    emails.compactMap { key in
        let email = ImportKeys.emailKey(key)
        return email.isEmpty ? nil : .email(email)
    }
}

private func phoneKeys(_ phones: [String], surname: String) -> [MatchKey] {
    guard !surname.isEmpty else { return [] }
    return phones.compactMap { phone in
        let digits = ImportKeys.phoneDigits(phone)
        return digits.count >= 9 ? .phone(surname: surname, lastNineDigits: String(digits.suffix(9))) : nil
    }
}

/// The existing people, filed under every key a candidate might share with them.
struct PersonIndex {
    private typealias Entry = (firstName: String, position: Int)
    private typealias Match = (position: Int, strength: Int)

    private let existing: [Person]
    private var entries: [MatchKey: [Entry]] = [:]

    init(existing: [Person]) {
        self.existing = existing
        for (position, person) in existing.enumerated() where person.deleted == nil {
            let parts = NameParts(name: person.name, organisation: person.organisation)
            let entry: Entry = (parts.first, position)
            var keys = emailKeys(person.emails) + phoneKeys(person.phones, surname: parts.surname)
            let profile = ImportKeys.linkedInKey(person.linkedIn)
            if !profile.isEmpty { keys.append(.profile(profile)) }
            if !parts.name.isEmpty {
                keys.append(.name(parts.name))
                if !parts.organisation.isEmpty {
                    keys.append(.nameOrganisation(name: parts.name, organisation: parts.organisation))
                }
            }
            if !parts.surname.isEmpty, !parts.organisation.isEmpty {
                let base = (parts.surname, parts.organisation)
                if let initial = parts.first.first {
                    keys.append(.surnameOrganisationInitial(surname: base.0, organisation: base.1, initial: initial))
                    if parts.first.count == 1 {
                        keys.append(.surnameOrganisationSingleInitial(surname: base.0, organisation: base.1, initial: initial))
                    }
                }
                if parts.first.count >= 3 {
                    keys.append(.surnameOrganisationFirstName(surname: base.0, organisation: base.1))
                }
            }
            for key in keys { entries[key, default: []].append(entry) }
        }
    }

    /// Decides what one imported candidate is. The rules apply in this order, strongest first:
    /// certain — a shared email (40) or LinkedIn profile (30) with compatible names, a shared surname
    /// and phone number with fitting first names (20), a shared name and organisation (10); perhaps — a shared surname and
    /// phone number, as in a family with one home phone (30), a shared name (20), a shared
    /// surname, organisation and first initial (10), a shared surname and organisation with prefix first
    /// names (10). Several certain matches make the best one a perhaps; ties go to the stronger rule, then the earlier person.
    func outcome(for candidate: ImportCandidate) -> ImportPlan.Outcome {
        let parts = NameParts(name: candidate.name, organisation: candidate.organisation)
        var certain: [Person.ID: Match] = [:]
        var possible: [Person.ID: Match] = [:]

        for key in emailKeys(candidate.emails) {
            record(&certain, key, strength: 40) { ImportKeys.namesCouldMatch($0.name, candidate.name) }
        }
        let profile = ImportKeys.linkedInKey(candidate.linkedIn)
        if !profile.isEmpty {
            record(&certain, .profile(profile), strength: 30) { ImportKeys.namesCouldMatch($0.name, candidate.name) }
        }
        for key in phoneKeys(candidate.phones, surname: parts.surname) {
            for entry in entries[key] ?? [] {
                let id = existing[entry.position].id
                if ImportKeys.firstNamesFit(entry.firstName, parts.first) {
                    record(&certain, id, position: entry.position, strength: 20)
                } else {
                    record(&possible, id, position: entry.position, strength: 30)
                }
            }
        }
        if !parts.name.isEmpty, !parts.organisation.isEmpty {
            record(&certain, .nameOrganisation(name: parts.name, organisation: parts.organisation), strength: 10)
        }

        if let winner = best(certain) {
            if certain.count > 1 { return .perhaps(winner.id) }
            let person = existing[winner.match.position]
            return hasChanges(candidate, in: person) ? .same(person.id) : .unchanged(person.id)
        }

        if !parts.name.isEmpty { record(&possible, .name(parts.name), strength: 20) }
        if !parts.surname.isEmpty, !parts.organisation.isEmpty {
            let base = (parts.surname, parts.organisation)
            if let initial = parts.first.first {
                let key: MatchKey = parts.first.count == 1
                    ? .surnameOrganisationInitial(surname: base.0, organisation: base.1, initial: initial)
                    : .surnameOrganisationSingleInitial(surname: base.0, organisation: base.1, initial: initial)
                record(&possible, key, strength: 10)
            }
            if parts.first.count >= 3 {
                let key = MatchKey.surnameOrganisationFirstName(surname: base.0, organisation: base.1)
                for entry in entries[key] ?? []
                where entry.firstName.hasPrefix(parts.first) || parts.first.hasPrefix(entry.firstName) {
                    record(&possible, existing[entry.position].id, position: entry.position, strength: 10)
                }
            }
        }
        if let winner = best(possible) { return .perhaps(winner.id) }
        return .new
    }

    private func record(
        _ matches: inout [Person.ID: Match], _ key: MatchKey, strength: Int,
        accepts: (Person) -> Bool = { _ in true }
    ) {
        for entry in entries[key] ?? [] {
            let person = existing[entry.position]
            guard accepts(person) else { continue }
            record(&matches, person.id, position: entry.position, strength: strength)
        }
    }

    /// Keeps the strongest match per person; every entry for one person has the same position, so only strength matters.
    private func record(_ matches: inout [Person.ID: Match], _ id: Person.ID, position: Int, strength: Int) {
        if let current = matches[id], current.strength >= strength { return }
        matches[id] = (position, strength)
    }

    private func best(_ matches: [Person.ID: Match]) -> (id: Person.ID, match: Match)? {
        matches.min { first, second in
            first.value.strength != second.value.strength
                ? first.value.strength > second.value.strength
                : first.value.position < second.value.position
        }.map { ($0.key, $0.value) }
    }
}

/// True when the candidate would add anything to the person.
func hasChanges(_ candidate: ImportCandidate, in person: Person) -> Bool {
    if ImportKeys.isBlank(person.name), !ImportKeys.isBlank(candidate.name) { return true }
    if ImportKeys.isBlank(person.role), !ImportKeys.isBlank(candidate.role) { return true }
    if ImportKeys.isBlank(person.organisation), !ImportKeys.isBlank(candidate.organisation) { return true }
    if ImportKeys.isBlank(person.linkedIn), !ImportKeys.isBlank(candidate.linkedIn) { return true }
    let emails = Set(person.emails.map(ImportKeys.emailKey))
    if candidate.emails.contains(where: { !ImportKeys.emailKey($0).isEmpty && !emails.contains(ImportKeys.emailKey($0)) }) {
        return true
    }
    let phones = Set(person.phones.map(ImportKeys.phoneKey))
    return candidate.phones.contains(where: { !ImportKeys.phoneKey($0).isEmpty && !phones.contains(ImportKeys.phoneKey($0)) })
}

/// Groups candidates that are duplicates of each other within one file, keeping the first of each group merged with the rest.
enum CandidateDedup {
    static func deduplicated(_ candidates: [ImportCandidate]) -> [ImportCandidate] {
        guard candidates.count > 1 else { return candidates }
        var parents = Array(candidates.indices)
        var sizes = Array(repeating: 1, count: candidates.count)

        func root(_ index: Int) -> Int {
            var index = index
            while parents[index] != index {
                parents[index] = parents[parents[index]]
                index = parents[index]
            }
            return index
        }

        func union(_ first: Int, _ second: Int) {
            var firstRoot = root(first)
            var secondRoot = root(second)
            if firstRoot == secondRoot { return }
            if sizes[firstRoot] < sizes[secondRoot] { swap(&firstRoot, &secondRoot) }
            parents[secondRoot] = firstRoot
            sizes[firstRoot] += sizes[secondRoot]
        }

        // The first candidate seen under each key; a later candidate sharing the key is the same person.
        var firstSeen: [MatchKey: Int] = [:]
        func connect(_ key: MatchKey, at index: Int, where namesFit: (String, String) -> Bool) {
            guard let previous = firstSeen[key] else {
                firstSeen[key] = index
                return
            }
            if namesFit(candidates[previous].name, candidates[index].name) {
                union(previous, index)
            }
        }

        for (index, candidate) in candidates.enumerated() {
            let parts = NameParts(name: candidate.name, organisation: candidate.organisation)
            for key in emailKeys(candidate.emails) { connect(key, at: index, where: ImportKeys.namesCouldMatch) }
            let profile = ImportKeys.linkedInKey(candidate.linkedIn)
            if !profile.isEmpty { connect(.profile(profile), at: index, where: ImportKeys.namesCouldMatch) }
            if !parts.name.isEmpty, !parts.organisation.isEmpty {
                connect(.nameOrganisation(name: parts.name, organisation: parts.organisation), at: index) { _, _ in true }
            }
            for key in phoneKeys(candidate.phones, surname: parts.surname) {
                connect(key, at: index) {
                    ImportKeys.firstNamesFit(NameParts(name: $0, organisation: "").first, NameParts(name: $1, organisation: "").first)
                }
            }
        }

        var merged: [Int: ImportCandidate] = [:]
        var order: [Int] = []
        for (index, candidate) in candidates.enumerated() {
            let group = root(index)
            if var groupCandidate = merged[group] {
                groupCandidate.fill(from: candidate)
                merged[group] = groupCandidate
            } else {
                merged[group] = candidate
                order.append(group)
            }
        }
        return order.compactMap { merged[$0] }
    }
}
