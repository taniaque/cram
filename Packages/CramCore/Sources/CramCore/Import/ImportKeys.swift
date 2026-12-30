import Foundation

/// The normalised keys that people and imported candidates are filed and matched under.
enum ImportKeys {
    static func isBlank(_ text: String) -> Bool {
        text.allSatisfy(\.isWhitespace)
    }

    /// Two names could belong to the same person. An empty name fits any name. A name of one word
    /// must be the other's first name or surname, or their beginning from two letters. An initial
    /// must be the first letter of the other first name. Otherwise the surname or first name must agree.
    static func namesCouldMatch(_ first: String, _ second: String) -> Bool {
        let firstWords = nameKey(first).split(separator: " ").map(String.init)
        let secondWords = nameKey(second).split(separator: " ").map(String.init)
        if firstWords.isEmpty || secondWords.isEmpty { return true }
        if firstWords.count == 1 { return oneWord(firstWords[0], fits: secondWords) }
        if secondWords.count == 1 { return oneWord(secondWords[0], fits: firstWords) }
        let firstFirst = firstWords[0]
        let secondFirst = secondWords[0]
        if firstFirst.count == 1, firstFirst.first != secondFirst.first { return false }
        if secondFirst.count == 1, secondFirst.first != firstFirst.first { return false }
        return firstWords.last == secondWords.last || firstFirst == secondFirst
    }

    /// The names of one person: as above, but both the first name and the surname must agree.
    /// A couple with one email address share a surname, and two people in one office a first name.
    static func namesAgree(_ first: String, _ second: String) -> Bool {
        let firstWords = nameKey(first).split(separator: " ").map(String.init)
        let secondWords = nameKey(second).split(separator: " ").map(String.init)
        if firstWords.count < 2 || secondWords.count < 2 { return namesCouldMatch(first, second) }
        return firstWords.last == secondWords.last && firstNamesFit(firstWords[0], secondWords[0])
    }

    /// A one-word name fits when it is the other's first name or surname, or their beginning from two letters.
    private static func oneWord(_ word: String, fits other: [String]) -> Bool {
        let first = other[0]
        let surname = other[other.count - 1]
        if word == first || word == surname { return true }
        guard word.count >= 2 else { return false }
        return first.hasPrefix(word) || surname.hasPrefix(word)
    }

    /// Two people with different profiles are not duplicates, even if their other details agree.
    static func linkedInProfilesConflict(_ first: String, _ second: String) -> Bool {
        let firstKey = linkedInKey(first)
        let secondKey = linkedInKey(second)
        return !firstKey.isEmpty && !secondKey.isEmpty && firstKey != secondKey
    }

    /// First names fit when one is a prefix of the other, including a single initial.
    static func firstNamesFit(_ first: String, _ second: String) -> Bool {
        first.hasPrefix(second) || second.hasPrefix(first)
    }

