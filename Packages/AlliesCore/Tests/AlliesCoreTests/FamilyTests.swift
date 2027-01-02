import Foundation
import Testing
@testable import AlliesCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private let aminaID = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")!
private let jonasID = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000002")!
private let leoID = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000003")!
private let carlaID = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000004")!
private let fixed = Date(timeIntervalSince1970: 1_790_000_000)
private let later = Date(timeIntervalSince1970: 1_791_000_000)

private func person(_ id: UUID, _ name: String, family: [FamilyMember] = [], deleted: Date? = nil) -> Person {
    Person(id: id, name: name, family: family, created: fixed, deleted: deleted)
}

private func member(
    _ relation: FamilyRelation, _ name: String, personID: Person.ID? = nil,
    birthday: Birthday? = nil, note: String = ""
) -> FamilyMember {
    FamilyMember(relation: relation, personID: personID, name: name, birthday: birthday, note: note)
}

private func entry(
    relation: FamilyRelation = .child, name: String = "Leo", birthday: Birthday? = nil,
    person: Person? = nil, through: Person? = nil, note: String = ""
) -> FamilyEntry {
    FamilyEntry(
        id: UUID(), owner: aminaID,
        member: member(relation, name, personID: person?.id, birthday: birthday, note: note),
        relation: relation, person: person, name: name, through: through
    )
}

// MARK: Relations

@Test func relationTitlesAndInverses() {
    #expect(FamilyRelation.partner.title == "Partner")
    #expect(FamilyRelation.child.title == "Child")
    #expect(FamilyRelation.parent.title == "Parent")
    #expect(FamilyRelation.sibling.title == "Brother or sister")
    #expect(FamilyRelation.relative.title == "Relative")
    #expect(FamilyRelation.child.inverse == .parent)
    #expect(FamilyRelation.parent.inverse == .child)
    #expect(FamilyRelation.partner.inverse == .partner)
    #expect(FamilyRelation.sibling.inverse == .sibling)
    #expect(FamilyRelation.relative.inverse == .relative)
}

// MARK: Birthday

@Test func birthdayRefusesImpossibleDates() {
    #expect(Birthday(day: 30, month: 2, year: 2027) == nil)
    #expect(Birthday(day: 29, month: 2, year: 2027) == nil)
    #expect(Birthday(day: 29, month: 2, year: 2028) != nil)
    #expect(Birthday(day: 29, month: 2) != nil)
    #expect(Birthday(day: 31, month: 4, year: 2027) == nil)
    #expect(Birthday(day: 1, month: 13, year: 2027) == nil)
    #expect(Birthday(day: 3, month: 11, year: 2025)?.year == 2025)
}

@Test func birthdayStoredAsOneString() throws {
    let withYear = Birthday(day: 3, month: 11, year: 2025)!
    let withoutYear = Birthday(day: 3, month: 11)!
    #expect(withYear.description == "2025-11-03")
    #expect(withoutYear.description == "--11-03")
    #expect(Birthday("2025-11-03") == withYear)
    #expect(Birthday("--11-03") == withoutYear)
    #expect(Birthday("2027-02-29") == nil)
    #expect(Birthday("nonsense") == nil)
    let data = try JSONEncoder().encode([withYear, withoutYear])
    #expect(try JSONDecoder().decode([Birthday].self, from: data) == [withYear, withoutYear])
    #expect(String(data: data, encoding: .utf8)!.contains("\"2025-11-03\""))
    #expect(String(data: data, encoding: .utf8)!.contains("\"--11-03\""))
}

@Test func nextBirthdayCountsTodayAndHandlesLeapDayAndFuture() {
    let born = Birthday(day: 3, month: 11, year: 2025)!
    #expect(born.next(from: day("2026-11-03")) == day("2026-11-03"))
    #expect(born.next(from: day("2026-12-01")) == day("2027-11-03"))
    #expect(born.next(from: day("2026-11-02")) == day("2026-11-03"))
    let leap = Birthday(day: 29, month: 2)!
    #expect(leap.next(from: day("2027-01-01")) == day("2027-02-28"))
    #expect(leap.next(from: day("2028-01-01")) == day("2028-02-29"))
    let expected = Birthday(day: 9, month: 3, year: 2027)!
    #expect(expected.next(from: day("2027-01-06")) == day("2027-03-09"))
    let noYear = Birthday(day: 2, month: 1)!
    #expect(noYear.next(from: day("2026-12-30")) == day("2027-01-02"))
}

