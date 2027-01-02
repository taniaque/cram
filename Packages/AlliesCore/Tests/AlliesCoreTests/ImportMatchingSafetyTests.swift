import Foundation
import Testing
@testable import AlliesCore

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

    @Test func equallyStrongMatchesPreferTheSameNameKeyThenOrganisationThenAge() throws {
        let olderID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let newerID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        let older = Person(id: olderID, name: "Jonah Reed", created: created)
        let newer = Person(id: newerID, name: "Jonah Reed", created: created.addingTimeInterval(100))
        let candidate = ImportCandidate(name: "Jonah Reed")
        for people in [[newer, older], [older, newer]] {
            guard case .perhaps(let id) = ImportPlan(candidates: [candidate], existing: people).items[0].outcome else {
                Issue.record("Expected a possible match")
                continue
            }
            #expect(id == olderID)
        }

        // The same name key wins over the oldest person.
        let byName = Person(id: newerID, name: "Jonah Reed", created: created.addingTimeInterval(100))
        let byOrganisation = Person(
            id: olderID, name: "J. Reed", organisation: "Harbour", created: created
        )
        let named = ImportCandidate(name: "Jonah Reed", organisation: "Harbour")
        guard case .perhaps(let id) = ImportPlan(candidates: [named], existing: [byOrganisation, byName]).items[0].outcome else {
            Issue.record("Expected a possible match"); return
        }
        #expect(id == byName.id)

        // The same organisation key comes before the oldest person.
        let byNameOther = Person(id: newerID, name: "Jonah Reed", created: created.addingTimeInterval(100))
        let byOrganisationOnly = Person(id: olderID, name: "J. Reed", organisation: "Harbour Ltd", created: created)
        guard case .perhaps(let id) = ImportPlan(
            candidates: [ImportCandidate(name: "Jo Reed", organisation: "Harbour")], existing: [byNameOther, byOrganisationOnly]
        ).items[0].outcome else {
            Issue.record("Expected a possible match"); return
        }
        #expect(id == byOrganisationOnly.id)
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

    // MARK: A whole name and a shorter one

    @Test func aWholeNameFindsThePersonHereWithAShorterOne() {
        // No organisation and no shared address: only the first and last word bring them together.
        for (here, inContacts) in [
            ("Paul Ashby", "Paul Henry Ashby"),
            ("Paul Henry Ashby", "Paul Ashby"),
            ("Jan Berg", "Jan van den Berg"),
            ("Jan van den Berg", "Jan Berg")
        ] {
            let person = Person(name: here, created: created)
            let plan = ImportPlan(candidates: [ImportCandidate(name: inContacts)], existing: [person])
            guard case .perhaps(let id) = plan.items[0].outcome else {
                Issue.record("\"\(here)\" and \"\(inContacts)\" should be a perhaps"); continue
            }
            #expect(id == person.id)
            #expect(plan.apply([:], existing: [person], now: now).isEmpty)
        }
    }

    @Test func aSuffixDifferenceAlsoBringsTheFirstAndLastWordTogether() {
        let person = Person(name: "Paul Ashby Jr.", created: created)
        let plan = ImportPlan(candidates: [ImportCandidate(name: "Paul Henry Ashby")], existing: [person])
        #expect(plan.items[0].outcome == .perhaps(person.id))
    }

    @Test func theVerySameNameIsNotMatchedByTheShorterKey() {
        let person = Person(name: "Paul Henry Ashby", created: created)
        let plan = ImportPlan(
            candidates: [ImportCandidate(name: "Paul Henry Ashby")], existing: [person]
        )
        // The exact name key still does its work, as a perhaps without an organisation.
        #expect(plan.items[0].outcome == .perhaps(person.id))
    }

    @Test func aDifferentFirstNameWithTheSameSurnameStaysNew() {
        let person = Person(name: "Ann Smith", created: created)
        let plan = ImportPlan(candidates: [ImportCandidate(name: "Anna Smith")], existing: [person])
        #expect(plan.items[0].outcome == .new)
        #expect(ImportPlan(
            candidates: [ImportCandidate(name: "Ann Smith")],
            existing: [Person(name: "Anna Smith", created: created)]
        ).items[0].outcome == .new)
    }

    @Test func aNameOfOneWordDoesNotUseTheFirstAndLastKey() {
        let person = Person(name: "Berg", created: created)
        let plan = ImportPlan(candidates: [ImportCandidate(name: "Jan van den Berg")], existing: [person])
        #expect(plan.items[0].outcome == .new)
        let onlyFamily = Person(name: "Ashby", created: created)
        #expect(ImportPlan(
            candidates: [ImportCandidate(name: "Paul Henry Ashby")], existing: [onlyFamily]
        ).items[0].outcome == .new)
    }

    @Test func aLongerNameNeverBecomesACertainMatchByItself() {
        let person = Person(name: "Jan Berg", created: created)
        let plan = ImportPlan(
            candidates: [ImportCandidate(name: "Jan van den Berg")], existing: [person]
        )
        guard case .perhaps = plan.items[0].outcome else {
            Issue.record("A different whole name must never merge by itself"); return
        }
        // Even when the owner says yes, the shorter name in Allies is kept and nothing is overwritten.
        let saved = plan.apply([0: .merge(person.id)], existing: [person], now: now)
        #expect(saved.isEmpty)
    }

    @Test func aFirstAndLastMatchIsWeakerThanEveryOtherPerhaps() {
        let byName = Person(name: "Paul Ashby", created: created)
        let byMiddle = Person(name: "Paul Henry Ashby", created: created.addingTimeInterval(1))
        let candidate = ImportCandidate(name: "Paul Henry Ashby")
        let plan = ImportPlan(candidates: [candidate], existing: [byMiddle, byName])
        // The exact name (20) wins over the first and last word (5), whatever their order.
        #expect(plan.items[0].outcome == .perhaps(byMiddle.id))
    }

    @Test func aCertainMatchStillWinsOverTheFirstAndLastPerhaps() {
        let certain = Person(name: "Paul Henry Ashby", emails: ["paul@example.com"], created: created)
        let shorter = Person(name: "Paul Ashby", created: created)
        let candidate = ImportCandidate(
            name: "Paul Henry Ashby", emails: ["PAUL@example.com"]
        )
        // The shared email and agreeing name make the longer name certain, so it wins over the
        // first-and-last perhaps for the shorter one.
        let plan = ImportPlan(candidates: [candidate], existing: [shorter, certain])
        #expect(plan.items[0].outcome == .unchanged(certain.id))
    }

    @Test func wholeNamesWithEmojiAndRightToLeftWordsMatchSafely() {
        let person = Person(name: "سارة الحربي", created: created)
        let plan = ImportPlan(
            candidates: [ImportCandidate(name: "سارة نور الحربي")], existing: [person]
        )
        #expect(plan.items[0].outcome == .perhaps(person.id))
        let emoji = Person(name: "👩🏽‍💻 Sharma", created: created)
        #expect(ImportPlan(
            candidates: [ImportCandidate(name: "👩🏽‍💻  Sharma")], existing: [emoji]
        ).items[0].outcome == .perhaps(emoji.id))
    }

    // MARK: A shared address with a name that does not fit

    @Test(arguments: ["Alice Jones", "Robert Smith", "Bob Smith"])
    func sameEmailWithHalfOfTheNameAsksTheOwner(name: String) {
        // A new surname, a partner with the same address, a short form: never decided silently.
        let alice = Person(name: "Alice Smith", emails: ["smiths@example.com"], created: created)
        let candidate = ImportCandidate(name: name, emails: ["SMITHS@example.com"])
        let plan = ImportPlan(candidates: [candidate], existing: [alice])
        #expect(plan.items[0].outcome == .perhaps(alice.id))
        #expect(plan.apply([:], existing: [alice], now: now).isEmpty)
    }

    @Test func aCoupleWithOneEmailInOneFileStaysTwoPeople() {
        let names = ["Alice Smith", "Robert Smith", "Alice Smith", "A Smith"]
        let plan = ImportPlan(candidates: names.map {
            ImportCandidate(name: $0, emails: ["smiths@example.com"])
        }, existing: [])
        #expect(plan.items.map(\.candidate.name) == ["Alice Smith", "Robert Smith"])
    }

    @Test func sameEmailWithNeitherFirstNameNorSurnameAgreeingIsNew() {
        let alice = Person(name: "Alice Smith", emails: ["alice@example.com"], created: created)
        let candidate = ImportCandidate(name: "Robert Brown", emails: ["alice@example.com"])
        #expect(ImportPlan(candidates: [candidate], existing: [alice]).items[0].outcome == .new)
    }

    @Test func sameProfileWithANameThatDoesNotFitAsksTheOwner() {
        let profile = "https://www.linkedin.com/in/alice-smith"
        let alice = Person(name: "Alice Smith", linkedIn: profile, created: created)
        let candidate = ImportCandidate(name: "Alicia Jones-Meyer", linkedIn: profile)
        guard case .perhaps(let id) = ImportPlan(candidates: [candidate], existing: [alice]).items[0].outcome else {
            Issue.record("A shared profile with a different name should be a perhaps, never a merge")
            return
        }
        #expect(id == alice.id)
        #expect(ImportPlan(candidates: [candidate], existing: [alice]).apply([:], existing: [alice], now: now).isEmpty)
    }

    @Test func aSharedOfficeAddressStaysTwoPeople() {
        // info@example.com is shared by two colleagues: neither name fits the other.
        let amina = Person(name: "Amina Okello", emails: ["info@example.com"], created: created)
        let candidate = ImportCandidate(name: "Jonas Lindqvist", emails: ["info@example.com"])
        #expect(ImportPlan(candidates: [candidate], existing: [amina]).items[0].outcome == .new)
        // Within one file the two people sharing the address stay two people.
        let file = ImportPlan(candidates: [
            ImportCandidate(name: "Amina Okello", emails: ["info@example.com"]),
            ImportCandidate(name: "Jonas Lindqvist", emails: ["info@example.com"])
        ], existing: [])
        #expect(file.items.count == 2)
        #expect(file.apply([:], existing: [], now: now).count == 2)
    }

    @Test func aCertainMatchBySomethingElseStillWinsOverAPerhaps() {
        let profile = "https://www.linkedin.com/in/amina"
        let original = Person(
            name: "Amina Okello", organisation: "Baobab",
            emails: ["amina@example.com"], linkedIn: profile, created: created
        )
        // The same name and organisation, so the certain match wins over the email perhaps.
        let candidate = ImportCandidate(
            name: "Amina Okello", organisation: "Baobab", emails: ["other@example.com"]
        )
        guard case .same(let id) = ImportPlan(candidates: [candidate], existing: [original]).items[0].outcome else {
            Issue.record("A certain match by name and organisation should still win")
            return
        }
        #expect(id == original.id)
    }

    @Test func anAmbiguousProfileHeldByTwoPeopleStaysAsItIsNow() {
        let profile = "https://www.linkedin.com/in/shared"
        let first = Person(name: "Amina Okello", linkedIn: profile, created: created)
        let second = Person(name: "Jonas Lindqvist", linkedIn: profile, created: created.addingTimeInterval(1))
        let candidate = ImportCandidate(name: "Amina Okello", linkedIn: profile)
        // Two people hold the profile, so there is no automatic merge, as before.
        let outcome = ImportPlan(candidates: [candidate], existing: [first, second]).items[0].outcome
        #expect(outcome != .same(second.id))
        guard case .unchanged(let id) = outcome else {
            Issue.record("An ambiguous profile stays as it is now: no merge")
            return
        }
        #expect(id == first.id)
    }
}
