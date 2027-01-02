import Foundation
import Testing
@testable import AlliesCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private func temporaryFolder() -> LibraryFolder {
    LibraryFolder(url: FileManager.default.temporaryDirectory.appendingPathComponent("AlliesDataSafety-\(UUID())"))
}

private func remove(_ folder: LibraryFolder) {
    try? FileManager.default.removeItem(at: folder.url)
}

/// SplitMix64: tiny, and the same sequence on every platform, so a failing seed replays exactly.
private struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func int(in range: Range<Int>) -> Int {
        range.lowerBound + Int(next() % UInt64(range.upperBound - range.lowerBound))
    }
}

/// Made-up people, including the awkward names data must survive: accents, emoji, right-to-left,
/// a single letter and a 200-letter name.
private let oddNames: [String] = [
    "Élodie Åberg", "🧑🏽‍💻", "👩🏽‍💻 Sharma", "שלום Cohen", "مرحبا Marhaba", "X",
    String(repeating: "a", count: 200),
    "Amina Okello", "Jonas Lindqvist", "Mei Chen", "Tom Beck", "Fatima Al-Sayed", "李伟",
    "Zoë Müller", "Søren Kierkegaard", "Anaïs Dupont", "João Silva", "Beyoncé Knowles",
    "Renée Zellweger", "Ingrid Bergman", "Pablo Neruda", "Kwame Nkrumah", "Leila Slimani",
    "Person Twenty-Five", "Person Twenty-Six", "Person Twenty-Seven", "Person Twenty-Eight",
    "Person Twenty-Nine", "Person Thirty", "Person Thirty-One", "Person Thirty-Two",
    "Person Thirty-Three", "Person Thirty-Four", "Person Thirty-Five", "Person Thirty-Six",
    "Person Thirty-Seven", "Person Thirty-Eight", "Person Thirty-Nine", "Person Forty",
]

@Test(arguments: [7, 1_234, 987_654_321])
func randomEditsSurviveSavingAndLoading(seed: Int) throws {
    var rng = SeededRandom(seed: UInt64(seed))
    let start = Date(timeIntervalSince1970: 1_767_225_600) // 1 January 2026, a fixed clock
    let today = CalendarDay(year: 2026, month: 12, day: 30)!
    var library = Library()
    var groupIDs: [UUID] = []
    for index in 0..<4 {
        let group = PersonGroup(name: "Circle \(index)", colour: GroupColour.allCases[index], order: index, modified: start)
        library.put(group, now: start)
        groupIDs.append(group.id)
    }
    for name in oddNames {
        library.put(Person(name: name, created: start), now: start)
    }
    var undoStack: [Library] = []
    let folder = temporaryFolder()
    defer { remove(folder) }

    // Sorted so the same seed always picks the same person, whatever the dictionary order is.
    func randomLivePerson() -> Person? {
        library.people.sorted { $0.id.uuidString < $1.id.uuidString }.randomElement(using: &rng)
    }

    for edit in 1...300 {
        let now = start.addingTimeInterval(Double(edit) * 60)
        switch rng.int(in: 0..<9) {
        case 0: // add a person
            library.put(Person(name: "\(oddNames[rng.int(in: 0..<oddNames.count)]) #\(edit)", created: now), now: now)
        case 1: // edit details
            guard let person = randomLivePerson() else { break }
            var updated = person
            updated.role = "Role \(edit)"
            updated.organisation = "Organisation \(edit)"
            updated.caresAbout = "Cares \(edit)"
            library.put(updated, now: now)
        case 2: // log an interaction
            guard let person = randomLivePerson() else { break }
            library.log(
                "Note \(edit), with a comma\r\nand a line break",
                for: person.id, today: today.adding(days: rng.int(in: 0..<400)),
                followUp: rng.next() % 2 == 0 ? today.adding(days: 1 + rng.int(in: 0..<365)) : nil,
                kind: InteractionKind.allCases[rng.int(in: 0..<InteractionKind.allCases.count)],
                now: now
            )
        case 3: // set a follow-up
            guard let person = randomLivePerson() else { break }
            library.setFollowUp(today.adding(days: 1 + rng.int(in: 0..<365)), for: person.id, now: now)
        case 4: // clear the follow-up
            guard let person = randomLivePerson() else { break }
            library.setFollowUp(nil, for: person.id, now: now)
        case 5: // tag
            guard let person = randomLivePerson() else { break }
            var updated = person
            updated.tags.append("tag \(edit)")
            library.put(updated, now: now)
        case 6: // move between groups
            guard let person = randomLivePerson() else { break }
            var updated = person
            updated.groupID = rng.next() % 2 == 0 ? groupIDs[rng.int(in: 0..<groupIDs.count)] : nil
            library.put(updated, now: now)
        case 7: // delete
            guard let person = randomLivePerson() else { break }
            library.deletePerson(person.id, now: now)
        default: // undo
            if let target = undoStack.popLast() {
                library.change(to: target, now: now)
            }
        }
        undoStack.append(library)

        if edit % 25 == 0 {
            let changes = library.takeChanges()
            for person in changes.people { try folder.save(person) }
            for group in changes.groups { try folder.save(group) }
            let loaded = try folder.load()
            #expect(loaded.unreadable.isEmpty, "seed \(seed), edit \(edit)")
            #expect(Library(people: loaded.people, groups: loaded.groups) == library, "seed \(seed), edit \(edit)")
        }
    }
}

