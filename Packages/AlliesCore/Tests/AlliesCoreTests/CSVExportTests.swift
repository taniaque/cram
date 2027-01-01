import Foundation
import Testing
@testable import AlliesCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private let bom = "\u{FEFF}"

private func csvPeopleFixture() -> ([Person], [PersonGroup]) {
    let group = PersonGroup(id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!, name: "Family", colour: .teal)
    let amina = Person(
        id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
        name: "Amina Okello", role: "Investment director", organisation: "Baobab Growth Fund",
        emails: ["amina@example.com", "amina@baobab.example"], phones: ["+31 20 555 0100"],
        linkedIn: "amina-okello", groupID: group.id, tags: ["energy", "board"],
        followUp: day("2027-01-13"), caresAbout: "Her daughter's school", promised: "The repayment figures",
        history: [Interaction(day: day("2026-12-06"), text: "Call.", kind: .call)],
        created: Date(timeIntervalSince1970: 1_789_000_000))
    let jonas = Person(
        id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
        name: "Jonas Lindqvist", created: Date(timeIntervalSince1970: 1_789_000_001))
    let deleted = Person(
        name: "Deleted Dan", created: Date(timeIntervalSince1970: 1_789_000_002),
        deleted: Date(timeIntervalSince1970: 1_790_000_000))
    return ([jonas, amina, deleted], [group])
}

@Test func peopleExportHasHeaderBomAndCrlf() {
    let (people, groups) = csvPeopleFixture()
    let csv = CSVExport.people(people, groups: groups)
    #expect(csv.hasPrefix(bom + "Name,Role,Organisation,Emails,Phones,LinkedIn,Birthday,Group,Tags,Follow up,Not suggested,Rhythm,Cares about,You promised,Family,Met through,No reply since,Last contact\r\n"))
    #expect(csv.hasSuffix("\r\n"))
    let withoutCrlf = csv.replacingOccurrences(of: "\r\n", with: "")
    #expect(!withoutCrlf.contains("\n") && !withoutCrlf.contains("\r"))
}

@Test func peopleExportRowContents() {
    let (people, groups) = csvPeopleFixture()
    let csv = CSVExport.people(people, groups: groups)
    let lines = csv.dropFirst(bom.count).components(separatedBy: "\r\n").dropLast()
    // Sorted by name, deleted person left out.
    #expect(lines.count == 3)
    #expect(lines[1].hasPrefix("Amina Okello,"))
    #expect(lines[1].contains("amina@example.com; amina@baobab.example"))
    #expect(lines[1].contains("+31 20 555 0100"))
    #expect(lines[1].contains(",Family,"))
    #expect(lines[1].contains("energy; board"))
    #expect(lines[1].contains(",2027-01-13,"))
    #expect(lines[1].hasSuffix(",2026-12-06"))
    #expect(lines[2] == "Jonas Lindqvist" + String(repeating: ",", count: 17))
}

@Test func fieldsWithCommasOrQuotesAreQuotedPerRfc4180() {
    let person = Person(name: "Mei Chen", organisation: "ACME, \"Inc.\"", created: Date(timeIntervalSince1970: 1))
    let csv = CSVExport.people([person], groups: [])
    #expect(csv.contains("\"ACME, \"\"Inc.\"\"\""))
}

@Test func formulaLikeValuesGetAnApostropheButPhonesStay() {
    let tricky = Person(
        name: "=SUM(A1)", role: "-5", organisation: "@mention",
        phones: ["+31 20 555 0100", "(020) 555-0100"], linkedIn: "+not a phone",
        tags: ["\tTabbed", "\rReturn"],
        created: Date(timeIntervalSince1970: 1))
    let csv = CSVExport.people([tricky], groups: [])
    #expect(csv.contains("'=SUM(A1)"))
    #expect(csv.contains(",'-5,"))
    #expect(csv.contains(",'@mention,"))
    #expect(csv.contains(",'+not a phone,"))
    #expect(csv.contains("+31 20 555 0100"))
    #expect(csv.contains("(020) 555-0100"))
    #expect(csv.contains("'\tTabbed; \rReturn"))
}

