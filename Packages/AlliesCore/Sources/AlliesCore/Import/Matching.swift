import Foundation

/// One way an imported candidate and an existing person can be filed under the same key.
enum MatchKey: Hashable {
    case email(String)
    case profile(String)
    case phone(String)
    case name(String)
    /// First and last word of the name without a trailing suffix: a longer or shorter whole name
    /// meets here as a perhaps, never as a certain match.
    case firstAndLast(first: String, last: String)
    case nameOrganisation(name: String, organisation: String)
    /// The name without a trailing "Jr", "Sr", "II", "III" or "IV": a parent and a child meet here as a perhaps.
    case baseNameOrganisation(name: String, organisation: String)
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
    /// The name without a trailing "Jr", "Sr", "II", "III" or "IV", which may be a parent and a child.
    let baseName: String
    /// The first and last word of `baseName`, when that leaves at least two words.
    let firstAndLast: (first: String, last: String)?

    init(name: String, organisation: String) {
        self.name = ImportKeys.nameKey(name)
        let words = self.name.split(separator: " ")
        surname = words.last.map(String.init) ?? ""
        first = words.first.map(String.init) ?? ""
        self.organisation = ImportKeys.organisationKey(organisation)
        let base: [Substring]
        if words.count > 1, let last = words.last, ImportKeys.nameSuffixes.contains(String(last)) {
            base = Array(words.dropLast())
            baseName = base.joined(separator: " ")
        } else {
            base = Array(words)
            baseName = self.name
        }
        firstAndLast = base.count >= 2 ? (String(base[0]), String(base[base.count - 1])) : nil
    }
}

/// The email and phone keys for one contact list; phone keys also need the surname.
private func emailKeys(_ emails: [String]) -> [MatchKey] {
    emails.compactMap { key in
        let email = ImportKeys.emailKey(key)
        return email.isEmpty ? nil : .email(email)
    }
}

/// The last eight digits only find numbers that could be the same, with or without a country code.
/// Whether they are is for `ImportKeys.sharePhone` to say.
private func phoneKeys(_ phones: [String]) -> [MatchKey] {
    phones.compactMap { phone in
        let digits = ImportKeys.phoneKey(phone)
        return digits.count >= 8 ? .phone(String(digits.suffix(8))) : nil
    }
}

/// The existing people, filed under every key a candidate might share with them.
struct PersonIndex {
    private typealias Entry = (firstName: String, position: Int)
    private typealias Match = (position: Int, strength: Int)

    private let existing: [Person]
    private var entries: [MatchKey: [Entry]] = [:]

