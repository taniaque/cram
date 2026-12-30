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
        let candidates = ImportPlan.deduplicated(candidates)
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

    private static func deduplicated(_ candidates: [ImportCandidate]) -> [ImportCandidate] {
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

        var keys: [String: Int] = [:]
        func connect(_ key: String, at index: Int, previousName: String? = nil) {
            if let previous = keys[key] {
                if let previousName {
                    if namesCouldMatch(candidates[previous].name, previousName) { union(previous, index) }
                } else {
                    union(previous, index)
                }
            } else {
                keys[key] = index
            }
        }

        for (index, candidate) in candidates.enumerated() {
            for email in candidate.emails {
                let key = emailKey(email)
                if !key.isEmpty {
                    connect("email:\(key)", at: index, previousName: candidate.name)
                }
            }
            let profile = linkedInKey(candidate.linkedIn)
            if !profile.isEmpty {
                connect("linkedin:\(profile)", at: index, previousName: candidate.name)
            }
            let name = nameKey(candidate.name)
            let nameWords = name.split(separator: " ")
            let surname = nameWords.last.map(String.init) ?? ""
            let organisation = organisationKey(candidate.organisation)
            if !name.isEmpty, !organisation.isEmpty {
                connect("nameorg:\(name)\u{1F}\(organisation)", at: index)
            }
            for phone in candidate.phones {
                let digits = phoneDigits(phone)
                if !surname.isEmpty, digits.count >= 9 {
                    connect("phone:\(surname)\u{1F}\(String(digits.suffix(9)))", at: index)
                }
            }
        }

        var groups: [Int: ImportCandidate] = [:]
        for (index, candidate) in candidates.enumerated() {
            let group = root(index)
            if var previous = groups[group] {
                previous.fill(from: candidate)
                groups[group] = previous
            } else {
                groups[group] = candidate
            }
        }
        var result: [ImportCandidate] = []
        var emitted: Set<Int> = []
        for index in candidates.indices {
            let group = root(index)
            if emitted.insert(group).inserted, let candidate = groups[group] {
                result.append(candidate)
            }
        }
        return result
    }

    private static func newPerson(from candidate: ImportCandidate, now: Date) -> Person {
        Person(
            name: candidate.name,
            role: candidate.role,
            organisation: candidate.organisation,
            emails: uniqueValues(candidate.emails) { emailKey($0) },
            phones: uniqueValues(candidate.phones) { phoneKey($0) },
            linkedIn: candidate.linkedIn,
            created: now,
            modified: now
        )
    }

    private static func merging(_ candidate: ImportCandidate, into person: Person, now: Date) -> Person {
        var result = person
        if isBlank(result.name), !isBlank(candidate.name) { result.name = candidate.name }
        if isBlank(result.role), !isBlank(candidate.role) { result.role = candidate.role }
        if isBlank(result.organisation), !isBlank(candidate.organisation) {
            result.organisation = candidate.organisation
        }
        if isBlank(result.linkedIn), !isBlank(candidate.linkedIn) { result.linkedIn = candidate.linkedIn }
        appendUnique(candidate.emails, to: &result.emails) { emailKey($0) }
        appendUnique(candidate.phones, to: &result.phones) { phoneKey($0) }
        if result != person { result.modified = now }
        return result
    }

    private static func hasChanges(_ candidate: ImportCandidate, in person: Person) -> Bool {
        if isBlank(person.name), !isBlank(candidate.name) { return true }
        if isBlank(person.role), !isBlank(candidate.role) { return true }
        if isBlank(person.organisation), !isBlank(candidate.organisation) { return true }
        if isBlank(person.linkedIn), !isBlank(candidate.linkedIn) { return true }
        let emails = Set(person.emails.map(emailKey))
        if candidate.emails.contains(where: { !emailKey($0).isEmpty && !emails.contains(emailKey($0)) }) {
            return true
        }
        let phones = Set(person.phones.map(phoneKey))
        return candidate.phones.contains(where: { !phoneKey($0).isEmpty && !phones.contains(phoneKey($0)) })
    }

    private static func appendUnique(
        _ values: [String], to destination: inout [String], key: (String) -> String
    ) {
        var seen = Set(destination.map(key))
        for value in values {
            let valueKey = key(value)
            if !valueKey.isEmpty, seen.insert(valueKey).inserted {
                destination.append(value)
            }
        }
    }

    private static func uniqueValues(_ values: [String], key: (String) -> String) -> [String] {
        var result: [String] = []
        appendUnique(values, to: &result, key: key)
        return result
    }

    private static func isBlank(_ text: String) -> Bool {
        text.allSatisfy(\.isWhitespace)
    }

    private static func namesCouldMatch(_ first: String, _ second: String) -> Bool {
        let firstWords = nameKey(first).split(separator: " ")
        let secondWords = nameKey(second).split(separator: " ")
        if firstWords.count <= 1 || secondWords.count <= 1 { return true }
        let firstFirst = firstWords.first.map(String.init) ?? ""
        let secondFirst = secondWords.first.map(String.init) ?? ""
        if firstFirst.count == 1 || secondFirst.count == 1 { return true }
        return firstWords.last == secondWords.last || firstFirst == secondFirst
    }

    fileprivate static func emailKey(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    fileprivate static func phoneDigits(_ text: String) -> String {
        let scalars = text.unicodeScalars.filter { $0.value >= 48 && $0.value <= 57 }
        return String(String.UnicodeScalarView(scalars))
    }

    fileprivate static func phoneKey(_ text: String) -> String {
        let digits = phoneDigits(text)
        return digits.count >= 9 ? String(digits.suffix(9)) : digits
    }

    private static func normalised(_ text: String) -> String {
        let folded = text.folding(
            options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX")
        ).lowercased()
        var result = ""
        for scalar in folded.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                result.unicodeScalars.append(scalar)
            } else if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                result.append(" ")
            }
        }
        return result.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func nameKey(_ text: String) -> String { normalised(text) }

    private static let organisationEndings: Set<String> = [
        "ltd", "limited", "inc", "incorporated", "gmbh", "bv", "llc", "plc", "llp",
        "co", "company", "corp", "corporation"
    ]

    private static func organisationKey(_ text: String) -> String {
        let normalised = normalised(text)
        guard !normalised.isEmpty else { return "" }
        var words = normalised.split(separator: " ").map(String.init)
        while let last = words.last, organisationEndings.contains(last) { words.removeLast() }
        return words.isEmpty ? normalised : words.joined(separator: " ")
    }

    private static func linkedInKey(_ text: String) -> String {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return "" }
        if let scheme = value.range(of: "://") { value = String(value[scheme.upperBound...]) }
        if value.hasPrefix("//") { value.removeFirst(2) }
        if let query = value.firstIndex(of: "?") { value = String(value[..<query]) }
        if let fragment = value.firstIndex(of: "#") { value = String(value[..<fragment]) }
        while value.hasSuffix("/") { value.removeLast() }
        guard !value.isEmpty else { return "" }

        value = (value.removingPercentEncoding ?? value).lowercased()

        let parts = value.split(separator: "/", omittingEmptySubsequences: false)
        var host = String(parts[0]).split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        let path = parts.count > 1 ? parts.dropFirst().joined(separator: "/") : ""
        while host.count > 1 {
            if host[0] == "www" {
                host.removeFirst()
            } else if host[0].count == 2, host[0].allSatisfy(\.isLetter),
                      host.dropFirst().joined(separator: ".").hasPrefix("linkedin.") {
                host.removeFirst()
            } else {
                break
            }
        }
        let result = host.joined(separator: ".")
        if !path.isEmpty { return result + "/" + path }
        return result
    }

    private struct PersonIndex {
        let existing: [Person]
        var emails: [String: [Int]] = [:]
        var profiles: [String: [Int]] = [:]
        var phones: [String: [Int]] = [:]
        var nameOrganisations: [String: [Int]] = [:]
        var names: [String: [Int]] = [:]
        var surnameOrganisationInitials: [String: [Int]] = [:]
        var surnameOrganisationSingleInitials: [String: [Int]] = [:]
        var surnameOrganisationPrefixes: [String: [Int]] = [:]

        init(existing: [Person]) {
            self.existing = existing
            for (position, person) in existing.enumerated() where person.deleted == nil {
                for email in person.emails {
                    let key = ImportPlan.emailKey(email)
                    if !key.isEmpty { emails[key, default: []].append(position) }
                }
                let profile = ImportPlan.linkedInKey(person.linkedIn)
                if !profile.isEmpty { profiles[profile, default: []].append(position) }
                let name = ImportPlan.nameKey(person.name)
                let nameWords = name.split(separator: " ")
                let surname = nameWords.last.map(String.init) ?? ""
                let first = nameWords.first.map(String.init) ?? ""
                let organisation = ImportPlan.organisationKey(person.organisation)
                for phone in person.phones {
                    let digits = ImportPlan.phoneDigits(phone)
                    if !surname.isEmpty, digits.count >= 9 {
                        phones["\(surname)\u{1F}\(String(digits.suffix(9)))", default: []].append(position)
                    }
                }
                if !name.isEmpty { names[name, default: []].append(position) }
                if !name.isEmpty, !organisation.isEmpty {
                    nameOrganisations["\(name)\u{1F}\(organisation)", default: []].append(position)
                }
                if !surname.isEmpty, !organisation.isEmpty {
                    let base = "\(surname)\u{1F}\(organisation)"
                    if let initial = first.first {
                        let key = "\(base)\u{1F}\(initial)"
                        surnameOrganisationInitials[key, default: []].append(position)
                        if first.count == 1 {
                            surnameOrganisationSingleInitials[key, default: []].append(position)
                        }
                    }
                    if first.count >= 3 {
                        let prefix = String(first.prefix(3))
                        surnameOrganisationPrefixes["\(base)\u{1F}\(prefix)", default: []].append(position)
                    }
                }
            }
        }

        func outcome(for candidate: ImportCandidate) -> ImportPlan.Outcome {
            var certain: [Person.ID: (position: Int, strength: Int)] = [:]
            func addCertain(
                _ positions: [Int]?, strength: Int, accepts: (Int) -> Bool = { _ in true }
            ) {
                guard let positions else { return }
                for position in positions where accepts(position) {
                    let id = existing[position].id
                    if let current = certain[id], current.strength > strength { continue }
                    if let current = certain[id],
                       current.strength == strength, current.position <= position {
                        continue
                    }
                    certain[id] = (position, strength)
                }
            }

            for email in candidate.emails {
                let key = ImportPlan.emailKey(email)
                if !key.isEmpty {
                    addCertain(emails[key], strength: 40) { position in
                        ImportPlan.namesCouldMatch(existing[position].name, candidate.name)
                    }
                }
            }
            let profile = ImportPlan.linkedInKey(candidate.linkedIn)
            if !profile.isEmpty {
                addCertain(profiles[profile], strength: 30) { position in
                    ImportPlan.namesCouldMatch(existing[position].name, candidate.name)
                }
            }
            let name = ImportPlan.nameKey(candidate.name)
            let nameWords = name.split(separator: " ")
            let surname = nameWords.last.map(String.init) ?? ""
            let organisation = ImportPlan.organisationKey(candidate.organisation)
            for phone in candidate.phones {
                let digits = ImportPlan.phoneDigits(phone)
                if !surname.isEmpty, digits.count >= 9 {
                    addCertain(phones["\(surname)\u{1F}\(String(digits.suffix(9)))"], strength: 20)
                }
            }
            if !name.isEmpty, !organisation.isEmpty {
                addCertain(nameOrganisations["\(name)\u{1F}\(organisation)"], strength: 10)
            }

            func best(_ matches: [Person.ID: (position: Int, strength: Int)]) -> (Person.ID, Int, Int)? {
                matches.min { first, second in
                    if first.value.strength != second.value.strength {
                        return first.value.strength > second.value.strength
                    }
                    return first.value.position < second.value.position
                }.map { ($0.key, $0.value.position, $0.value.strength) }
            }

            if let bestCertain = best(certain) {
                if certain.count > 1 { return .perhaps(bestCertain.0) }
                let person = existing[bestCertain.1]
                if ImportPlan.hasChanges(candidate, in: person) {
                    return .same(person.id)
                }
                return .unchanged(person.id)
            }

            var perhaps: [Person.ID: (position: Int, strength: Int)] = [:]
            func addPerhaps(_ positions: [Int]?, strength: Int) {
                guard let positions else { return }
                for position in positions {
                    let id = existing[position].id
                    if let current = perhaps[id], current.strength >= strength { continue }
                    perhaps[id] = (position, strength)
                }
            }
            if !name.isEmpty { addPerhaps(names[name], strength: 20) }
            if !surname.isEmpty, !organisation.isEmpty {
                let base = "\(surname)\u{1F}\(organisation)"
                let first = nameWords.first.map(String.init) ?? ""
                if let initial = first.first {
                    let key = "\(base)\u{1F}\(initial)"
                    if first.count == 1 {
                        addPerhaps(surnameOrganisationInitials[key], strength: 10)
                    } else {
                        addPerhaps(surnameOrganisationSingleInitials[key], strength: 10)
                    }
                }
                if first.count >= 3 {
                    addPerhaps(
                        surnameOrganisationPrefixes["\(base)\u{1F}\(String(first.prefix(3)))"],
                        strength: 10
                    )
                }
            }
            if let bestPerhaps = best(perhaps) { return .perhaps(bestPerhaps.0) }
            return .new
        }
    }
}

fileprivate extension ImportCandidate {
    mutating func fill(from candidate: ImportCandidate) {
        if isBlankForImport(name), !isBlankForImport(candidate.name) { name = candidate.name }
        if isBlankForImport(role), !isBlankForImport(candidate.role) { role = candidate.role }
        if isBlankForImport(organisation), !isBlankForImport(candidate.organisation) {
            organisation = candidate.organisation
        }
        if isBlankForImport(linkedIn), !isBlankForImport(candidate.linkedIn) { linkedIn = candidate.linkedIn }
        var emailKeys = Set(emails.map(ImportPlan.emailKey))
        for email in candidate.emails {
            let key = ImportPlan.emailKey(email)
            if !key.isEmpty, emailKeys.insert(key).inserted { emails.append(email) }
        }
        var phoneKeys = Set(phones.map(ImportPlan.phoneKey))
        for phone in candidate.phones {
            let key = ImportPlan.phoneKey(phone)
            if !key.isEmpty, phoneKeys.insert(key).inserted { phones.append(phone) }
        }
    }

    private func isBlankForImport(_ text: String) -> Bool { text.allSatisfy(\.isWhitespace) }
}