@Test func notSuggestedColumnFollowsFollowUpAndHoldsYesOrEmpty() {
    let quiet = Person(name: "Quiet Q", followUp: day("2027-01-13"), isQuiet: true, created: Date(timeIntervalSince1970: 1))
    let ordinary = Person(name: "Ordinary O", created: Date(timeIntervalSince1970: 1))
    let lines = CSVExport.people([quiet, ordinary], groups: []).dropFirst(bom.count).components(separatedBy: "\r\n")
    #expect(lines[0].contains("Follow up,Not suggested,Rhythm,Cares about"))
    #expect(lines[1] == "Ordinary O" + String(repeating: ",", count: 17))
    #expect(lines[2].contains(",2027-01-13,Yes,,"))
}

@Test func historyExportIsNewestFirst() {
    let mei = Person(
        name: "Mei Chen", organisation: "Paper Mill",
        history: [
            Interaction(day: day("2026-11-29"), text: "Lunch", kind: .meal, created: Date(timeIntervalSince1970: 1)),
            Interaction(day: day("2027-01-02"), text: "Email", kind: .email, created: Date(timeIntervalSince1970: 2)),
        ],
        created: Date(timeIntervalSince1970: 1))
    let jonas = Person(
        name: "Jonas Lindqvist",
        history: [Interaction(day: day("2026-12-06"), text: "Call.", kind: .call, created: Date(timeIntervalSince1970: 3))],
        created: Date(timeIntervalSince1970: 1))
    let deleted = Person(
        name: "Deleted Dan",
        history: [Interaction(day: day("2027-01-10"), text: "Never", kind: .note, created: Date(timeIntervalSince1970: 4))],
        created: Date(timeIntervalSince1970: 1), deleted: Date(timeIntervalSince1970: 1_790_000_000))
    let csv = CSVExport.history([mei, jonas, deleted])
    let lines = csv.dropFirst(bom.count).components(separatedBy: "\r\n").dropLast()
    #expect(lines[0] == "Date,Name,Organisation,Type,Note,Introduced to,Reply")
    #expect(lines[1] == "2027-01-02,Mei Chen,Paper Mill,Email,Email,,")
    #expect(lines[2] == "2026-12-06,Jonas Lindqvist,,Call,Call.,,")
    #expect(lines[3] == "2026-11-29,Mei Chen,Paper Mill,Meal,Lunch,,")
    #expect(lines.count == 4)
}

@Test func phoneExceptionRequiresTheWholeFieldToBeAPhoneNumber() {
    let person = Person(
        name: "Amina Okello", phones: ["+31 20", "+31 20 555 0100"], tags: ["+31 20"],
        caresAbout: "+31 (20) 555-0100", promised: "+31 20; Board",
        created: Date(timeIntervalSince1970: 1))
    let csv = CSVExport.people([person], groups: [])
    #expect(csv.contains(",'+31 20; +31 20 555 0100,"))
    #expect(csv.contains(",'+31 20,"))
    #expect(csv.contains(",'+31 (20) 555-0100,"))
    #expect(csv.contains(",'+31 20; Board,"))
}

@Test func phoneExceptionDoesNotApplyToGroupNames() {
    let group = PersonGroup(name: "+123456789", colour: .teal, modified: Date(timeIntervalSince1970: 1))
    let person = Person(name: "Amina Okello", phones: ["+123456789"], groupID: group.id,
                        created: Date(timeIntervalSince1970: 1))
    let csv = CSVExport.people([person], groups: [group])
    #expect(csv.contains(",+123456789,"))
    #expect(csv.contains(",'+123456789,"))
}

@Test func historyExportUsesOwnerFacingTypeNames() {
    let kinds: [InteractionKind] = [.call, .meal, .email, .meeting, .note]
    let person = Person(
        name: "Amina Okello",
        history: kinds.enumerated().map { index, kind in
            Interaction(day: day("2027-01-13").adding(days: index), text: kind.rawValue, kind: kind,
                        created: Date(timeIntervalSince1970: Double(index)))
        }, created: Date(timeIntervalSince1970: 1))
    let lines = CSVExport.history([person]).dropFirst(bom.count).components(separatedBy: "\r\n").dropLast()
    #expect(lines[1] == "2027-01-17,Amina Okello,,Note,note,,")
    let types = lines.dropFirst().map { $0.components(separatedBy: ",")[3] }
    #expect(types == ["Note", "Meeting", "Email", "Meal", "Call"])
}