    init(existing people: [Person]) {
        self.existing = people.filter { $0.deleted == nil }.sorted {
            ($0.created, $0.id.uuidString) < ($1.created, $1.id.uuidString)
        }
        for (position, person) in existing.enumerated() {
            let parts = NameParts(name: person.name, organisation: person.organisation)
            let entry: Entry = (parts.first, position)
            var keys = emailKeys(person.emails) + phoneKeys(person.phones)
            let profile = ImportKeys.linkedInKey(person.linkedIn)
            if !profile.isEmpty { keys.append(.profile(profile)) }
            if !parts.name.isEmpty {
                keys.append(.name(parts.name))
                if let ends = parts.firstAndLast {
                    keys.append(.firstAndLast(first: ends.first, last: ends.last))
                }
                if !parts.organisation.isEmpty {
                    keys.append(.nameOrganisation(name: parts.name, organisation: parts.organisation))
                    keys.append(.baseNameOrganisation(name: parts.baseName, organisation: parts.organisation))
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
                if parts.first.count >= 2 {
                    keys.append(.surnameOrganisationFirstName(surname: base.0, organisation: base.1))
                }
            }
            for key in keys { entries[key, default: []].append(entry) }
        }
    }

    /// Decides what one imported candidate is. The rules apply in this order, strongest first:
    /// certain — a shared email with agreeing names (40), a shared LinkedIn profile with compatible
    /// names (30), a shared surname and phone number with fitting first names (20), a shared name and
    /// organisation without conflicting LinkedIn profiles (10); perhaps — a shared email with only
    /// the first name or only the surname in common, as after a marriage or in a couple (40), a
    /// shared LinkedIn profile with any other name (30), a shared surname and phone number, as in a
    /// family with one home phone (30), or the same first name and phone with another surname (30),
    /// a shared name (20), a shared surname, organisation and first initial (10), a shared surname
    /// and organisation with prefix first names (10), the same name and organisation but for a
    /// trailing suffix such as "Jr", which may be a parent and a child (10), or the same first and
    /// last word with a different middle or suffix, as "Paul Ashby" and "Paul Henry Ashby" (5). Several
    /// certain matches make the best one a perhaps; ties go to the stronger rule, then the oldest person and lowest id.
    func outcome(for candidate: ImportCandidate) -> ImportPlan.Outcome {
        let parts = NameParts(name: candidate.name, organisation: candidate.organisation)
        var certain: [Person.ID: Match] = [:]
        var possible: [Person.ID: Match] = [:]

        for key in emailKeys(candidate.emails) {
            record(&certain, key, strength: 40) { ImportKeys.namesAgree($0.name, candidate.name) }
            record(&possible, key, strength: 40) { ImportKeys.namesCouldMatch($0.name, candidate.name) }
        }
        let profile = ImportKeys.linkedInKey(candidate.linkedIn)
        if !profile.isEmpty {
            record(&certain, .profile(profile), strength: 30) { ImportKeys.namesCouldMatch($0.name, candidate.name) }
            // A profile belongs to one person, so with any other name the owner is asked.
            record(&possible, .profile(profile), strength: 30)
        }
        for key in phoneKeys(candidate.phones) {
            for entry in entries[key] ?? [] {
                let person = existing[entry.position]
                guard ImportKeys.sharePhone(person.phones, candidate.phones) else { continue }
                let id = person.id
                let personParts = NameParts(name: person.name, organisation: "")
                if ImportKeys.firstNamesFit(entry.firstName, parts.first) {
                    if !parts.surname.isEmpty, parts.surname == personParts.surname {
                        record(&certain, id, position: entry.position, strength: 20)
                    } else if !parts.first.isEmpty, entry.firstName == parts.first {
                        record(&possible, id, position: entry.position, strength: 30)
                    }
                } else if !parts.surname.isEmpty, parts.surname == personParts.surname {
                    record(&possible, id, position: entry.position, strength: 30)
                }
            }
        }
        if !parts.name.isEmpty, !parts.organisation.isEmpty {
            let key = MatchKey.nameOrganisation(name: parts.name, organisation: parts.organisation)
            record(&certain, key, strength: 10) {
                !ImportKeys.linkedInProfilesConflict($0.linkedIn, candidate.linkedIn)
            }
            // A different profile makes even an exact name and organisation ambiguous.
            for entry in entries[key] ?? [] where ImportKeys.linkedInProfilesConflict(
                existing[entry.position].linkedIn, candidate.linkedIn
            ) {
                record(&possible, existing[entry.position].id, position: entry.position, strength: 10)
            }
            // The same name but for a trailing suffix may be a parent and a child: a perhaps, never a merge.
            record(
                &possible,
                .baseNameOrganisation(name: parts.baseName, organisation: parts.organisation),
                strength: 10
            )
        }

        if let winner = best(certain, for: candidate) {
            if certain.count > 1 { return .perhaps(winner.id) }
            let person = existing[winner.match.position]
            // Filling a copy tells whether the candidate would add anything.
            var copy = person
            return copy.fill(from: candidate) ? .same(person.id) : .unchanged(person.id)
        }

        if !parts.name.isEmpty { record(&possible, .name(parts.name), strength: 20) }
        if let ends = parts.firstAndLast {
            let key = MatchKey.firstAndLast(first: ends.first, last: ends.last)
            for entry in entries[key] ?? [] {
                let person = existing[entry.position]
                // The very same name is already handled above, by email, phone or exact key.
                guard ImportKeys.nameKey(person.name) != parts.name else { continue }
                record(&possible, person.id, position: entry.position, strength: 5)
            }
        }
        if !parts.surname.isEmpty, !parts.organisation.isEmpty {
            let base = (parts.surname, parts.organisation)
            if let initial = parts.first.first {
                let key: MatchKey = parts.first.count == 1
                    ? .surnameOrganisationInitial(surname: base.0, organisation: base.1, initial: initial)
                    : .surnameOrganisationSingleInitial(surname: base.0, organisation: base.1, initial: initial)
                record(&possible, key, strength: 10)
            }
            if parts.first.count >= 2 {
                let key = MatchKey.surnameOrganisationFirstName(surname: base.0, organisation: base.1)
                for entry in entries[key] ?? []
                where entry.firstName.hasPrefix(parts.first) || parts.first.hasPrefix(entry.firstName) {
                    record(&possible, existing[entry.position].id, position: entry.position, strength: 10)
                }
            }
        }
        if let winner = best(possible, for: candidate) { return .perhaps(winner.id) }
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

    private func best(_ matches: [Person.ID: Match], for candidate: ImportCandidate) -> (id: Person.ID, match: Match)? {
        let parts = NameParts(name: candidate.name, organisation: candidate.organisation)
        return matches.min { first, second in
            if first.value.strength != second.value.strength {
                return first.value.strength > second.value.strength
            }
            // Among equals: the one whose name key equals the candidate's, then the same organisation
            // key, then the oldest person and lowest id.
            let firstPerson = existing[first.value.position]
            let secondPerson = existing[second.value.position]
            let firstName = ImportKeys.nameKey(firstPerson.name) == parts.name
            let secondName = ImportKeys.nameKey(secondPerson.name) == parts.name
            if firstName != secondName { return firstName }
            let firstOrganisation = ImportKeys.organisationKey(firstPerson.organisation) == parts.organisation
            let secondOrganisation = ImportKeys.organisationKey(secondPerson.organisation) == parts.organisation
            if firstOrganisation != secondOrganisation { return firstOrganisation }
            return first.value.position < second.value.position
        }.map { ($0.key, $0.value) }
    }
}

/// One candidate as it stands after joining: the first of its group merged with the rest, and how many were joined.
struct DeduplicatedCandidate {
    let candidate: ImportCandidate
    let entries: Int
}

/// Groups candidates that are duplicates of each other within one file, keeping the first of each group merged with the rest.
enum CandidateDedup {
    static func deduplicated(_ candidates: [ImportCandidate]) -> [DeduplicatedCandidate] {
        guard candidates.count > 1 else {
            return candidates.map { DeduplicatedCandidate(candidate: $0, entries: 1) }
        }
        var parents = Array(candidates.indices)
        var sizes = Array(repeating: 1, count: candidates.count)
        var profiles = candidates.map(\.linkedIn)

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
            guard firstRoot != secondRoot,
                  !ImportKeys.linkedInProfilesConflict(profiles[firstRoot], profiles[secondRoot]) else { return }
            if sizes[firstRoot] < sizes[secondRoot] { swap(&firstRoot, &secondRoot) }
            parents[secondRoot] = firstRoot
            sizes[firstRoot] += sizes[secondRoot]
            if profiles[firstRoot].isEmpty { profiles[firstRoot] = profiles[secondRoot] }
        }

        // The first candidate seen under each key; a later one sharing the key is the same person if both fit.
        var firstSeen: [MatchKey: Int] = [:]
        func connect(_ key: MatchKey, at index: Int, where fit: (ImportCandidate, ImportCandidate) -> Bool) {
            guard let previous = firstSeen[key] else {
                firstSeen[key] = index
                return
            }
            if fit(candidates[previous], candidates[index]) { union(previous, index) }
        }

        for (index, candidate) in candidates.enumerated() {
            let parts = NameParts(name: candidate.name, organisation: candidate.organisation)
            for key in emailKeys(candidate.emails) { connect(key, at: index) { ImportKeys.namesAgree($0.name, $1.name) } }
            let profile = ImportKeys.linkedInKey(candidate.linkedIn)
            if !profile.isEmpty { connect(.profile(profile), at: index) { ImportKeys.namesCouldMatch($0.name, $1.name) } }
            if !parts.name.isEmpty, !parts.organisation.isEmpty {
                connect(.nameOrganisation(name: parts.name, organisation: parts.organisation), at: index) {
                    // Two birthdays are two people, a father and a son in one company.
                    $0.birthday == nil || $1.birthday == nil || $0.birthday == $1.birthday
                }
            }
            for key in phoneKeys(candidate.phones) {
                connect(key, at: index) { first, second in
                    let firstParts = NameParts(name: first.name, organisation: "")
                    let secondParts = NameParts(name: second.name, organisation: "")
                    return ImportKeys.sharePhone(first.phones, second.phones)
                        && !firstParts.surname.isEmpty && firstParts.surname == secondParts.surname
                        && ImportKeys.firstNamesFit(firstParts.first, secondParts.first)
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
        return order.map { DeduplicatedCandidate(candidate: merged[$0] ?? candidates[$0], entries: sizes[$0]) }
    }
}