@Test func backupRoundTripsAndRestoresWithoutLossOrDuplicates() throws {
    let start = Date(timeIntervalSince1970: 1_790_000_000)
    let group = PersonGroup(id: UUID(), name: "Family", colour: .teal, order: 0, modified: start)
    var people: [Person] = []
    for name in oddNames.prefix(8) {
        people.append(Person(
            name: name, role: "Role", organisation: "Org \(name.count)",
            emails: ["\(name.count)@example.com"], phones: ["+44 20 7946 00\(name.count)"],
            linkedIn: "in/\(name.count)", groupID: name == oddNames[0] ? group.id : nil,
            tags: ["tag"], followUp: day("2027-01-13"), caresAbout: "Cares, about",
            promised: "Promised \"this\"",
            history: [Interaction(day: day("2026-12-06"), text: "Lunch\r\nwith notes", kind: .meal, created: start)],
            created: start, modified: start
        ))
    }
    people.append(Person(name: "Deleted Dan", created: start, modified: start, deleted: start))
    let library = Library(people: people, groups: [group])
    let backup = Backup(created: start.addingTimeInterval(60), people: library.allPeople, groups: library.allGroups)

    let restored = try Backup(data: try backup.data())
    #expect(restored == backup)

    // Restored into an empty library: everything comes back, once each, deleted records too.
    let intoEmpty = restored.merged(withPeople: [], groups: [], now: restored.created)
    #expect(intoEmpty.people.count == library.allPeople.count)
    #expect(Set(intoEmpty.people.map(\.id)) == Set(library.allPeople.map(\.id)))
    #expect(Set(intoEmpty.groups.map(\.id)) == Set(library.allGroups.map(\.id)))
    #expect(intoEmpty.people.contains { $0.deleted != nil })

    // Restored into a library that already has some of the people, with older edits:
    // still one copy of each, and the later version wins.
    let shared = library.people.prefix(3).map { person -> Person in
        var older = person
        older.role = "Older role"
        older.modified = start.addingTimeInterval(-3_600)
        return older
    }
    let olderGroup = PersonGroup(id: group.id, name: "Old name", colour: .slate, order: 5, modified: start.addingTimeInterval(-3_600))
    let intoPartial = restored.merged(withPeople: Array(shared), groups: [olderGroup], now: restored.created)
    #expect(intoPartial.people.count == library.allPeople.count)
    #expect(Set(intoPartial.people.map(\.id)) == Set(library.allPeople.map(\.id)))
    let byID = Dictionary(uniqueKeysWithValues: intoPartial.people.map { ($0.id, $0) })
    for person in library.people.prefix(3) {
        #expect(byID[person.id] == person)
    }
    #expect(intoPartial.groups == [group])
}