@Test func turningGivesAgeReachedOrNilWithoutYear() {
    let born = Birthday(day: 3, month: 11, year: 2020)!
    #expect(born.turning(on: day("2026-11-02")) == 5)
    #expect(born.turning(on: day("2026-11-03")) == 6)
    #expect(Birthday(day: 3, month: 11)?.turning(on: day("2026-11-03")) == nil)
    let leap = Birthday(day: 29, month: 2, year: 2024)!
    #expect(leap.turning(on: day("2027-02-27")) == 2)
    #expect(leap.turning(on: day("2027-02-28")) == 3)
}

// MARK: Reading records

@Test func familyMemberRoundTripsAndToleratesOddWords() throws {
    let original = member(.partner, "Jonas Lindqvist", personID: jonasID, birthday: Birthday(day: 3, month: 11, year: 2025), note: "Met at work")
    let copy = try JSONDecoder().decode(FamilyMember.self, from: JSONEncoder().encode(original))
    #expect(copy == original)

    let json = """
    {"id":"AAAAAAAA-0000-0000-0000-000000000009","relation":"cousin","name":"Bo","birthday":"not a date"}
    """
    let decoded = try JSONDecoder().decode(FamilyMember.self, from: Data(json.utf8))
    #expect(decoded.relation == .relative)
    #expect(decoded.birthday == nil)
    #expect(decoded.note == "")
}

@Test func recordFromBeforeTheFamilyFieldReadsAsEmpty() throws {
    let json = """
    {"id":"AAAAAAAA-0000-0000-0000-000000000001","name":"Amina Okello","role":"","organisation":"",
     "emails":[],"phones":[],"linkedIn":"","tags":[],"caresAbout":"","promised":"",
     "history":[],"created":800000000,"modified":800000000}
    """
    let decoded = try JSONDecoder().decode(Person.self, from: Data(json.utf8))
    #expect(decoded.family == [])
    #expect(decoded.name == "Amina Okello")
}

@Test func oneDamagedMemberNeverMakesThePersonUnreadable() throws {
    let json = """
    {"id":"AAAAAAAA-0000-0000-0000-000000000001","name":"Amina Okello","family":[
      "oops",
      {"id":"AAAAAAAA-0000-0000-0000-000000000010","relation":"child","name":"Leo","birthday":"soon"},
      {"relation":"child"},
      {"id":"AAAAAAAA-0000-0000-0000-000000000011","relation":"wizard","name":"Bo"}
    ],"history":[],"created":800000000,"modified":800000000}
    """
    let decoded = try JSONDecoder().decode(Person.self, from: Data(json.utf8))
    #expect(decoded.family.count == 2)
    #expect(decoded.family[0].name == "Leo")
    #expect(decoded.family[0].birthday == nil)
    #expect(decoded.family[1].relation == .relative)

    let wrongType = """
    {"id":"AAAAAAAA-0000-0000-0000-000000000001","name":"Amina Okello","family":"nope",
     "history":[],"created":800000000,"modified":800000000}
    """
    #expect(try JSONDecoder().decode(Person.self, from: Data(wrongType.utf8)).family == [])
}

// MARK: The index

@Test func ownMembersShowTodayNameOfLinkedContactOrStoredName() {
    let amina = person(aminaID, "Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: jonasID),
        member(.child, "Leo", birthday: Birthday(day: 3, month: 11, year: 2025)),
        member(.relative, "Unknown Uncle", personID: UUID()),
    ])
    let jonas = person(jonasID, "Jonas L.", family: [])
    let entries = FamilyIndex(people: [amina, jonas]).entries(for: aminaID)
    #expect(entries.count == 3)
    let partner = entries.first { $0.relation == .partner }
    #expect(partner?.person?.id == jonasID)
    #expect(partner?.name == "Jonas L.")
    let child = entries.first { $0.relation == .child }
    #expect(child?.person == nil)
    #expect(child?.name == "Leo")
    #expect(child?.member.birthday == Birthday(day: 3, month: 11, year: 2025))
    let relative = entries.first { $0.relation == .relative }
    #expect(relative?.person == nil)
    #expect(relative?.name == "Unknown Uncle")
}