    static func emailKey(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func phoneDigits(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { $0.value >= 48 && $0.value <= 57 }))
    }

    static func phoneKey(_ text: String) -> String {
        String(phoneDigits(text).drop { $0 == "0" })
    }

    /// A country code or leading zero can be omitted, but the remaining digits must agree.
    static func phoneNumbersMatch(_ first: String, _ second: String) -> Bool {
        let firstKey = phoneKey(first)
        let secondKey = phoneKey(second)
        // An extension such as "12" is not the end of a full number.
        guard min(firstKey.count, secondKey.count) >= 8 else { return firstKey == secondKey }
        return firstKey.hasSuffix(secondKey) || secondKey.hasSuffix(firstKey)
    }

    static func sharePhone(_ first: [String], _ second: [String]) -> Bool {
        first.contains { number in second.contains { phoneNumbersMatch(number, $0) } }
    }

    /// Leaves the numbers that are there as they are, also two spellings of the same one.
    static func appendNewPhones(_ values: [String], to phones: inout [String]) {
        for value in values where !phoneKey(value).isEmpty && !sharePhone(phones, [value]) {
            phones.append(value)
        }
    }

    private static func normalised(_ text: String) -> String {
        var joined = ""
        for scalar in text.unicodeScalars {
            if scalar == "'" || scalar == "’" { continue }
            joined.unicodeScalars.append(scalar.properties.isDash || scalar == "/" ? " " : scalar)
        }
        var result = ""
        for scalar in Text.folded(joined).unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) { result.unicodeScalars.append(scalar) }
            else if CharacterSet.whitespacesAndNewlines.contains(scalar) { result.append(" ") }
        }
        return result.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Words that stand in front of a name without being part of it, with or without a full stop.
    private static let titles: Set<String> = [
        "dr", "prof", "professor", "mr", "mrs", "ms", "mx", "sir", "dame", "ir"
    ]

    static func nameKey(_ text: String) -> String {
        let normalised = normalised(text)
        let words = normalised.split(separator: " ")
        var start = words.startIndex
        while start < words.endIndex, titles.contains(String(words[start])) { start += 1 }
        // A person called only "Dr" keeps the name as key.
        if start == words.endIndex { return normalised }
        return words[start...].joined(separator: " ")
    }

    /// Endings that may be a parent and a child rather than the same person: Jr, Sr, II, III, IV.
    static let nameSuffixes: Set<String> = ["jr", "sr", "ii", "iii", "iv"]

    private static let organisationEndings: Set<String> = [
        "ltd", "limited", "inc", "incorporated", "gmbh", "bv", "llc", "plc", "llp",
        "co", "company", "corp", "corporation"
    ]

    static func organisationKey(_ text: String) -> String {
        let normalised = normalised(text)
        guard !normalised.isEmpty else { return "" }
        var words = normalised.split(separator: " ").map(String.init)
        while let last = words.last, organisationEndings.contains(last) { words.removeLast() }
        return words.isEmpty ? normalised : words.joined(separator: " ")
    }

    static func linkedInKey(_ text: String) -> String {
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
            if host[0] == "www" { host.removeFirst() }
            else if host[0].count == 2, host[0].allSatisfy(\.isLetter),
                    host.dropFirst().joined(separator: ".").hasPrefix("linkedin.") { host.removeFirst() }
            else { break }
        }
        let result = host.joined(separator: ".")
        return path.isEmpty ? result : result + "/" + path
    }

    static func appendUnique(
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

    static func uniqueValues(_ values: [String], key: (String) -> String) -> [String] {
        var result: [String] = []
        appendUnique(values, to: &result, key: key)
        return result
    }
}

/// The fields an import fills in a person or merges into another candidate.
protocol ImportFields {
    var name: String { get set }
    var role: String { get set }
    var organisation: String { get set }
    var linkedIn: String { get set }
    var birthday: Birthday? { get set }
    var photo: Data? { get set }
    var emails: [String] { get set }
    var phones: [String] { get set }
}

extension Person: ImportFields {}
extension ImportCandidate: ImportFields {}

extension ImportFields {
    /// Fills blank fields from the candidate and adds the contacts it does not have yet.
    /// True when anything changed. A birthday is filled only where there is none, never replaced.
    /// A photo does replace the one that is here: it can only come from Contacts, where the newer one
    /// stands. A candidate without a photo never removes one.
    @discardableResult
    mutating func fill(from candidate: ImportCandidate) -> Bool {
        var changed = false
        if ImportKeys.isBlank(name), !ImportKeys.isBlank(candidate.name) {
            name = candidate.name
            changed = true
        }
        if ImportKeys.isBlank(role), !ImportKeys.isBlank(candidate.role) {
            role = candidate.role
            changed = true
        }
        if ImportKeys.isBlank(organisation), !ImportKeys.isBlank(candidate.organisation) {
            organisation = candidate.organisation
            changed = true
        }
        if ImportKeys.isBlank(linkedIn), !ImportKeys.isBlank(candidate.linkedIn) {
            linkedIn = candidate.linkedIn
            changed = true
        }
        if birthday == nil, candidate.birthday != nil {
            birthday = candidate.birthday
            changed = true
        }
        if let photo = candidate.photo, photo != self.photo {
            self.photo = photo
            changed = true
        }
        let emailCount = emails.count
        ImportKeys.appendUnique(candidate.emails, to: &emails) { ImportKeys.emailKey($0) }
        if emails.count != emailCount { changed = true }
        let phoneCount = phones.count
        ImportKeys.appendNewPhones(candidate.phones, to: &phones)
        if phones.count != phoneCount { changed = true }
        return changed
    }
}