@Test func noReplyColumnsHoldTheRunAndTheEntryMark() {
    let person = Person(
        name: "Amina Okello",
        history: [
            Interaction(day: day("2026-12-10"), text: "No reply", kind: .email,
                        created: Date(timeIntervalSince1970: 3), noReply: true),
            Interaction(day: day("2026-12-05"), text: "Also no reply", kind: .email,
                        created: Date(timeIntervalSince1970: 2), noReply: true),
            Interaction(day: day("2026-12-01"), text: "Answered", kind: .email,
                        created: Date(timeIntervalSince1970: 1)),
        ], created: Date(timeIntervalSince1970: 1))
    let people = CSVExport.people([person], groups: []).dropFirst(bom.count).components(separatedBy: "\r\n")
    #expect(people[1].hasSuffix(",2026-12-05,2026-12-10"))
    let history = CSVExport.history([person]).dropFirst(bom.count).components(separatedBy: "\r\n")
    #expect(history[1].hasSuffix(",No reply"))
    #expect(history[2].hasSuffix(",No reply"))
    #expect(history[3].hasSuffix(","))
    #expect(!history[3].hasSuffix(",No reply"))
}

@Test func peopleExportHandlesDuplicateGroupIDs() {
    let id = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    let groups = [
        PersonGroup(id: id, name: "Old", colour: .teal, modified: Date(timeIntervalSince1970: 1)),
        PersonGroup(id: id, name: "Current", colour: .blue, modified: Date(timeIntervalSince1970: 2)),
    ]
    let person = Person(name: "Amina Okello", groupID: id, created: Date(timeIntervalSince1970: 1))
    #expect(CSVExport.people([person], groups: groups).contains(",Current,"))
}

@Test func introductionsExportReadsBothSourcesAndUsesYouForTheOwner() throws {
    let jonas = Person(name: "Jonas Lindqvist", created: Date(timeIntervalSince1970: 1))
    let amina = Person(name: "Amina Okello", metThrough: PersonLink(personID: jonas.id, name: "Jonas Lindqvist"),
                       history: [Interaction(day: day("2026-11-01"), text: "Met", kind: .note,
                                             created: Date(timeIntervalSince1970: 1))],
                       created: Date(timeIntervalSince1970: 1))
    let mei = Person(name: "Mei Tanaka", created: Date(timeIntervalSince1970: 1))
    var library = Library(people: [amina, jonas, mei])
    library.log(note: "Coffee, at the harbour", for: amina.id, today: day("2027-01-03"),
                introduced: [mei.id], now: Date(timeIntervalSince1970: 2))
    let rows = try CSV.parse(CSVExport.introductions(library.people))
    #expect(rows[0] == ["Date", "Introduced by", "Person", "Introduced to", "Note"])
    #expect(rows.count == 3)
    #expect(rows[1] == ["2027-01-03", "You", "Amina Okello", "Mei Tanaka", "Coffee, at the harbour"])
    #expect(rows[2] == ["2026-11-01", "Jonas Lindqvist", "Amina Okello", "You", ""])
    #expect(CSVExport.introductions([]) == bom + "Date,Introduced by,Person,Introduced to,Note\r\n")
}

@Test func csvHandlesEmptyAndOddInput() {
    #expect(CSVExport.people([], groups: []) == bom + "Name,Role,Organisation,Emails,Phones,LinkedIn,Birthday,Group,Tags,Follow up,Not suggested,Rhythm,Cares about,You promised,Family,Met through,No reply since,Last contact\r\n")
    #expect(CSVExport.history([]) == bom + "Date,Name,Organisation,Type,Note,Introduced to,Reply\r\n")
    let emoji = Person(name: "🙂🙃", caresAbout: String(repeating: "و", count: 1000), created: Date(timeIntervalSince1970: 1))
    let csv = CSVExport.people([emoji], groups: [])
    #expect(csv.contains("🙂🙃"))
}