@Test func aLinkStoredOnceIsSeenOnBothPagesWithInverseRelation() {
    let amina = person(aminaID, "Amina Okello", family: [
        member(.child, "Amina Okello", personID: aminaID), // self-link is never shown
        member(.partner, "Jonas Lindqvist", personID: jonasID),
    ])
    let jonas = person(jonasID, "Jonas Lindqvist", family: [
        member(.partner, "Amina Okello", personID: aminaID),
    ])
    let carla = person(carlaID, "Carla Diaz", family: [
        FamilyMember(
            relation: .parent, personID: aminaID, name: "Amina Okello",
            birthday: Birthday(day: 1, month: 5, year: 1970), note: "Loves trains"
        ),
    ])
    let index = FamilyIndex(people: [amina, jonas, carla])

    let aminasEntries = index.entries(for: aminaID)
    #expect(aminasEntries.count == 2)
    #expect(aminasEntries.contains { $0.person?.id == jonasID && $0.relation == .partner })
    let carlaEntry = aminasEntries.first { $0.person?.id == carlaID }
    #expect(carlaEntry?.relation == .child)
    #expect(carlaEntry?.owner == carlaID)
    // What Carla's page says about Amina never stands beside Carla's own name.
    #expect(carlaEntry?.member.birthday == nil)
    #expect(carlaEntry?.member.note == "")

    let jonasEntries = index.entries(for: jonasID)
    #expect(jonasEntries.count == 1)
    #expect(jonasEntries[0].person?.id == aminaID)
    #expect(jonasEntries[0].relation == .partner)

    let carlasEntries = index.entries(for: carlaID)
    #expect(carlasEntries.count == 1)
    #expect(carlasEntries[0].person?.id == aminaID)
    #expect(carlasEntries[0].relation == .parent)
    // A linked contact shows their own birthday, else the stored one; Amina has none.
    #expect(carlasEntries[0].member.birthday == Birthday(day: 1, month: 5, year: 1970))

    #expect(index.entries(for: UUID()).isEmpty)
}

@Test func libraryDeletionOfAPartnerWithAChildFallsBackToStoredNameAndLosesTheChild() {
    let amina = person(aminaID, "Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: jonasID),
    ])
    let jonas = person(jonasID, "Jonas Lindqvist", family: [member(.child, "Leo")])
    var library = Library(people: [amina, jonas])
    library.deletePerson(jonasID, now: later)

    let entries = FamilyIndex(people: library.people).entries(for: aminaID)
    #expect(entries.count == 1)
    #expect(entries[0].name == "Jonas Lindqvist")
    #expect(entries[0].person == nil)
    #expect(entries[0].member.personID == jonasID)
    #expect(!entries.contains { $0.relation == .child })
}

@Test func restoringAPartnerDeletedThroughTheLibraryBringsTheChildBack() {
    let amina = person(aminaID, "Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: jonasID),
    ])
    let jonas = person(jonasID, "Jonas Lindqvist", family: [
        member(.child, "Leo", birthday: Birthday(day: 3, month: 11, year: 2025)),
    ])
    let backup = Backup(created: fixed, people: [amina, jonas], groups: [])
    var library = Library(people: [amina, jonas])
    library.deletePerson(jonasID, now: later)
    #expect(FamilyIndex(people: library.people).entries(for: aminaID).count == 1)

    library.restore(backup, now: later)

    let entries = FamilyIndex(people: library.people).entries(for: aminaID)
    #expect(entries.count == 2)
    #expect(entries[0].relation == .partner)
    #expect(entries[0].person?.id == jonasID)
    #expect(entries[0].name == "Jonas Lindqvist")
    let child = entries.first { $0.name == "Leo" }
    #expect(child?.relation == .child)
    #expect(child?.member.birthday == Birthday(day: 3, month: 11, year: 2025))
    #expect(child?.through?.id == jonasID)
    #expect(child?.owner == jonasID)
}

@Test func circleOfThreeDoesNotLoop() {
    let a = person(aminaID, "A", family: [member(.sibling, "B", personID: jonasID)])
    let b = person(jonasID, "B", family: [member(.sibling, "C", personID: carlaID)])
    let c = person(carlaID, "C", family: [member(.sibling, "A", personID: aminaID)])
    let index = FamilyIndex(people: [a, b, c])
    let entriesA = index.entries(for: aminaID)
    #expect(entriesA.count == 2)
    #expect(Set(entriesA.map(\.name)) == ["B", "C"])
    #expect(entriesA.allSatisfy { $0.relation == .sibling })
    #expect(index.entries(for: jonasID).count == 2)
    #expect(index.entries(for: carlaID).count == 2)
}