@Test func csvExportReadBackWithTheProjectReaderKeepsEveryValue() throws {
    let group = PersonGroup(id: UUID(), name: "Friends, close", colour: .violet, modified: Date(timeIntervalSince1970: 1))
    let nasty = Person(
        name: "Amina \"Boss\" Okello, Jr.",
        role: "Director, EMEA",
        organisation: "ACME,\nInc.",
        emails: ["amina@example.com", "amina@work.example"],
        phones: ["+44 20 7946 0000"],
        linkedIn: "=1+1",
        groupID: group.id,
        tags: ["=SUM(A1)", "+44 20", "-5", "@mention", "plain, tag"],
        followUp: day("2027-01-13"),
        rhythm: Rhythm(count: 6, unit: .weeks),
        caresAbout: "line one\nline two",
        promised: "\"quoted\"",
        history: [
            Interaction(day: day("2026-12-29"), text: "multi\nline note, with comma", kind: .note, created: Date(timeIntervalSince1970: 2)),
            Interaction(day: day("2026-12-06"), text: "=cmd|'/c calc'", kind: .call, created: Date(timeIntervalSince1970: 1)),
        ],
        created: Date(timeIntervalSince1970: 1)
    )
    let plain = Person(name: "Jonas Lindqvist", created: Date(timeIntervalSince1970: 1))
    let deleted = Person(name: "Deleted Dan", created: Date(timeIntervalSince1970: 1), deleted: Date(timeIntervalSince1970: 2))
    let people = [nasty, plain, deleted]

    let rows = try CSV.parse(CSVExport.people(people, groups: [group]))
    #expect(rows.first == ["Name", "Role", "Organisation", "Emails", "Phones", "LinkedIn", "Birthday", "Group", "Tags", "Follow up", "Not suggested", "Rhythm", "Cares about", "You promised", "Family", "Met through", "No reply since", "Last contact"])
    #expect(rows.count == 3) // header plus the two live people; the deleted one is left out
    let row = try #require(rows.first { $0[0] == "Amina \"Boss\" Okello, Jr." })
    #expect(row == [
        "Amina \"Boss\" Okello, Jr.",
        "Director, EMEA",
        "ACME,\nInc.",
        "amina@example.com; amina@work.example",
        "+44 20 7946 0000",
        "'=1+1",
        "",
        "Friends, close",
        "'=SUM(A1); +44 20; -5; @mention; plain, tag",
        "2027-01-13",
        "",
        "Every 6 weeks",
        "line one\nline two",
        "\"quoted\"",
        "",
        "",
        "",
        "2026-12-29",
    ])
    let plainRow = try #require(rows.first { $0[0] == "Jonas Lindqvist" })
    #expect(plainRow == ["Jonas Lindqvist"] + [String](repeating: "", count: 17))

    let historyRows = try CSV.parse(CSVExport.history(people))
    #expect(historyRows.first == ["Date", "Name", "Organisation", "Type", "Note", "Introduced to", "Reply"])
    #expect(historyRows.count == 3)
    #expect(historyRows[1] == ["2026-12-29", "Amina \"Boss\" Okello, Jr.", "ACME,\nInc.", "Note", "multi\nline note, with comma", "", ""])
    #expect(historyRows[2] == ["2026-12-06", "Amina \"Boss\" Okello, Jr.", "ACME,\nInc.", "Call", "'=cmd|'/c calc'", "", ""])
}

@Test func csvExportQuotesAFieldWhoseOnlyLineBreakIsACarriageReturnLineFeed() throws {
    let person = Person(name: "Amina", caresAbout: "line one\r\nline two", created: Date(timeIntervalSince1970: 1))
    let rows = try CSV.parse(CSVExport.people([person], groups: []))
    #expect(rows.count == 2)
    #expect(rows.last?.contains("line one\r\nline two") == true)
}

