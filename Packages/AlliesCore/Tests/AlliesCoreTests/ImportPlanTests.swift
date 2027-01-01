import Foundation
import Testing
@testable import AlliesCore

@Suite struct ImportPlanTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let created = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func newPeopleGetNoGroupOrFollowUp() {
        let candidate = ImportCandidate(
            name: "Amina Okello", role: "Director", organisation: "Baobab",
            emails: ["amina@example.com"], phones: ["+44 20 7946 0958"],
            linkedIn: "https://www.linkedin.com/in/amina"
        )
        let plan = ImportPlan(candidates: [candidate], existing: [])
        guard case .new = plan.items[0].outcome else { Issue.record("Expected a new person"); return }

        let saved = plan.apply([:], existing: [], now: now)
        #expect(saved.count == 1)
        #expect(saved[0].name == candidate.name)
        #expect(saved[0].role == candidate.role)
        #expect(saved[0].organisation == candidate.organisation)
        #expect(saved[0].emails == candidate.emails)
        #expect(saved[0].phones == candidate.phones)
        #expect(saved[0].linkedIn == candidate.linkedIn)
        #expect(saved[0].groupID == nil)
        #expect(saved[0].followUp == nil)
        #expect(saved[0].tags.isEmpty)
        #expect(saved[0].caresAbout.isEmpty)
        #expect(saved[0].promised.isEmpty)
        #expect(saved[0].created == now)
        #expect(saved[0].modified == now)
    }

    @Test func emailMatchFillsBlanksAndAddsContactsWithoutOverwriting() throws {
        let groupID = UUID()
        let original = Person(
            name: "Amina Okello", role: "Owner's role",
            emails: ["AMINA@example.com"], groupID: groupID, tags: ["energy"],
            followUp: CalendarDay("2027-01-13"), caresAbout: "Forests", promised: "Send article",
            created: created
        )
        let candidate = ImportCandidate(
            name: "Amina Okello", role: "Director", organisation: "Baobab",
            emails: ["amina@example.com", "other@example.com"], phones: ["+44 20 7946 0958"],
            linkedIn: "https://www.linkedin.com/in/amina"
        )
        let plan = ImportPlan(candidates: [candidate], existing: [original])
        guard case .same(let id) = plan.items[0].outcome else { Issue.record("Expected a certain match"); return }
        #expect(id == original.id)

        let saved = try #require(plan.apply([:], existing: [original], now: now).first)
        #expect(saved.id == original.id)
        #expect(saved.name == "Amina Okello")
        #expect(saved.role == "Owner's role")
        #expect(saved.organisation == "Baobab")
        #expect(saved.emails == ["AMINA@example.com", "other@example.com"])
        #expect(saved.phones == ["+44 20 7946 0958"])
        #expect(saved.linkedIn == "https://www.linkedin.com/in/amina")
        #expect(saved.groupID == groupID)
        #expect(saved.tags == ["energy"])
        #expect(saved.followUp == CalendarDay("2027-01-13"))
        #expect(saved.caresAbout == "Forests")
        #expect(saved.promised == "Send article")
        #expect(saved.created == original.created)
        #expect(saved.modified == now)
    }

    @Test func unchangedMatchReturnsNothing() {
        let original = Person(
            name: "Amina Okello", role: "Director", organisation: "Baobab",
            emails: ["amina@example.com"], phones: ["+44 20 7946 0958"], created: created
        )
        let candidate = ImportCandidate(
            name: "Amina Okello", emails: ["AMINA@EXAMPLE.COM"], phones: ["020 7946 0958"]
        )
        let plan = ImportPlan(candidates: [candidate], existing: [original])
        guard case .unchanged(let id) = plan.items[0].outcome else {
            Issue.record("Expected an unchanged match"); return
        }
        #expect(id == original.id)
        #expect(plan.apply([:], existing: [original], now: now).isEmpty)
    }

    @Test(arguments: [
        "http://www.linkedin.com/in/amina/",
        "HTTPS://uk.linkedin.com/in/amina?trk=network",
        "linkedin.com/in/amina",
        "www.fr.linkedin.com/in/Amina/#about"
    ])
    func linkedInProfilesIgnorePresentation(profile: String) {
        let original = Person(
            name: "Amina Okello", linkedIn: "https://www.linkedin.com/in/amina", created: created
        )
        let candidate = ImportCandidate(name: "Amina Okello", linkedIn: profile)
        let plan = ImportPlan(candidates: [candidate], existing: [original])
        guard case .unchanged = plan.items[0].outcome else {
            Issue.record("Expected an unchanged LinkedIn match"); return
        }
    }

    @Test func phoneMatchingUsesLastNineDigitsAndSharedSurname() {
        let original = Person(name: "Amina Okello", phones: ["+44 20 7946 0958"], created: created)
        let same = ImportCandidate(name: "Amina Okello", phones: ["02079460958"])
        let differentSurname = ImportCandidate(name: "Jonas Smith", phones: ["02079460958"])
        let tooShort = ImportCandidate(name: "Amina Smith", phones: ["1234"])

        guard case .unchanged = ImportPlan(candidates: [same], existing: [original]).items[0].outcome else {
            Issue.record("Expected a phone match"); return
        }
        guard case .new = ImportPlan(candidates: [differentSurname], existing: [original]).items[0].outcome else {
            Issue.record("A family phone must not identify a different surname"); return
        }
        guard case .new = ImportPlan(candidates: [tooShort], existing: [original]).items[0].outcome else {
            Issue.record("Short phone numbers must not match"); return
        }
    }

    @Test func namesAndOrganisationsIgnoreCaseAccentsPunctuationAndEndings() {
        let original = Person(name: "Élodie O'Neill", organisation: "Café & Co. Ltd", created: created)
        let candidate = ImportCandidate(name: "elodie oneill", organisation: "CAFE")
        guard case .unchanged = ImportPlan(candidates: [candidate], existing: [original]).items[0].outcome else {
            Issue.record("Expected a name and organisation match"); return
        }
    }

    @Test func sameNameWithDifferentOrMissingOrganisationIsPerhaps() {
        let original = Person(name: "Amina Okello", organisation: "Baobab", created: created)
        for organisation in ["Another organisation", "", "   "] {
            let candidate = ImportCandidate(name: "Amina Okello", organisation: organisation)
            guard case .perhaps(let id) = ImportPlan(candidates: [candidate], existing: [original]).items[0].outcome else {
                Issue.record("Expected a possible match"); continue
            }
            #expect(id == original.id)
        }
        let noOrganisation = Person(name: "Amina Okello", created: created)
        guard case .perhaps = ImportPlan(
            candidates: [ImportCandidate(name: "Amina Okello")], existing: [noOrganisation]
        ).items[0].outcome else {
            Issue.record("A missing organisation should remain a possible match"); return
        }
    }

    @Test(arguments: [("Dan", "Daniel"), ("Ana", "Anastasia"), ("Daniel", "Dan"), ("Anastasia", "Ana")])
    func shortFirstNamesArePossibleMatches(first: String, second: String) {
        let original = Person(name: "\(second) Okello", organisation: "Baobab", created: created)
        let candidate = ImportCandidate(name: "\(first) Okello", organisation: "Baobab Ltd")
        guard case .perhaps = ImportPlan(candidates: [candidate], existing: [original]).items[0].outcome else {
            Issue.record("Expected a possible short-name match"); return
        }
        let notAPrefix = Person(name: "Xz Okello", organisation: "Baobab", created: created)
        guard case .new = ImportPlan(
            candidates: [ImportCandidate(name: "Daniel Okello", organisation: "Baobab")],
            existing: [notAPrefix]
        ).items[0].outcome else {
            Issue.record("A two-letter prefix is not a common short form"); return
        }
    }

    @Test(arguments: [("Dana", "Daniel"), ("Daniel", "Dana")])
    func differentNamesSharingThreeLettersAreNew(first: String, second: String) {
        let original = Person(name: "\(second) Kim", organisation: "Baobab", created: created)
        let candidate = ImportCandidate(name: "\(first) Kim", organisation: "Baobab")
        guard case .new = ImportPlan(candidates: [candidate], existing: [original]).items[0].outcome else {
            Issue.record("Names that are not prefixes must not be short forms"); return
        }
    }

    @Test(arguments: [("D", "Daniel"), ("Daniel", "D")])
    func singleInitialsRemainPossibleMatches(first: String, second: String) {
        let original = Person(name: "\(second) Kim", organisation: "Baobab", created: created)
        let candidate = ImportCandidate(name: "\(first) Kim", organisation: "Baobab")
        guard case .perhaps = ImportPlan(candidates: [candidate], existing: [original]).items[0].outcome else {
            Issue.record("A single initial should remain a possible match"); return
        }
    }

    @Test(arguments: ["email", "linkedIn"])
    func sharedAddressesDoNotIdentifyClearlyDifferentPeople(kind: String) throws {
        func candidate(_ name: String) -> ImportCandidate {
            kind == "email"
                ? ImportCandidate(name: name, emails: ["info@harbour.example"])
                : ImportCandidate(name: name, linkedIn: "https://www.linkedin.com/in/shared")
        }
        func person(_ name: String) -> Person {
            Person(
                name: name,
                emails: kind == "email" ? ["INFO@harbour.example"] : [],
                linkedIn: kind == "linkedIn" ? "https://uk.linkedin.com/in/shared/" : "",
                created: created
            )
        }
        let mei = candidate("Mei Tanaka")
        let rafael = candidate("Rafael Costa")
        let plan = ImportPlan(candidates: [mei, rafael], existing: [])
        #expect(plan.items.count == 2)
        #expect(plan.items.allSatisfy { if case .new = $0.outcome { return true }; return false })

        let original = person("Mei Tanaka")
        let rafaelPlan = ImportPlan(candidates: [rafael], existing: [original])
        // An address can belong to an office. A profile belongs to one person, so the owner is asked.
        #expect(rafaelPlan.items[0].outcome == (kind == "email" ? .new : .perhaps(original.id)))
        let meiPlan = ImportPlan(candidates: [mei], existing: [original])
        guard case .unchanged = meiPlan.items[0].outcome else {
            Issue.record("The owner of a shared address should still match"); return
        }

        // A one-word name or an initial that does not fit the other name is a different person.
        for (first, second) in [
            ("Mei", "Rafael Costa"), ("M Tanaka", "Rafael Costa"),
            ("Nia", "Ravi"), ("A. Okello", "Ben Okello")
        ] {
            let other = person(first)
            let plan = ImportPlan(candidates: [candidate(second)], existing: [other])
            #expect(
                plan.items[0].outcome == (kind == "email" ? .new : .perhaps(other.id)),
                "\"\(first)\" and \"\(second)\" are different people"
            )
        }
    }

    @Test(arguments: [
        ("Mei Tanaka", "Mei"),
        ("Mei Tanaka", "M Tanaka"),
        ("Mei Tanaka", "Tanaka")
    ])
    func sharedAddressesAllowCompatibleNames(first: String, second: String) {
        let original = Person(name: first, emails: ["shared@example.com"], created: created)
        let candidate = ImportCandidate(name: second, emails: ["SHARED@example.com"])
        guard case .unchanged = ImportPlan(candidates: [candidate], existing: [original]).items[0].outcome else {
            Issue.record("Expected compatible names to match through a shared email"); return
        }
    }

    @Test func titlesInFrontDoNotCountWhenComparing() throws {
        let original = Person(name: "Dr. Mei Chen", organisation: "Harbour", created: created)
        let candidate = ImportCandidate(
            name: "Mei Chen", organisation: "Harbour", emails: ["mei@example.com"]
        )
        let plan = ImportPlan(candidates: [candidate], existing: [original])
        guard case .same(let id) = plan.items[0].outcome else {
            Issue.record("A title in front must not prevent a match"); return
        }
        #expect(id == original.id)

        // The name that is stored stays as it was written.
        let saved = try #require(plan.apply([:], existing: [original], now: now).first)
        #expect(saved.name == "Dr. Mei Chen")
        #expect(saved.emails == ["mei@example.com"])

        // One or several titles, with or without a full stop, on either side.
        for name in [
            "Dr. Mei Chen", "Dr Mei Chen", "Prof. Mei Chen", "Professor Mei Chen",
            "Mr Mei Chen", "Mrs. Mei Chen", "Ms Mei Chen", "Mx. Mei Chen",
            "Sir Mei Chen", "Dame Mei Chen", "Ir. Mei Chen", "Dr. Prof. Mei Chen"
        ] {
            let plan = ImportPlan(
                candidates: [ImportCandidate(name: name, organisation: "Harbour")],
                existing: [Person(name: "Mei Chen", organisation: "Harbour", created: created)]
            )
            guard case .unchanged = plan.items[0].outcome else {
                Issue.record("\"\(name)\" should match Mei Chen"); continue
            }
        }

        // Within one file the two spellings are one person, kept as first written.
        let file = ImportPlan(candidates: [
            ImportCandidate(name: "Dr. Mei Chen", organisation: "Harbour"),
            ImportCandidate(name: "Mei Chen", organisation: "Harbour")
        ], existing: [])
        #expect(file.items.count == 1)
        #expect(file.items[0].candidate.name == "Dr. Mei Chen")

        // A person called only "Dr" keeps the name as key.
        #expect(ImportKeys.nameKey("Dr") == "dr")
        let onlyTitle = Person(name: "Dr", organisation: "Harbour", created: created)
        guard case .unchanged = ImportPlan(
            candidates: [ImportCandidate(name: "Dr", organisation: "Harbour")], existing: [onlyTitle]
        ).items[0].outcome else {
            Issue.record("Two people called Dr should match as usual"); return
        }
        #expect(ImportPlan(
            candidates: [ImportCandidate(name: "Mei Chen", organisation: "Harbour")], existing: [onlyTitle]
        ).items[0].outcome == .new)
    }

    @Test func aSuffixAtTheEndMayBeAParentAndAChild() throws {
        // At the same organisation the pair is a perhaps, never a merge and never new.
        let parent = Person(name: "Jonas Lindqvist", organisation: "Harbour", created: created)
        for name in [
            "Jonas Lindqvist Jr.", "Jonas Lindqvist Sr.", "Jonas Lindqvist II",
            "Jonas Lindqvist III", "Jonas Lindqvist IV"
        ] {
            let plan = ImportPlan(
                candidates: [ImportCandidate(name: name, organisation: "Harbour")], existing: [parent]
            )
            guard case .perhaps(let id) = plan.items[0].outcome else {
                Issue.record("\"\(name)\" should be a perhaps, not merged or new"); continue
            }
            #expect(id == parent.id)
            #expect(plan.apply([:], existing: [parent], now: now).isEmpty)
        }

        // The other way round too.
        let junior = Person(name: "Jonas Lindqvist Jr.", organisation: "Harbour", created: created)
        let plain = ImportPlan(
            candidates: [ImportCandidate(name: "Jonas Lindqvist", organisation: "Harbour")],
            existing: [junior]
        )
        guard case .perhaps(let id) = plain.items[0].outcome else {
            Issue.record("A missing suffix should be a perhaps too"); return
        }
        #expect(id == junior.id)

        // With the same phone number.
        let withPhone = Person(name: "Jonas Lindqvist", phones: ["+46 8 555 123 45"], created: created)
        let phonePlan = ImportPlan(
            candidates: [ImportCandidate(name: "Jonas Lindqvist Jr.", phones: ["08 555 123 45"])],
            existing: [withPhone]
        )
        guard case .perhaps(let phoneID) = phonePlan.items[0].outcome else {
            Issue.record("The same phone with a suffix should be a perhaps"); return
        }
        #expect(phoneID == withPhone.id)

        // Two people who both have the same ending match as usual.
        let sameEnding = ImportPlan(
            candidates: [ImportCandidate(name: "Jonas Lindqvist Jr.", organisation: "Harbour")],
            existing: [junior]
        )
        guard case .unchanged(let sameID) = sameEnding.items[0].outcome else {
            Issue.record("The same ending should match as usual"); return
        }
        #expect(sameID == junior.id)

        // Within one file the pair stays two people; the same ending merges as usual.
        let file = ImportPlan(candidates: [
            ImportCandidate(name: "Jonas Lindqvist Jr.", organisation: "Harbour"),
            ImportCandidate(name: "Jonas Lindqvist", organisation: "Harbour")
        ], existing: [])
        #expect(file.items.count == 2)
        let sameFile = ImportPlan(candidates: [
            ImportCandidate(name: "Jonas Lindqvist Jr.", organisation: "Harbour"),
            ImportCandidate(name: "Jonas Lindqvist Jr.", organisation: "Harbour")
        ], existing: [])
        #expect(sameFile.items.count == 1)
    }

    @Test func candidatesWithNoNameAreLeftOut() throws {
        let plan = ImportPlan(candidates: [
            ImportCandidate(name: ""),
            ImportCandidate(name: "   "),
            ImportCandidate(name: "\n\t\r\n", emails: ["someone@example.com"], phones: ["+44 20 7946 0958"]),
            ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"])
        ], existing: [])
        #expect(plan.items.map(\.candidate.name) == ["Amina Okello"])
        let saved = plan.apply([:], existing: [], now: now)
        #expect(saved.count == 1)
        #expect(saved[0].name == "Amina Okello")

        // Whatever the source: a blank name is left out even when its email matches a person.
        let original = Person(name: "Amina Okello", emails: ["amina@example.com"], created: created)
        let blankOnly = ImportPlan(
            candidates: [ImportCandidate(name: " ", emails: ["AMINA@example.com"])], existing: [original]
        )
        #expect(blankOnly.items.isEmpty)
        #expect(blankOnly.apply([:], existing: [original], now: now).isEmpty)
        // A decision cannot add what the plan left out.
        #expect(blankOnly.apply([0: .add], existing: [original], now: now).isEmpty)
    }

    @Test func sharedAddressChainChecksEachLink() throws {
        let first = ImportCandidate(name: "Mei Tanaka", emails: ["shared@example.com"])
        let second = ImportCandidate(
            name: "Rafael Costa", emails: ["shared@example.com"], phones: ["+44 20 7946 0958"]
        )
        let third = ImportCandidate(name: "Rafael Costa", phones: ["020 7946 0958"])
        let plan = ImportPlan(candidates: [first, second, third], existing: [])
        #expect(plan.items.map(\.id) == [0, 1])
        let merged = try #require(plan.items.last)
        #expect(merged.candidate.name == "Rafael Costa")
        #expect(merged.candidate.emails == ["shared@example.com"])
        #expect(merged.candidate.phones == ["+44 20 7946 0958"])
    }

    @Test func linkedInProfilesDecodePercentEncodedAccents() {
        let original = Person(
            name: "Élodie Åberg", linkedIn: "https://www.linkedin.com/in/élodie-åberg", created: created
        )
        for profile in [
            "https://uk.linkedin.com/in/%C3%89lodie-%C3%A5berg/?trk=network",
            "https://www.linkedin.com/in/%c3%a9lodie-%c3%85berg#about"
        ] {
            let candidate = ImportCandidate(name: "Élodie Åberg", linkedIn: profile)
            guard case .unchanged = ImportPlan(
                candidates: [candidate], existing: [original]
            ).items[0].outcome else {
                Issue.record("Expected encoded and unencoded profiles to match"); continue
            }
        }
    }

    @Test func twoCertainMatchesChooseTheStrongerAsPerhaps() {
        let byEmail = Person(name: "Amina Okello", emails: ["amina@example.com"], created: created)
        let byProfile = Person(
            name: "Amina Other", linkedIn: "https://www.linkedin.com/in/amina", created: created
        )
        let candidate = ImportCandidate(
            name: "Amina Okello", emails: ["AMINA@example.com"],
            linkedIn: "http://uk.linkedin.com/in/amina/"
        )
        guard case .perhaps(let id) = ImportPlan(
            candidates: [candidate], existing: [byEmail, byProfile]
        ).items[0].outcome else {
            Issue.record("Two certain matches must be ambiguous"); return
        }
        #expect(id == byEmail.id)
    }

    @Test func deletedPeopleAreIgnored() {
        let deleted = Person(
            name: "Amina Okello", emails: ["amina@example.com"], created: created, deleted: now
        )
        let candidate = ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"])
        let plan = ImportPlan(candidates: [candidate], existing: [deleted])
        guard case .new = plan.items[0].outcome else {
            Issue.record("Deleted people must not match"); return
        }
        #expect(plan.apply([0: .merge(deleted.id)], existing: [deleted], now: now).isEmpty)
    }

    @Test func joinedEntriesAreCountedOnEachItem() {
        let plan = ImportPlan(candidates: [
            ImportCandidate(name: "Amina Okello", organisation: "Baobab", emails: ["amina@example.com"]),
            ImportCandidate(name: "Amina Okello", organisation: "Baobab", emails: ["amina@work.example"]),
            ImportCandidate(name: "Jonas Lindqvist", organisation: "Baobab"),
            ImportCandidate(name: "Amina Okello", organisation: "Baobab", phones: ["+44 20 7946 0958"])
        ], existing: [])
        #expect(plan.items.map(\.candidate.name) == ["Amina Okello", "Jonas Lindqvist"])
        #expect(plan.items.map(\.entries) == [3, 1])

        let single = ImportPlan(candidates: [ImportCandidate(name: "Mei Tanaka")], existing: [])
        #expect(single.items[0].entries == 1)
    }

    @Test func certainImportDuplicatesBecomeOneStableItem() {
        let first = ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"])
        let duplicate = ImportCandidate(
            name: "Amina Okello", role: "Director", organisation: "Baobab",
            emails: ["AMINA@example.com", "other@example.com"], phones: ["+44 20 7946 0958"]
        )
        let other = ImportCandidate(name: "Jonas Lindqvist")
        let plan = ImportPlan(candidates: [first, duplicate, other], existing: [])
        #expect(plan.items.map(\.id) == [0, 1])
        #expect(plan.items[0].candidate.role == "Director")
        #expect(plan.items[0].candidate.organisation == "Baobab")
        #expect(plan.items[0].candidate.emails == ["amina@example.com", "other@example.com"])
        #expect(plan.items[0].candidate.phones == ["+44 20 7946 0958"])
        #expect(plan.items[1].candidate.name == "Jonas Lindqvist")
    }

    @Test func applyHonoursAddMergeAndSkipDecisions() throws {
        let target = Person(
            name: "Owner name", organisation: "Existing", emails: ["owner@example.com"], created: created
        )
        let candidates = [
            ImportCandidate(name: "Amina Okello"),
            ImportCandidate(name: "Jonas Lindqvist", role: "Engineer", emails: ["jonas@example.com"]),
            ImportCandidate(name: "Mei Tanaka")
        ]
        let plan = ImportPlan(candidates: candidates, existing: [target])
        let saved = plan.apply(
            [1: .merge(target.id), 2: .skip, 99: .add], existing: [target], now: now
        )
        #expect(saved.count == 2)
        #expect(saved[0].id == target.id)
        #expect(saved[0].name == "Owner name")
        #expect(saved[0].organisation == "Existing")
        #expect(saved[0].role == "Engineer")
        #expect(saved[0].emails == ["owner@example.com", "jonas@example.com"])
        #expect(saved[0].modified == now)
        #expect(saved[1].name == "Amina Okello")
        #expect(saved.contains { $0.name == "Mei Tanaka" } == false)
        #expect(try #require(saved.first).groupID == nil)
    }

    @Test func perhapsSkipsByDefaultAndCanBeMergedByDecision() {
        let original = Person(name: "Amina Okello", organisation: "Baobab", created: created)
        let candidate = ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"])
        let plan = ImportPlan(candidates: [candidate], existing: [original])
        #expect(plan.apply([:], existing: [original], now: now).isEmpty)
        let saved = plan.apply([0: .merge(original.id)], existing: [original], now: now)
        #expect(saved.count == 1)
        #expect(saved[0].emails == ["amina@example.com"])
    }

    @Test func severalImportsCanMergeIntoOneChangedPerson() {
        let original = Person(name: "Amina Okello", organisation: "Baobab", created: created)
        let candidates = [
            ImportCandidate(name: "First name", emails: ["first@example.com"]),
            ImportCandidate(name: "Second name", emails: ["second@example.com"])
        ]
        let plan = ImportPlan(candidates: candidates, existing: [original])
        let saved = plan.apply(
            [0: .merge(original.id), 1: .merge(original.id)], existing: [original], now: now
        )
        #expect(saved.count == 1)
        #expect(saved[0].name == "Amina Okello")
        #expect(saved[0].emails == ["first@example.com", "second@example.com"])
        #expect(saved[0].modified == now)
    }

    @Test func fiveThousandPeopleMatchQuickly() {
        let existing = (0..<5_000).map { index in
            Person(
                name: "Person \(index)", emails: ["person\(index)@example.com"], created: created
            )
        }
        let candidates = (0..<5_000).map { index in
            ImportCandidate(name: "Person \(index)", emails: ["PERSON\(index)@EXAMPLE.COM"])
        }
        let start = Date()
        let plan = ImportPlan(candidates: candidates, existing: existing)
        let elapsed = Date().timeIntervalSince(start)
        #expect(plan.items.count == 5_000)
        #expect(plan.items.allSatisfy { item in
            if case .unchanged = item.outcome { return true }
            return false
        })
        #if !DEBUG
        #expect(elapsed < 1.0)
        #endif
    }

    @Test func phoneMatchOutranksNameOrganisationMatch() {
        let byNameOrg = Person(name: "Amina Okello", organisation: "Baobab", created: created)
        let byPhone = Person(name: "Amina Okello", phones: ["+44 20 7946 0958"], created: created)
        let candidate = ImportCandidate(
            name: "Amina Okello", organisation: "Baobab", phones: ["02079460958"]
        )
        guard case .perhaps(let id) = ImportPlan(
            candidates: [candidate], existing: [byNameOrg, byPhone]
        ).items[0].outcome else {
            Issue.record("Two certain matches must be ambiguous"); return
        }
        #expect(id == byPhone.id)
    }

    @Test func equalStrengthCertainTieChoosesLowestID() throws {
        let firstID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let secondID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        let first = Person(id: firstID, name: "Amina Okello", emails: ["shared@example.com"], created: created)
        let second = Person(id: secondID, name: "A Okello", emails: ["shared@example.com"], created: created)
        let candidate = ImportCandidate(name: "Amina Okello", emails: ["SHARED@example.com"])
        guard case .perhaps(let id) = ImportPlan(
            candidates: [candidate], existing: [second, first]
        ).items[0].outcome else {
            Issue.record("Two certain matches must be ambiguous"); return
        }
        #expect(id == first.id)
    }

    @Test func certainMatchBeatsPerhapsMatch() {
        let certain = Person(name: "Amina Okello", emails: ["amina@example.com"], created: created)
        let sameNameOnly = Person(name: "Amina Okello", created: created)
        let candidate = ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"])
        guard case .unchanged(let id) = ImportPlan(
            candidates: [candidate], existing: [certain, sameNameOnly]
        ).items[0].outcome else {
            Issue.record("The certain match must win over the same-name possible match"); return
        }
        #expect(id == certain.id)
    }

    @Test func equalStrengthPerhapsTieChoosesLowestID() throws {
        let firstID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let secondID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        let first = Person(id: firstID, name: "Jonah Reed", created: created)
        let second = Person(id: secondID, name: "Jonah Reed", created: created)
        guard case .perhaps(let id) = ImportPlan(
            candidates: [ImportCandidate(name: "Jonah Reed")], existing: [second, first]
        ).items[0].outcome else {
            Issue.record("Expected a possible match"); return
        }
        #expect(id == first.id)
    }

    @Test func exactNamePerhapsOutranksSurnameOrganisationPerhaps() {
        let byName = Person(name: "Amina Okello", created: created)
        let byInitial = Person(name: "A Okello", organisation: "Baobab", created: created)
        let candidate = ImportCandidate(name: "Amina Okello", organisation: "Baobab")
        guard case .perhaps(let id) = ImportPlan(
            candidates: [candidate], existing: [byName, byInitial]
        ).items[0].outcome else {
            Issue.record("Expected a possible match"); return
        }
        #expect(id == byName.id)
    }

    @Test func longDuplicateChainMergesIntoOneItem() throws {
        let candidates = [
            ImportCandidate(name: "Ada Lovelace", emails: ["ada@example.com"]),
            ImportCandidate(name: "Ada Lovelace", emails: ["ada@example.com", "ada2@example.com"]),
            ImportCandidate(
                name: "Ada Lovelace", emails: ["ada2@example.com"],
                linkedIn: "https://www.linkedin.com/in/ada"
            ),
            ImportCandidate(
                name: "Ada Lovelace", phones: ["+44 20 7946 0958"],
                linkedIn: "https://www.linkedin.com/in/ada"
            ),
            ImportCandidate(name: "Ada Lovelace", phones: ["02079460958"])
        ]
        let plan = ImportPlan(candidates: candidates, existing: [])
        #expect(plan.items.count == 1)
        let merged = try #require(plan.items.first)
        #expect(merged.candidate.emails == ["ada@example.com", "ada2@example.com"])
        #expect(merged.candidate.linkedIn == "https://www.linkedin.com/in/ada")
        #expect(merged.candidate.phones == ["+44 20 7946 0958"])
    }

    @Test func oneFileKeepsRelativesWithOnePhoneApart() {
        let candidates = [
            ImportCandidate(name: "Amina Okello", phones: ["+44 20 7946 0958"]),
            ImportCandidate(name: "Jonah Okello", phones: ["02079460958"]),
            ImportCandidate(name: "A. Okello", phones: ["02079460958"])
        ]
        let plan = ImportPlan(candidates: candidates, existing: [])
        #expect(plan.items.map(\.candidate.name) == ["Amina Okello", "Jonah Okello"])
    }

    @Test func fileDetailsAreUsedOnlyWhenTheMergeAsksForThem() throws {
        let original = Person(
            name: "Amina Okello", role: "Partner", organisation: "Baobab",
            emails: ["amina@example.com"], caresAbout: "Forests", created: created
        )
        let candidate = ImportCandidate(
            name: "Amina Okello", role: "Director", organisation: "Baobab East",
            emails: ["amina@example.com", "other@example.com"]
        )
        let plan = ImportPlan(candidates: [candidate], existing: [original])

        let kept = try #require(plan.apply([:], existing: [original], now: now).first)
        #expect(kept.role == "Partner")
        #expect(kept.organisation == "Baobab")
        #expect(kept.emails == ["amina@example.com", "other@example.com"])

        let used = try #require(plan.apply(
            [0: .merge(original.id, useFileDetails: true)], existing: [original], now: now
        ).first)
        #expect(used.role == "Director")
        #expect(used.organisation == "Baobab East")
        #expect(used.emails == kept.emails)
        #expect(used.caresAbout == "Forests")
        #expect(used.modified == now)
    }

    @Test func usingFileDetailsUpdatesTheModifiedDayForADetailsOnlyChange() throws {
        let original = Person(
            name: "Mei Tanaka", role: "Partner", organisation: "Baobab",
            emails: ["mei@example.com"], created: created
        )
        let candidate = ImportCandidate(name: "Mei Tanaka", role: "Director", organisation: "Baobab")
        let plan = ImportPlan(candidates: [candidate], existing: [original])
        let saved = try #require(plan.apply(
            [0: .merge(original.id, useFileDetails: true)], existing: [original], now: now
        ).first)
        #expect(saved.role == "Director")
        #expect(saved.modified == now)
    }

    @Test func differencesNameEveryFieldThatDiffers() {
        let person = Person(
            name: "Amina Okello", role: "Director", organisation: "OldCo",
            linkedIn: "https://www.linkedin.com/in/amina-one",
            birthday: Birthday(day: 3, month: 5, year: 1985), created: created
        )
        let candidate = ImportCandidate(
            name: "Amina Okello", role: "CEO", organisation: "NewCo",
            linkedIn: "https://www.linkedin.com/in/amina-two",
            birthday: Birthday(day: 4, month: 5, year: 1985)
        )
        let all = ImportPlan.differences(candidate, person)
        #expect(all == [.role, .organisation, .linkedIn, .birthday])

        // A blank field in the file never differs, and a matching one does not either.
        let same = ImportPlan.differences(
            ImportCandidate(
                name: "Amina Okello", role: "Director", organisation: "OldCo",
                linkedIn: "https://uk.linkedin.com/in/amina-one/",
                birthday: Birthday(day: 3, month: 5, year: 1985)
            ),
            person
        )
        #expect(same.isEmpty)
        let blank = ImportPlan.differences(
            ImportCandidate(name: "Amina Okello", role: "  ", organisation: ""), person
        )
        #expect(blank.isEmpty)

        // A profile only differs when both are filled and they conflict.
        #expect(ImportPlan.differences(ImportCandidate(name: "Amina Okello"), person).isEmpty)
        let other = Person(name: "Amina Okello", linkedIn: "", created: created)
        #expect(ImportPlan.differences(
            ImportCandidate(name: "Amina Okello", linkedIn: "https://www.linkedin.com/in/amina-two"), other
        ).isEmpty)

        // A birthday only differs when both are there and they are not the same day.
        let without = Person(name: "Amina Okello", created: created)
        #expect(ImportPlan.differences(
            ImportCandidate(name: "Amina Okello", birthday: Birthday(day: 4, month: 5, year: 1985)), without
        ).isEmpty)
        #expect(ImportPlan.differences(
            ImportCandidate(name: "Amina Okello", birthday: Birthday(day: 4, month: 5, year: 1985)), person
        ) == [.birthday])
    }

    @Test func usingFileDetailsTakesLinkedInAndBirthdayToo() throws {
        let original = Person(
            name: "Amina Okello", role: "Director", organisation: "OldCo",
            emails: ["amina@example.com"],
            linkedIn: "https://www.linkedin.com/in/amina-one",
            birthday: Birthday(day: 3, month: 5, year: 1985), created: created
        )
        let candidate = ImportCandidate(
            name: "Amina Okello", role: "CEO", organisation: "NewCo",
            emails: ["amina@example.com"], phones: ["+44 20 7946 0958"],
            linkedIn: "https://www.linkedin.com/in/amina-two",
            birthday: Birthday(day: 4, month: 5, year: 1985)
        )
        let plan = ImportPlan(candidates: [candidate], existing: [original])

        // The shared email and agreeing name make this a certain match, so the owner's answer decides.
        guard case .same(let matched) = plan.items[0].outcome else {
            Issue.record("Expected a certain match, got \(plan.items[0].outcome)"); return
        }
        #expect(matched == original.id)
        let kept = try #require(plan.apply(
            [0: .merge(original.id)], existing: [original], now: now
        ).first)
        #expect(kept.role == "Director")
        #expect(kept.organisation == "OldCo")
        #expect(kept.linkedIn == original.linkedIn)
        #expect(kept.birthday == original.birthday)

        let used = try #require(plan.apply(
            [0: .merge(original.id, useFileDetails: true)], existing: [original], now: now
        ).first)
        #expect(used.role == "CEO")
        #expect(used.organisation == "NewCo")
        #expect(used.linkedIn == candidate.linkedIn)
        #expect(used.birthday == candidate.birthday)
        #expect(used.modified == now)

        // A blank file field still never erases what is there.
        let blank = ImportPlan(
            candidates: [ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"], phones: ["+44 20 7946 0958"])],
            existing: [original]
        )
        let still = try #require(blank.apply(
            [0: .merge(original.id, useFileDetails: true)], existing: [original], now: now
        ).first)
        #expect(still.role == "Director")
        #expect(still.linkedIn == original.linkedIn)
        #expect(still.birthday == original.birthday)
    }

    @Test func usingFileDetailsDoesNotEraseThemWithBlankValues() throws {
        let original = Person(
            name: "Jonas Lindqvist", role: "Partner", organisation: "Baobab",
            emails: ["jonas@example.com"], created: created
        )
        let candidate = ImportCandidate(
            name: "Jonas Lindqvist", role: " \r\n", organisation: "", emails: ["other@example.com"]
        )
        let plan = ImportPlan(candidates: [candidate], existing: [original])
        let saved = try #require(plan.apply(
            [0: .merge(original.id, useFileDetails: true)], existing: [original], now: now
        ).first)
        #expect(saved.role == "Partner")
        #expect(saved.organisation == "Baobab")
        #expect(saved.emails == ["jonas@example.com", "other@example.com"])
        #expect(saved.modified == now)
    }

    @Test func matchingAgainWithNoLibraryChangeKeepsTheWholeReview() {
        let original = Person(
            name: "Amina Okello", emails: ["amina@example.com"], created: created
        )
        let plan = ImportPlan(candidates: [
            ImportCandidate(name: "Amina Okello", emails: ["AMINA@example.com"]),
            ImportCandidate(name: "Amina Okello", role: "Director", emails: ["amina@example.com"]),
            ImportCandidate(name: "Jonas Lindqvist")
        ], existing: [original])
        let decisions: [Int: ImportPlan.Decision] = [0: .merge(original.id), 1: .add]
        #expect(plan.items.map(\.entries) == [2, 1])

        let matched = plan.matchedAgain(to: [original], keeping: decisions)
        #expect(matched.plan.items.map(\.id) == plan.items.map(\.id))
        #expect(matched.plan.items.map(\.candidate) == plan.items.map(\.candidate))
        #expect(matched.plan.items.map(\.entries) == plan.items.map(\.entries))
        #expect(matched.plan.items.map(\.outcome) == plan.items.map(\.outcome))
        #expect(matched.decisions == decisions)
    }

    @Test func matchingAgainDropsOnlyAnswersWhoseOutcomeChanged() {
        let candidates = [
            ImportCandidate(name: "Amina Okello", role: "Director", emails: ["amina@example.com"]),
            ImportCandidate(name: "Mei Tanaka", linkedIn: "https://linkedin.com/in/mei"),
            ImportCandidate(name: "Jonas Lindqvist"),
            ImportCandidate(name: "Rafael Costa")
        ]
        let plan = ImportPlan(candidates: candidates, existing: [])
        #expect(plan.items.map(\.outcome) == [.new, .new, .new, .new])
        let decisions: [Int: ImportPlan.Decision] = [0: .add, 1: .add, 2: .add, 3: .skip]
        let amina = Person(
            name: "Amina Okello", emails: ["AMINA@example.com"], created: created
        )
        let mei = Person(
            name: "Mei Tanaka", linkedIn: "https://uk.linkedin.com/in/mei/", created: created
        )
        let existing = [amina, mei]

        let matched = plan.matchedAgain(to: existing, keeping: decisions)
        #expect(matched.plan.items.map(\.id) == plan.items.map(\.id))
        #expect(matched.plan.items.map(\.candidate) == plan.items.map(\.candidate))
        #expect(matched.plan.items.map(\.entries) == plan.items.map(\.entries))
        #expect(matched.plan.items[0].outcome == .same(amina.id))
        #expect(matched.plan.items[1].outcome == .unchanged(mei.id))
        #expect(matched.plan.items[2].outcome == .new)
        #expect(matched.plan.items[3].outcome == .new)
        #expect(matched.decisions == [2: .add, 3: .skip])

        let saved = matched.plan.apply(matched.decisions, existing: existing, now: now)
        #expect(saved.count == 2)
        #expect(saved.filter { $0.id == amina.id }.count == 1)
        #expect(saved.contains { $0.id == mei.id } == false)
        #expect((existing + saved).filter { $0.name == "Amina Okello" }.count == 2)
        #expect(Set((existing + saved).filter { $0.name == "Amina Okello" }.map(\.id)) == [amina.id])
        #expect((existing + saved).filter { $0.name == "Mei Tanaka" }.count == 1)
        #expect(saved.filter { $0.name == "Jonas Lindqvist" }.count == 1)
        #expect(saved.contains { $0.name == "Rafael Costa" } == false)
    }

    @Test func oddInputDoesNotCrashOrCreateBlankContacts() {
        let candidate = ImportCandidate(
            name: "👩🏽‍💻 שלום", emails: ["", "  ", "SAME@example.com", "same@example.com"],
            phones: ["", "abc", "+44 20 7946 0958", "02079460958"]
        )
        let saved = ImportPlan(candidates: [candidate], existing: []).apply([:], existing: [], now: now)
        #expect(saved.count == 1)
        #expect(saved[0].emails == ["SAME@example.com"])
        #expect(saved[0].phones == ["+44 20 7946 0958"])
    }
}