@Test func partnerChildrenComeThroughThePartnerButNotFromOtherRelations() {
    let amina = person(aminaID, "Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: jonasID),
        member(.sibling, "Carla Diaz", personID: carlaID),
    ])
    let jonas = person(jonasID, "Jonas Lindqvist", family: [
        member(.child, "Leo", birthday: Birthday(day: 3, month: 11, year: 2025)),
    ])
    let carla = person(carlaID, "Carla Diaz", family: [
        member(.child, "Maya", birthday: Birthday(day: 1, month: 6, year: 2030)),
    ])
    let entries = FamilyIndex(people: [amina, jonas, carla]).entries(for: aminaID)
    let names = entries.map(\.name)
    #expect(names.contains("Jonas Lindqvist"))
    #expect(names.contains("Leo"))
    #expect(!names.contains("Maya"))
    let leo = entries.first { $0.name == "Leo" }
    #expect(leo?.through?.id == jonasID)
    #expect(leo?.owner == jonasID)
}

@Test func partnerFromTheOtherSideAlsoBringsChildrenThrough() {
    let amina = person(aminaID, "Amina Okello")
    let jonas = person(jonasID, "Jonas Lindqvist", family: [
        member(.partner, "Amina Okello", personID: aminaID),
        member(.child, "Leo"),
    ])
    let entries = FamilyIndex(people: [amina, jonas]).entries(for: aminaID)
    #expect(entries.count == 2)
    #expect(entries[0].relation == .partner && entries[0].person?.id == jonasID)
    #expect(entries[1].relation == .child && entries[1].through?.id == jonasID)
}

@Test func stepChildSkippedWhenAAlreadyListsSameContactOrSameFoldedName() {
    let amina = person(aminaID, "Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: jonasID),
        member(.child, "Leo", personID: leoID),
        member(.child, "Sam"),
    ])
    let jonas = person(jonasID, "Jonas Lindqvist", family: [
        member(.child, "Leo Lindqvist", personID: leoID),
        member(.child, "sam"),
        member(.child, "Bo"),
    ])
    let entries = FamilyIndex(people: [amina, jonas]).entries(for: aminaID)
    let names = entries.map(\.name)
    #expect(names == ["Jonas Lindqvist", "Leo", "Sam", "Bo"])
    #expect(entries.filter { $0.name == "Leo" }.count == 1)
    // The linked contact is not in the library here, so the stored name is used.
    #expect(entries.first { $0.name == "Leo" }?.person == nil)
    #expect(entries.first { $0.name == "Sam" }?.through == nil)
    #expect(entries.first { $0.name == "Bo" }?.through?.id == jonasID)
}

@Test func stepChildrenWithTheSameNameButDifferentBirthdaysBothAppear() throws {
    let first = try #require(Birthday(day: 9, month: 1, year: 2024))
    let second = try #require(Birthday(day: 10, month: 2, year: 2025))
    let amina = person(aminaID, "Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: jonasID),
        member(.child, "Sam", birthday: first),
    ])
    let jonas = person(jonasID, "Jonas Lindqvist", family: [
        member(.child, "sam", birthday: second),
    ])
    let entries = FamilyIndex(people: [amina, jonas]).entries(for: aminaID)
    let sams = entries.filter { Text.folded($0.name) == "sam" }
    #expect(sams.count == 2)
    #expect(Set(sams.compactMap(\.member.birthday)) == [first, second])
}

@Test func stepChildrenWithCompatibleMissingBirthdaysAreStillOne() throws {
    let withYear = try #require(Birthday(day: 9, month: 1, year: 2024))
    let withoutYear = try #require(Birthday(day: 9, month: 1))
    for (own, partner) in [(withYear, withoutYear), (withoutYear, withYear), (nil, withYear), (withYear, nil)] {
        let amina = person(aminaID, "Amina Okello", family: [
            member(.partner, "Jonas Lindqvist", personID: jonasID),
            member(.child, "Sam", birthday: own),
        ])
        let jonas = person(jonasID, "Jonas Lindqvist", family: [
            member(.child, "sam", birthday: partner),
        ])
        let sams = FamilyIndex(people: [amina, jonas]).entries(for: aminaID)
            .filter { Text.folded($0.name) == "sam" }
        #expect(sams.count == 1)
    }
}

