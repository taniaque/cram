import Foundation
import Testing
@testable import CramCore

@Suite struct ImportMatchingSafetyTests {
    private let created = Date(timeIntervalSince1970: 1_700_000_000)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test(arguments: [
        ("Anna Smith-Jones", "Anna Smith Jones"),
        ("Anna Smith/Jones", "Anna Smith Jones"),
        ("O'Neil Smith", "ONeil Smith"),
        ("O’Neil Smith", "ONeil Smith")
    ])
    func punctuationVariantsShareOneKey(first: String, second: String) {
        let person = Person(name: first, organisation: "Harbour", created: created)
        let candidate = ImportCandidate(name: second, organisation: "Harbour")
        guard case .unchanged(let id) = ImportPlan(candidates: [candidate], existing: [person]).items[0].outcome else {
            Issue.record("Expected punctuation variants to match")
            return
        }
        #expect(id == person.id)

        let plan = ImportPlan(candidates: [
            ImportCandidate(name: first, organisation: "Harbour"),
            ImportCandidate(name: second, organisation: "Harbour")
        ], existing: [])
        #expect(plan.items.count == 1)
        #expect(plan.items[0].candidate.name == first)
    }

    @Test func normalisedKeysJoinPunctuationAndDistinguishProfiles() {
        #expect(ImportKeys.nameKey("Anna Smith-Jones") == "anna smith jones")
        #expect(ImportKeys.nameKey("Anna Smith/Jones") == "anna smith jones")
        #expect(ImportKeys.linkedInProfilesConflict(
            "https://www.linkedin.com/in/amina-one", "https://www.linkedin.com/in/amina-two"
        ))
    }

    @Test func conflictingProfilesStaySeparateWithinOneFile() {
        let candidates = [
            ImportCandidate(name: "Amina Okello", organisation: "Harbour", linkedIn: "https://www.linkedin.com/in/amina-one"),
            ImportCandidate(name: "Amina Okello", organisation: "Harbour", linkedIn: "https://www.linkedin.com/in/amina-two")
        ]
        let plan = ImportPlan(candidates: candidates, existing: [])
        #expect(plan.items.map(\.candidate.linkedIn) == candidates.map(\.linkedIn))
        #expect(plan.apply([:], existing: [], now: now).count == 2)
    }

    @Test func conflictingProfilesMakeLibraryMatchesPossible() {
        let first = Person(
            name: "Amina Okello", organisation: "Harbour",
            linkedIn: "https://www.linkedin.com/in/amina-one", created: created
        )
        let second = Person(
            name: "Amina Okello", organisation: "Harbour",
            linkedIn: "https://www.linkedin.com/in/amina-two", created: created
        )
        for profile in ["", "https://www.linkedin.com/in/amina-three"] {
            let candidate = ImportCandidate(name: "Amina Okello", organisation: "Harbour", linkedIn: profile)
            let plan = ImportPlan(candidates: [candidate], existing: [first, second])
            guard case .perhaps = plan.items[0].outcome else {
                Issue.record("Two profiles must prevent an automatic merge")
                continue
            }
            #expect(plan.apply([:], existing: [first, second], now: now).isEmpty)
        }
        let known = ImportCandidate(name: "Amina Okello", organisation: "Harbour", linkedIn: second.linkedIn)
        #expect(ImportPlan(candidates: [known], existing: [first, second]).items[0].outcome == .unchanged(second.id))
    }

    @Test func aDifferentProfileIsNeverMergedByItself() {
        let person = Person(
            name: "Amina Okello", organisation: "Harbour", linkedIn: "https://www.linkedin.com/in/amina-one", created: created
        )
        let other = ImportCandidate(
            name: "Amina Okello", organisation: "Harbour", linkedIn: "https://www.linkedin.com/in/amina-two"
        )
        let plan = ImportPlan(candidates: [other], existing: [person])
        #expect(plan.items[0].outcome == .perhaps(person.id))
        #expect(plan.apply([:], existing: [person], now: now).isEmpty)
    }

    @Test(arguments: ["+44 20 7946 0001", "1", "0001", "+44 161 496 0001"])
    func numbersThatOnlyEndAlikeAreDifferent(phone: String) {
        let person = Person(name: "Amina Okello", phones: ["+44 131 496 0001"], created: created)
        let plan = ImportPlan(candidates: [ImportCandidate(name: "A Okello", phones: [phone])], existing: [person])
        #expect(plan.items[0].outcome == .new)
        let file = ImportPlan(candidates: [
            ImportCandidate(name: "Amina Okello", phones: ["+44 131 496 0001"]), ImportCandidate(name: "A Okello", phones: [phone])
        ], existing: [])
        #expect(file.items.count == 2)
    }

    @Test func anImportLeavesTheOwnersNumbersAsTheyAre() throws {
        let person = Person(
            name: "Mei Tanaka", organisation: "Harbour",
            phones: ["020 7946 0000", "+44 20 7946 0000", "ask at reception"], created: created
        )
        let plan = ImportPlan(candidates: [
            ImportCandidate(name: "Mei Tanaka", organisation: "Harbour", phones: ["+47 22 12 34 56"])
        ], existing: [person])
        let saved = try #require(plan.apply([:], existing: [person], now: now).first)
        #expect(saved.phones == person.phones + ["+47 22 12 34 56"])
    }

    @Test func phoneNumbersCanShareOnlyASuffix() throws {
        let person = Person(
            name: "Amina Okello", organisation: "Harbour",
            phones: ["+1 212 555 0123", "+1 312 555 0123"], created: created
        )
        let candidate = ImportCandidate(
            name: "Amina Okello", organisation: "Harbour", phones: ["+44 20 7946 0000"]
        )
        let plan = ImportPlan(candidates: [candidate], existing: [person])
        guard case .same = plan.items[0].outcome else {
            Issue.record("Expected the name and organisation to match")
            return
        }
        let saved = try #require(plan.apply([:], existing: [person], now: now).first)
        #expect(saved.phones == ["+1 212 555 0123", "+1 312 555 0123", "+44 20 7946 0000"])

        let local = Person(name: "Jonas Lindqvist", phones: ["020 7946 0000"], created: created)
        let international = ImportCandidate(name: "Jonas Lindqvist", phones: ["+44 20 7946 0000"])
        #expect(ImportPlan(candidates: [international], existing: [local]).items[0].outcome == .unchanged(local.id))
        #expect(ImportPlan(candidates: [international], existing: [local]).apply([:], existing: [local], now: now).isEmpty)

        let newPeople = ImportPlan(candidates: [
            ImportCandidate(name: "Mei Tanaka", phones: ["020 7946 0000", "+44 20 7946 0000"])
        ], existing: []).apply([:], existing: [], now: now)
        #expect(newPeople.first?.phones == ["020 7946 0000"])
    }

    @Test(arguments: [("Al", "Albert"), ("Ed", "Edward"), ("Albert", "Al"), ("Edward", "Ed")])
    func twoLetterPrefixesArePossibleMatches(first: String, second: String) {
        let person = Person(name: "\(second) Pacino", organisation: "Harbour", created: created)
        let candidate = ImportCandidate(name: "\(first) Pacino", organisation: "Harbour")
        guard case .perhaps(let id) = ImportPlan(candidates: [candidate], existing: [person]).items[0].outcome else {
            Issue.record("Expected a possible two-letter prefix match")
            return
        }
        #expect(id == person.id)
    }

    @Test func oneLetterFirstNamesKeepTheirExistingMatchingRule() {
        let person = Person(name: "Albert Pacino", organisation: "Harbour", created: created)
        let candidate = ImportCandidate(name: "A Pacino", organisation: "Harbour")
        guard case .perhaps = ImportPlan(candidates: [candidate], existing: [person]).items[0].outcome else {
            Issue.record("A one-letter imported first name should remain a possible initial match")
            return
        }
        let initial = Person(name: "A Pacino", organisation: "Harbour", created: created)
        let longer = ImportCandidate(name: "Albert Pacino", organisation: "Harbour")
        guard case .perhaps = ImportPlan(candidates: [longer], existing: [initial]).items[0].outcome else {
            Issue.record("An existing one-letter first name should remain a possible match")
            return
        }
    }

    @Test func sameFirstNameAndPhoneWithAnotherSurnameIsPossible() throws {
        let person = Person(name: "Amina Smith", phones: ["+44 20 7946 0958"], created: created)
        let candidate = ImportCandidate(name: "Amina Jones", phones: ["020 7946 0958"])
        let plan = ImportPlan(candidates: [candidate], existing: [person])
        guard case .perhaps(let id) = plan.items[0].outcome else {
            Issue.record("Expected a possible married-name match")
            return
        }
        #expect(id == person.id)
        #expect(plan.apply([:], existing: [person], now: now).isEmpty)

        #expect(plan.apply([0: .merge(person.id)], existing: [person], now: now).isEmpty)
        #expect(ImportPlan(candidates: [candidate], existing: []).items.count == 1)
    }

    @Test func equalMatchesChooseOldestThenLowestIDRegardlessOfInputOrder() throws {
        let olderID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let newerID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        let older = Person(id: olderID, name: "Jonah Reed", created: created)
        let newer = Person(
            id: newerID, name: "Jonah Reed", created: created.addingTimeInterval(100)
        )
        let candidate = ImportCandidate(name: "Jonah Reed")
        for people in [[newer, older], [older, newer]] {
            guard case .perhaps(let id) = ImportPlan(candidates: [candidate], existing: people).items[0].outcome else {
                Issue.record("Expected a possible match")
                continue
            }
            #expect(id == olderID)
        }

        let lowest = Person(id: olderID, name: "Jonah Reed", created: created)
        let highest = Person(id: newerID, name: "Jonah Reed", created: created)
        for people in [[highest, lowest], [lowest, highest]] {
            guard case .perhaps(let id) = ImportPlan(candidates: [candidate], existing: people).items[0].outcome else {
                Issue.record("Expected a possible match")
                continue
            }
            #expect(id == olderID)
        }
    }
}