@Test func relativesWithOneHomePhoneStayTwoPeople() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let anna = Person(name: "Anna Lin", phones: ["+49 30 5550 1234"], created: now, modified: now)
    let ben = ImportCandidate(name: "Ben Lin", phones: ["030 5550 1234"])
    #expect(ImportPlan(candidates: [ben], existing: [anna]).items.map(\.outcome) == [.perhaps(anna.id)])

    let both = [ImportCandidate(name: "Anna Lin", phones: ["030 5550 1234"]), ben]
    #expect(ImportPlan(candidates: both, existing: []).items.count == 2)
    #expect(ImportPlan(candidates: both, existing: [anna]).items.map(\.outcome) == [.unchanged(anna.id), .perhaps(anna.id)])
}

@Test func onlyFieldsThatBothSidesFillAreDifferences() {
    let person = Person(name: "Amina Okello", role: "", organisation: "OldCo", linkedIn: "https://www.linkedin.com/in/amina")
    let candidate = ImportCandidate(
        name: "Amina Okello", role: "Director", organisation: " OldCo ",
        linkedIn: "linkedin.com/in/amina/", birthday: Birthday(day: 3, month: 5)
    )
    // An empty field is simply filled in, and two spellings of one address are the same.
    #expect(ImportPlan.differences(candidate, person).isEmpty)
}