@Test func interruptedSaveKeepsEveryReadableRecordAndSetsDamagedFilesAside() throws {
    let folder = temporaryFolder()
    defer { remove(folder) }
    _ = try folder.load()
    let amina = Person(name: "Amina", created: Date(timeIntervalSince1970: 1_790_000_000))
    let jonas = Person(name: "Jonas", created: Date(timeIntervalSince1970: 1_790_000_000))
    let group = PersonGroup(name: "Friends", colour: .teal, modified: Date(timeIntervalSince1970: 1_790_000_000))
    try folder.save(amina)
    try folder.save(jonas)
    try folder.save(group)

    // Leftover temporary files from an interrupted atomic write.
    let dotTemp = folder.url.appendingPathComponent("People/.partial-\(UUID()).json")
    try Data("{\"id\"".utf8).write(to: dotTemp)
    let suffixTemp = folder.url.appendingPathComponent("People/\(UUID()).json.tmp")
    try Data("half a record".utf8).write(to: suffixTemp)
    // A record cut off in the middle.
    let full = try Data(contentsOf: folder.url.appendingPathComponent("People/\(amina.id).json"))
    let cutID = UUID()
    let cut = folder.url.appendingPathComponent("People/\(cutID).json")
    try full.prefix(full.count / 2).write(to: cut)
    // An empty file.
    let empty = folder.url.appendingPathComponent("People/empty.json")
    try Data().write(to: empty)

    let result = try folder.load()
    #expect(Set(result.people.map(\.id)) == [amina.id, jonas.id])
    #expect(result.groups.map(\.id) == [group.id])
    #expect(Set(result.unreadable) == ["\(cutID).json", "empty.json"])

    // The damaged files are kept aside, never deleted; the leftovers are left alone.
    #expect(try Data(contentsOf: folder.url.appendingPathComponent("Unreadable/\(cutID).json")) == full.prefix(full.count / 2))
    #expect(FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("Unreadable/empty.json").path))
    #expect(!FileManager.default.fileExists(atPath: cut.path))
    #expect(!FileManager.default.fileExists(atPath: empty.path))
    #expect(FileManager.default.fileExists(atPath: dotTemp.path))
    #expect(FileManager.default.fileExists(atPath: suffixTemp.path))

    // A later load still finds everything readable and still keeps the quarantined files.
    let again = try folder.load()
    #expect(again.unreadable.isEmpty)
    #expect(Set(again.people.map(\.id)) == [amina.id, jonas.id])
    #expect(FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("Unreadable/\(cutID).json").path))
    #expect(FileManager.default.fileExists(atPath: folder.url.appendingPathComponent("Unreadable/empty.json").path))
}

@Test func importingTheSameLinkedInFileTwiceAddsNoCopiesAndKeepsOwnerEdits() throws {
    let csv = """
    First Name,Last Name,URL,Email Address,Company,Position
    Amina,Okello,https://www.linkedin.com/in/amina,amina@example.com,Baobab,Director
    Jonas,Lindqvist,https://www.linkedin.com/in/jonas,jonas@example.com,Norrsken,Engineer
    Mei,Chen,,,Paper Mill,Designer
    Tom,Beck,,,Tom Beck Studio,Founder
    """
    let candidates = try LinkedInExport.read(Data(csv.utf8))
    #expect(candidates.count == 4)
    let t0 = Date(timeIntervalSince1970: 1_790_000_000)

    var library = Library()
    for person in ImportPlan(candidates: candidates, existing: library.people).apply([:], existing: library.people, now: t0) {
        library.put(person, now: t0)
    }
    #expect(library.people.count == 4)

    // The same file again: nothing is new, nothing is duplicated.
    let second = ImportPlan(candidates: candidates, existing: library.people)
    #expect(second.items.allSatisfy { $0.outcome != .new })
    let secondBatch = second.apply([:], existing: library.people, now: t0.addingTimeInterval(60))
    for person in secondBatch { library.put(person, now: t0.addingTimeInterval(60)) }
    #expect(library.people.count == 4)

    // The owner edits Amina and logs a lunch.
    let aminaID = try #require(library.people.first { $0.name == "Amina Okello" }).id
    var edited = library.person(aminaID)!
    edited.name = "Amina O. Okello"
    edited.caresAbout = "Her daughter's school"
    library.put(edited, now: t0.addingTimeInterval(120))
    library.log("Lunch, follow up in 2 weeks", for: aminaID, today: day("2026-12-30"),
                followUp: day("2027-01-13"), kind: .meal, now: t0.addingTimeInterval(180))

    // Once more after the edit: still four people, and the owner's version stays.
    let third = ImportPlan(candidates: candidates, existing: library.people)
    #expect(third.items.allSatisfy { $0.outcome != .new })
    let thirdBatch = third.apply([:], existing: library.people, now: t0.addingTimeInterval(240))
    for person in thirdBatch { library.put(person, now: t0.addingTimeInterval(240)) }
    #expect(library.people.count == 4)
    let amina = library.person(aminaID)
    #expect(amina?.name == "Amina O. Okello")
    #expect(amina?.caresAbout == "Her daughter's school")
    #expect(amina?.followUp == day("2027-01-13"))
    #expect(amina?.history.count == 1)
    #expect(amina?.history.first?.kind == .meal)
}