@Test func anIncomingLinkShowsTheLinkOwnersBirthdayNotThePagesPerson() throws {
    let aminaBirthday = try #require(Birthday(day: 5, month: 5, year: 1990))
    let jonasBirthday = try #require(Birthday(day: 3, month: 11, year: 1980))
    let amina = Person(
        id: aminaID, name: "Amina Okello", birthday: aminaBirthday,
        family: [member(.partner, "Jonas Lindqvist", personID: jonasID)], created: fixed
    )
    let jonas = Person(
        id: jonasID, name: "Jonas Lindqvist", birthday: jonasBirthday, created: fixed
    )
    let index = FamilyIndex(people: [amina, jonas])
    let partner = try #require(index.entries(for: jonasID).first { $0.person?.id == aminaID })
    #expect(partner.name == "Amina Okello")
    #expect(partner.member.birthday == aminaBirthday)

    let csv = CSVExport.people([amina, jonas], groups: [])
    let jonasRow = csv.components(separatedBy: "\r\n").first { $0.hasPrefix("Jonas Lindqvist,") }
    #expect(jonasRow?.contains("Amina Okello (partner, 1990-05-05)") == true)
    #expect(jonasRow?.contains("1980-11-03)") == false)
}

@Test func twinsBothAppearOrderedByName() {
    let amina = person(aminaID, "Amina Okello", family: [
        member(.child, "Bo", birthday: Birthday(day: 10, month: 5, year: 2024)),
        member(.child, "Ana", birthday: Birthday(day: 10, month: 5, year: 2024)),
    ])
    let entries = FamilyIndex(people: [amina]).entries(for: aminaID)
    #expect(entries.map(\.name) == ["Ana", "Bo"])
}

@Test func entriesAreOrderedByRelationThenAgeThenName() {
    let amina = person(aminaID, "Amina Okello", family: [
        member(.relative, "Zed"),
        member(.child, "Kid"),
        member(.parent, "Mum"),
        member(.partner, "Jonas Lindqvist", personID: jonasID),
        member(.sibling, "Sis"),
        member(.child, "Young", birthday: Birthday(day: 1, month: 6, year: 2023)),
        member(.child, "Old", birthday: Birthday(day: 1, month: 1, year: 2020)),
    ])
    let jonas = person(jonasID, "Jonas Lindqvist")
    let names = FamilyIndex(people: [amina, jonas]).entries(for: aminaID).map(\.name)
    #expect(names == ["Jonas Lindqvist", "Old", "Young", "Kid", "Mum", "Sis", "Zed"])
}

@Test func stepChildrenComeRightAfterOwnChildren() {
    let amina = person(aminaID, "Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: jonasID),
        member(.child, "Own", birthday: Birthday(day: 1, month: 1, year: 2020)),
        member(.parent, "Mum"),
    ])
    let jonas = person(jonasID, "Jonas Lindqvist", family: [
        member(.child, "Step", birthday: Birthday(day: 1, month: 1, year: 2018)),
    ])
    let names = FamilyIndex(people: [amina, jonas]).entries(for: aminaID).map(\.name)
    #expect(names == ["Jonas Lindqvist", "Own", "Step", "Mum"])
}

@Test func indexHandlesFiveThousandPeople() {
    var people: [Person] = [person(aminaID, "Amina Okello", family: [
        member(.child, "Leo", birthday: Birthday(day: 3, month: 11, year: 2025)),
    ])]
    for i in 0..<5000 {
        let id = UUID(uuidString: String(format: "BBBBBBBB-0000-0000-0000-%012d", i))!
        people.append(person(id, "Person \(i)", family: [member(.sibling, "Amina Okello", personID: aminaID)]))
    }
    let index = FamilyIndex(people: people)
    let entries = index.entries(for: aminaID)
    #expect(entries.count == 5001)
    #expect(entries.filter { $0.relation == .sibling }.count == 5000)
    #expect(entries.first { $0.relation == .child }?.name == "Leo")
}

@Test func indexHandlesFiveThousandPeopleWithPartnersAndChildren() {
    var people: [Person] = []
    for household in 0..<2_500 {
        let first = person(
            UUID(uuidString: String(format: "BBBBBBBB-0000-0000-0000-%012d", household))!,
            "Amina \(household)",
            family: [
                member(.partner, "Jonas \(household)", personID: UUID(uuidString: String(format: "BBBBBBBB-0000-0000-0000-%012d", household + 2_500))!),
                member(.child, "Baby \(household)"),
            ]
        )
        let second = person(
            UUID(uuidString: String(format: "BBBBBBBB-0000-0000-0000-%012d", household + 2_500))!,
            "Jonas \(household)", family: [member(.child, "Baby \(household)")]
        )
        people.append(contentsOf: [first, second])
    }

    let start = ContinuousClock.now
    let index = FamilyIndex(people: people)
    for household in 0..<2_500 {
        let first = people[household * 2]
        let second = people[household * 2 + 1]
        for person in [first, second] {
            let entries = index.entries(for: person.id)
            #expect(entries.map(\.name) == [person == first ? "Jonas \(household)" : "Amina \(household)", "Baby \(household)"])
            #expect(entries[0].relation == .partner)
            #expect(entries[0].person?.id == (person == first ? second.id : first.id))
            #expect(entries[1].relation == .child)
            #expect(entries[1].through == nil)
        }
    }
    #expect(ContinuousClock.now - start < .seconds(10))
}