@Test func theFileOnlyReplacesWhatTheReviewShowedAsDifferent() {
    let person = Person(
        name: "Amina Okello", role: "Director", organisation: "OldCo", linkedIn: "https://www.linkedin.com/in/amina"
    )
    let candidate = ImportCandidate(
        name: "Amina Okello", role: "CEO", organisation: " OldCo ", linkedIn: "linkedin.com/in/amina/"
    )
    let plan = ImportPlan(candidates: [candidate], existing: [person])
    let updated = plan.apply([0: .merge(person.id, useFileDetails: true)], existing: [person], now: Date())
    #expect(updated.first?.role == "CEO")
    #expect(updated.first?.organisation == "OldCo")
    #expect(updated.first?.linkedIn == "https://www.linkedin.com/in/amina")
}

@Test func twoBirthdaysUnderOneNameAndCompanyAreTwoPeople() {
    let father = ImportCandidate(name: "John Example", organisation: "Acme", birthday: Birthday(day: 3, month: 5, year: 1955))
    let son = ImportCandidate(name: "John Example", organisation: "Acme", birthday: Birthday(day: 9, month: 8, year: 1988))
    #expect(ImportPlan(candidates: [father, son], existing: []).items.map(\.entries) == [1, 1])
}

/// What the review of Contacts does: everybody new is left out until the owner ticks them.
@Suite struct LeavingNewOutTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let amina = Person(name: "Amina Okello", role: "Director", emails: ["amina@example.com"])
    private let candidates = [
        ImportCandidate(name: "Amina Okello", organisation: "Baobab", emails: ["amina@example.com"]),
        ImportCandidate(name: "Mei Tanaka", emails: ["mei@example.com"]),
        ImportCandidate(name: "Jonas Lindqvist", emails: ["jonas@example.com"]),
    ]

    @Test func everybodyNewBeginsLeftOutOnlyWhenAsked() {
        let plan = ImportPlan(candidates: candidates, existing: [amina])
        #expect(plan.startingDecisions(leavingNewOut: false) == [:])
        #expect(plan.startingDecisions(leavingNewOut: true) == [1: .skip, 2: .skip])
    }

    @Test func somebodyWhoBecomesNewIsLeftOutToo() {
        let plan = ImportPlan(candidates: candidates, existing: [amina])
        var decisions = plan.startingDecisions(leavingNewOut: true)
        decisions[1] = .add
        // Amina was deleted while the review was open, so her row now offers somebody new.
        let again = plan.matchedAgain(to: [], keeping: decisions, leavingNewOut: true)
        #expect(again.plan.items.map(\.outcome) == [.new, .new, .new])
        #expect(again.decisions == [0: .skip, 1: .add, 2: .skip])
        #expect(again.plan.apply(again.decisions, existing: [], now: now).map(\.name) == ["Mei Tanaka"])
    }

    @Test func somebodyAddedMeanwhileIsFilledInLikeEverybodyAlreadyHere() {
        let plan = ImportPlan(candidates: candidates, existing: [])
        let decisions = plan.startingDecisions(leavingNewOut: true)
        let again = plan.matchedAgain(to: [amina], keeping: decisions, leavingNewOut: true)
        #expect(again.plan.items[0].outcome == .same(amina.id))
        #expect(again.decisions == [1: .skip, 2: .skip])
        let saved = again.plan.apply(again.decisions, existing: [amina], now: now)
        #expect(saved.map(\.id) == [amina.id])
        #expect(saved.first?.organisation == "Baobab")
    }

    @Test func somebodyAlreadyHereWhomTheOwnerLeftOutStaysOut() {
        let plan = ImportPlan(candidates: candidates, existing: [amina])
        var decisions = plan.startingDecisions(leavingNewOut: true)
        decisions[0] = .skip
        // The same address is on a second card now, and hers may be somebody else.
        let other = Person(name: "Amina Okello")
        let again = plan.matchedAgain(to: [other], keeping: decisions, leavingNewOut: true)
        #expect(again.plan.items[0].outcome == .perhaps(other.id))
        #expect(again.decisions[0] == .skip)
        #expect(again.plan.apply(again.decisions, existing: [other], now: now).isEmpty)
    }
}