@Test func aLinkedMemberWithoutAContactBirthdayKeepsTheStoredBirthdayAndNote() throws {
    let jonasBirthday = try #require(Birthday(day: 3, month: 11, year: 1980))
    let stored = try #require(Birthday(day: 1, month: 5, year: 1970))
    let amina = Person(
        id: aminaID, name: "Amina Okello", family: [
            member(.partner, "Jonas Lindqvist", personID: jonasID, birthday: stored, note: "Met at work"),
        ], created: fixed
    )
    let jonas = Person(id: jonasID, name: "Jonas Lindqvist", created: fixed)
    let index = FamilyIndex(people: [amina, jonas])
    let partner = try #require(index.entries(for: aminaID).first { $0.person?.id == jonasID })
    // The contact is living but has no birthday of his own: the stored one is shown.
    #expect(partner.member.birthday == stored)
    #expect(partner.member.note == "Met at work")
    // The other way round the owner has a birthday, which wins over the stored one.
    let withBirthday = Person(
        id: jonasID, name: "Jonas Lindqvist", birthday: jonasBirthday,
        family: [member(.partner, "Amina Okello", personID: aminaID, birthday: stored)], created: fixed
    )
    let both = FamilyIndex(people: [amina, withBirthday])
    #expect(both.entries(for: aminaID).first { $0.person?.id == jonasID }?.member.birthday == jonasBirthday)
    // Amina has no birthday of her own, so the stored one on the link is shown from her side too.
    #expect(both.entries(for: jonasID).first { $0.person?.id == aminaID }?.member.birthday == stored)

    // A child of a partner whose contact is living and has no birthday keeps the stored one too.
    let leo = person(leoID, "Leo Example")
    let father = person(jonasID, "Jonas Lindqvist", family: [
        member(.child, "Leo", personID: leoID, birthday: stored, note: "Loves Lego"),
    ])
    let mother = person(aminaID, "Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: jonasID),
    ])
    let through = FamilyIndex(people: [mother, father, leo]).entries(for: aminaID)
    let child = try #require(through.first { $0.name == "Leo Example" })
    #expect(child.member.birthday == stored)
    #expect(child.member.note == "Loves Lego")
}

// MARK: The quiet words

@Test func detailsStartsWithRelationInLowerCase() {
    #expect(FamilyText.details(entry(relation: .sibling, name: "Sis"), today: day("2027-01-06")) == "sibling")
    #expect(FamilyText.details(entry(relation: .partner, name: "Jo"), today: day("2027-01-06")) == "partner")
}

@Test func detailsThroughPartnerUsesPossessiveOfFirstName() {
    let amina = person(aminaID, "Amina Okello")
    let james = person(jonasID, "James Bond")
    #expect(FamilyText.details(entry(name: "Leo", through: amina), today: day("2027-01-06")) == "Amina's child")
    #expect(FamilyText.details(entry(name: "Leo", through: james), today: day("2027-01-06")) == "James' child")
}

@Test func detailsForBabyInFirstMonthMentionsDateOnce() {
    let born = Birthday(day: 12, month: 12, year: 2026)!
    #expect(FamilyText.details(entry(birthday: born), today: day("2027-01-06")) == "child, born 12 December")
    let oneDayOld = Birthday(day: 5, month: 1, year: 2027)!
    #expect(FamilyText.details(entry(birthday: oneDayOld), today: day("2027-01-06")) == "child, born 5 January")
}

@Test func detailsGivesMonthsUnderTwoYears() {
    let oneMonth = Birthday(day: 6, month: 12, year: 2026)!
    #expect(FamilyText.details(entry(birthday: oneMonth), today: day("2027-01-06")) == "child, 1 month, birthday 6 December")
    let thirteen = Birthday(day: 6, month: 12, year: 2025)!
    #expect(FamilyText.details(entry(birthday: thirteen), today: day("2027-01-06")) == "child, 13 months, birthday 6 December")
    let twentyThree = Birthday(day: 6, month: 2, year: 2025)!
    #expect(FamilyText.details(entry(birthday: twentyThree), today: day("2027-01-06")) == "child, 23 months, birthday 6 February")
}

@Test func detailsGivesYearsFromTwentyFourMonths() {
    let twentyFour = Birthday(day: 6, month: 1, year: 2025)!
    #expect(FamilyText.details(entry(birthday: twentyFour), today: day("2027-01-06")) == "child, turns 2 today")
    let four = Birthday(day: 15, month: 6, year: 2022)!
    #expect(FamilyText.details(entry(birthday: four), today: day("2027-01-06")) == "child, 4 years old, birthday 15 June")
}

@Test func detailsForExpectedBabySaysDueAndNothingAfter() {
    let expected = Birthday(day: 9, month: 3, year: 2027)!
    #expect(FamilyText.details(entry(birthday: expected), today: day("2027-01-06")) == "child, due on Tuesday 9 March")
}

@Test func detailsWithinThirtyDaysNamesTheWeekday() {
    let turns = Birthday(day: 9, month: 1, year: 2025)!
    #expect(FamilyText.details(entry(birthday: turns), today: day("2027-01-06")) == "child, 23 months, turns 2 on Saturday 9 January")
    #expect(FamilyText.details(entry(birthday: turns), today: day("2027-01-08")) == "child, 23 months, turns 2 tomorrow")
    #expect(FamilyText.details(entry(birthday: turns), today: day("2027-01-09")) == "child, turns 2 today")
    let thirty = Birthday(day: 5, month: 2, year: 2025)!
    #expect(FamilyText.details(entry(birthday: thirty), today: day("2027-01-06")) == "child, 23 months, turns 2 on Friday 5 February")
}

@Test func detailsBeyondThirtyDaysJustGivesTheDate() {
    let thirtyOne = Birthday(day: 6, month: 2, year: 2025)!
    #expect(FamilyText.details(entry(birthday: thirtyOne), today: day("2027-01-06")) == "child, 23 months, birthday 6 February")
    let acrossYear = Birthday(day: 2, month: 1, year: 2025)!
    #expect(FamilyText.details(entry(birthday: acrossYear), today: day("2026-12-30")) == "child, 23 months, turns 2 on Saturday 2 January")
}

@Test func detailsForTwentyNinthOfFebruary() {
    let leap = Birthday(day: 29, month: 2, year: 2000)!
    #expect(FamilyText.details(entry(birthday: leap), today: day("2027-02-27")) == "child, 26 years old, turns 27 tomorrow")
    #expect(FamilyText.details(entry(birthday: leap), today: day("2027-02-28")) == "child, turns 27 today")
    #expect(FamilyText.details(entry(birthday: leap), today: day("2028-02-29")) == "child, turns 28 today")
    let expected = Birthday(day: 29, month: 2, year: 2028)!
    #expect(FamilyText.details(entry(birthday: expected), today: day("2027-01-06")) == "child, due on Tuesday 29 February 2028")
}

@Test func detailsWithoutYearSaysBirthday() {
    let noYear = Birthday(day: 9, month: 1)!
    #expect(FamilyText.details(entry(birthday: noYear), today: day("2027-01-06")) == "child, birthday on Saturday 9 January")
    #expect(FamilyText.details(entry(birthday: noYear), today: day("2027-01-08")) == "child, birthday tomorrow")
    #expect(FamilyText.details(entry(birthday: noYear), today: day("2027-01-09")) == "child, birthday today")
    let far = Birthday(day: 3, month: 3)!
    #expect(FamilyText.details(entry(birthday: far), today: day("2027-01-06")) == "child, birthday 3 March")
}

@Test func detailsDoesNotChangeWhenAMemberHasANote() {
    let today = day("2027-01-06")
    for note in ["Loves Lego", "Line one\r\nLine two 🙂"] {
        #expect(FamilyText.details(entry(note: note), today: today)
            == FamilyText.details(entry(), today: today))
        let birthday = Birthday(day: 9, month: 1, year: 2025)!
        #expect(FamilyText.details(entry(birthday: birthday, note: note), today: today)
            == FamilyText.details(entry(birthday: birthday), today: today))
    }
}

// MARK: Clearing and backups

@Test func deletedPersonRecordIsClearedIncludingFamily() {
    let amina = person(aminaID, "Amina Okello", family: [member(.child, "Leo")])
    var library = Library(people: [amina])
    library.deletePerson(aminaID, now: later)
    let tombstone = library.allPeople.first { $0.id == aminaID }
    #expect(tombstone?.name == "")
    #expect(tombstone?.family == [])

    let alreadyDeleted = person(aminaID, "", family: [member(.child, "Leo")], deleted: later)
    let scrubbed = Library(people: [alreadyDeleted])
    #expect(scrubbed.allPeople.first?.family == [])
}

@Test func backupAndRestoreKeepFamily() throws {
    let amina = person(aminaID, "Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: jonasID),
        member(.child, "Leo", birthday: Birthday(day: 3, month: 11, year: 2025), note: "Loves Lego"),
    ])
    let backup = Backup(created: fixed, people: [amina], groups: [])
    let restored = try Backup(data: backup.data())
    #expect(restored.people.first?.family == amina.family)

    var library = Library()
    library.restore(restored, now: restored.created)
    #expect(library.person(aminaID)?.family == amina.family)
}

@Test func restoreBringsBackAPartnerDeletedSinceTheBackup() throws {
    let amina = person(aminaID, "Amina Okello", family: [member(.partner, "Jonas Lindqvist", personID: jonasID)])
    let jonas = person(jonasID, "Jonas Lindqvist", family: [member(.child, "Leo")])
    let backup = Backup(created: fixed, people: [amina, jonas], groups: [])

    var library = Library(people: [amina, person(jonasID, "", deleted: later)])
    library.restore(backup, now: later)

    let entries = FamilyIndex(people: library.people).entries(for: aminaID)
    #expect(entries.count == 2)
    #expect(entries[0].person?.id == jonasID)
    #expect(entries[1].name == "Leo" && entries[1].through?.id == jonasID)
}

// MARK: CSV

@Test func csvFamilyColumnListsOwnMembersAndLinks() {
    let amina = person(aminaID, "Amina Okello", family: [
        member(.child, "Leo", birthday: Birthday(day: 3, month: 11, year: 2025), note: "Loves Lego"),
        member(.child, "Mei", birthday: Birthday(day: 3, month: 11)),
        member(.partner, "Jonas Lindqvist", personID: jonasID),
    ])
    let carla = person(carlaID, "Carla Diaz", family: [member(.parent, "Amina Okello", personID: aminaID)])
    let jonasWithChild = person(jonasID, "Jonas Lindqvist", family: [member(.child, "Bo")])
    let csv = CSVExport.people([amina, jonasWithChild, carla], groups: [])
    let aminaRow = csv.dropFirst("\u{FEFF}".count).components(separatedBy: "\r\n").first { $0.hasPrefix("Amina Okello,") }!
    #expect(aminaRow.contains("Jonas Lindqvist (partner); Leo (child, 2025-11-03, Loves Lego); Carla Diaz (child); Mei (child, --11-03)"))
    // The child seen through the partner is not in the owner's own column.
    #expect(!aminaRow.contains("Bo"))
}

@Test func aPartnersChildIsKeptWhenSomeoneElseInTheFamilyHasThatName() {
    let partner = Person(name: "Jonas Example", family: [FamilyMember(relation: .child, name: "Leo")])
    let person = Person(name: "Sofie Example", family: [
        FamilyMember(relation: .partner, personID: partner.id, name: partner.name),
        FamilyMember(relation: .sibling, name: "Leo"),
    ])
    let entries = FamilyIndex(people: [person, partner]).entries(for: person.id)
    #expect(entries.map(\.relation) == [.partner, .child, .sibling])
}

@Test func someoneWhoLinksHereTwiceIsShownOnce() {
    let person = Person(name: "Sofie Example")
    let other = Person(name: "Jonas Example", family: [
        FamilyMember(relation: .partner, personID: person.id, name: person.name),
        FamilyMember(relation: .relative, personID: person.id, name: person.name),
    ])
    let child = Person(name: "Leo Example", family: [FamilyMember(relation: .parent, personID: person.id, name: person.name)])
    let partner = Person(name: "Mia Example", family: [
        FamilyMember(relation: .partner, personID: person.id, name: person.name),
        FamilyMember(relation: .child, personID: child.id, name: "Leo, as he was called before"),
    ])
    let entries = FamilyIndex(people: [person, other, child, partner]).entries(for: person.id)
    #expect(entries.map(\.name) == ["Jonas Example", "Mia Example", "Leo Example"])
}
