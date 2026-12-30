import Foundation
import Testing
@testable import CramCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private let fuzzToday = day("2026-12-30")
private let fuzzClock = Date(timeIntervalSince1970: 1_790_000_000) // a fixed clock, never the real one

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

    mutating func int(in range: ClosedRange<Int>) -> Int {
        int(in: range.lowerBound..<(range.upperBound + 1))
    }

    mutating func chance(_ numerator: Int, _ denominator: Int) -> Bool {
        int(in: 0..<denominator) < numerator
    }
}

/// A realistic LinkedIn export: notes above the header, an empty email, a title, emoji, a date.
private let linkedInSample = """
Notes:
"Exported 14 Mar 2025, with a comma"
First Name,Last Name,URL,Email Address,Company,Position,Connected On
Amina,Okello,https://www.linkedin.com/in/amina,amina@example.com,Baobab Growth,Investment Director,14 Mar 2025
Dr. Mei,Chen,,,Paper Mill,Founder & CEO,02 Feb 2026
👩🏽‍💻,Sharma,https://www.linkedin.com/in/sharma,,Sharma Labs,Lead,01 Jan 2026
Jonas,Lindqvist,,,,,
"""

/// The same export with the columns in another order and an extra column.
private let linkedInReorderedSample = """
Notes above the header
Connected On,Last Name,Position,First Name,Notes,Email Address,Company,URL
14 Mar 2025,Okello,Investment Director,Amina,hello,amina@example.com,Baobab Growth,https://www.linkedin.com/in/amina
"""

/// Cut, swap and insert random bytes in a realistic file.
private func damagedBytes(_ bytes: [UInt8], using rng: inout SeededRandom) -> [UInt8] {
    var bytes = bytes
    for _ in 0..<rng.int(in: 1...4) {
        switch rng.int(in: 0..<3) {
        case 0 where bytes.count > 2:
            let start = rng.int(in: 0..<bytes.count - 1)
            let end = min(bytes.count, start + rng.int(in: 1...8))
            bytes.removeSubrange(start..<end)
        case 1 where bytes.count > 1:
            bytes.swapAt(rng.int(in: 0..<bytes.count), rng.int(in: 0..<bytes.count))
        default:
            let inserts = (0..<rng.int(in: 1...8)).map { _ in UInt8.random(in: 0...255, using: &rng) }
            bytes.insert(contentsOf: inserts, at: rng.int(in: 0...bytes.count))
        }
    }
    return bytes
}

private let wordFragments = [
    "follow up", "remind me", "check back", "ping", "call back", "in 2 weeks", "in a month",
    "tomorrow", "next Friday", "on 14 March", "14 Mar 2025", "2027-03-14", "0000-00-00",
    "9999-12-31", "31 February", "coffee", "lunch", "call", "email", "met", "Amina", "Okello",
    "the", "and", "🧑🏽‍💻", "👨‍👩‍👧‍👦", "שלום", "مرحبا", "مريم", "é", "e\u{301}", "́", "ß",
    "hello", "world", "\r\n", "\n", "\r", " ", "!!!", "?", ".", ",", "\"", "'", "\u{0}",
    "\u{FEFF}", "0", "12", "999", "x",
]

/// Name fragments whose first and last words uppercase to a single letter each.
private let nameFragments = [
    "Amina", "Okello", "Élodie", "Åberg", "👩🏽‍💻", "שלום", "مرحبا", "X", "e\u{301}", "Zoë",
    "Müller", "李伟", "👨‍👩‍👧‍👦", "Tom", "a", "🧑🏽‍💻 Sharma",
]

private func randomText(using rng: inout SeededRandom) -> String {
    var text = ""
    for _ in 0..<rng.int(in: 0...40) {
        if !text.isEmpty { text += rng.chance(1, 4) ? "\n" : (rng.chance(1, 2) ? " " : "") }
        text += wordFragments[rng.int(in: 0..<wordFragments.count)]
    }
    if rng.chance(1, 40) { // very long text now and then
        text += String(repeating: wordFragments[rng.int(in: 0..<wordFragments.count)], count: rng.int(in: 1...2_000))
    }
    return text
}

private func randomName(using rng: inout SeededRandom) -> String {
    var name = ""
    for _ in 0..<rng.int(in: 1...4) {
        if !name.isEmpty { name += " " }
        name += nameFragments[rng.int(in: 0..<nameFragments.count)]
    }
    if rng.chance(1, 20) { name += String(repeating: "a", count: rng.int(in: 1...500)) }
    return name
}

private func utf16Data(_ text: String, bigEndian: Bool) -> Data {
    var bytes: [UInt8] = bigEndian ? [0xFE, 0xFF] : [0xFF, 0xFE]
    for unit in text.utf16 {
        bytes.append(contentsOf: bigEndian ? [UInt8(unit >> 8), UInt8(unit & 0xFF)] : [UInt8(unit & 0xFF), UInt8(unit >> 8)])
    }
    return Data(bytes)
}

// MARK: - CSV and LinkedIn export

@Test(arguments: [3, 4_242, 987_654_321])
func csvAndLinkedInReadSurviveRandomDamage(seed: Int) {
    var rng = SeededRandom(seed: UInt64(seed))
    let sample = Array(linkedInSample.utf8)
    for iteration in 0..<1_200 {
        let damaged = damagedBytes(sample, using: &rng)
        _ = try? CSV.parse(String(decoding: damaged, as: UTF8.self)) // must not crash, whatever the bytes
        do {
            let candidates = try LinkedInExport.read(Data(damaged))
            #expect(candidates.allSatisfy { !$0.name.isEmpty }, "seed \(seed), iteration \(iteration)")
        } catch is LinkedInExport.Problem {
            // a clear error is fine, including a file cut off at the end
        } catch is CSV.Error {
            // the file was cut off inside quotes: LinkedInExport reports it as its own problem
        } catch {
            Issue.record("LinkedInExport.read threw \(error), seed \(seed), iteration \(iteration)")
        }
    }
}

@Test func csvSurvivesNamedOddShapes() throws {
    #expect(throws: CSV.Error.cutOff) { try CSV.parse("a,\"b,c") } // unclosed quote at the end is cut off
    #expect(try CSV.parse("a\"b,c") == [["a\"b", "c"]]) // quote in the middle of a field is literal
    #expect(try CSV.parse(",,,") == [["", "", "", ""]]) // only separators
    #expect(try CSV.parse("a,b\nc") == [["a", "b"], ["c"]]) // rows of uneven length
    #expect(try CSV.parse("a\r\nb\rc\nd") == [["a"], ["b"], ["c"], ["d"]]) // Windows, old Mac, Unix
    #expect(try CSV.parse("a\u{0}b,c\u{0}") == [["a\u{0}b", "c\u{0}"]]) // null bytes
    let cell = String(repeating: "x,y\"z\n🧑🏽‍💻\r", count: 15_000) // over 100,000 characters in one cell
    #expect(try CSV.parse("\"" + cell.replacingOccurrences(of: "\"", with: "\"\"") + "\"") == [[cell]])
}

@Test func linkedInReadSurvivesEncodingsAndOddColumns() throws {
    #expect(try LinkedInExport.read(Data(linkedInSample.utf8)).map(\.name) == [
        "Amina Okello", "Dr. Mei Chen", "👩🏽‍💻 Sharma", "Jonas Lindqvist",
    ])
    var bom = Array(linkedInSample.utf8)
    bom.insert(contentsOf: [0xEF, 0xBB, 0xBF], at: 0) // UTF-8 with a byte order mark
    #expect(try LinkedInExport.read(Data(bom)).count == 4)
    #expect(try LinkedInExport.read(utf16Data(linkedInSample, bigEndian: false)).count == 4)
    #expect(try LinkedInExport.read(utf16Data(linkedInSample, bigEndian: true)).count == 4)
    // UTF-16 with an odd byte count is a clear error, not a crash.
    #expect(throws: LinkedInExport.Problem.notText) {
        try LinkedInExport.read(Data([0xFF, 0xFE, 0x41]))
    }
    // Latin-1 bytes fall back to Windows-1252.
    var latin1 = Array("First Name,Last Name\nJos".utf8)
    latin1.append(0xE9) // é in Latin-1
    latin1.append(contentsOf: ",Padilla\n".utf8)
    #expect(try LinkedInExport.read(Data(latin1)).map(\.name) == ["José Padilla"])
    // Null bytes and pure byte soup never crash.
    var withNull = Array(linkedInSample.utf8)
    withNull.insert(0, at: 5)
    _ = try? LinkedInExport.read(Data(withNull))
    _ = try? LinkedInExport.read(Data((0..<256).map { UInt8($0) }))
    // Columns in another order, with an extra column.
    #expect(try LinkedInExport.read(Data(linkedInReorderedSample.utf8)) == [
        ImportCandidate(
            name: "Amina Okello", role: "Investment Director", organisation: "Baobab Growth",
            emails: ["amina@example.com"], linkedIn: "https://www.linkedin.com/in/amina"
        )
    ])
}

// MARK: - Backup

private func sampleBackupObject() throws -> [String: Any] {
    let group = PersonGroup(
        id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!, name: "Family",
        colour: .teal, order: 0, modified: fuzzClock
    )
    let person = Person(
        id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!, name: "Amina Okello",
        role: "Director", organisation: "Baobab", emails: ["amina@example.com"], groupID: group.id,
        tags: ["energy"], followUp: day("2027-01-13"),
        history: [Interaction(
            id: UUID(uuidString: "77777777-7777-7777-7777-777777777777")!, day: day("2026-12-06"),
            text: "Lunch", kind: .meal, created: Date(timeIntervalSince1970: 1_789_500_000)
        )],
        created: Date(timeIntervalSince1970: 1_789_000_000), modified: fuzzClock
    )
    let backup = Backup(created: fuzzClock, people: [person], groups: [group])
    return try #require(JSONSerialization.jsonObject(with: try backup.data()) as? [String: Any])
}

/// One random injury to a valid backup: a removed, renamed or wrongly typed field, a doubled id,
/// an extreme date, a newer version, or nothing at all.
private func damagedBackupData(using rng: inout SeededRandom) throws -> Data {
    var object = try sampleBackupObject()
    if var people = object["people"] as? [[String: Any]], !people.isEmpty {
        let index = rng.int(in: 0..<people.count)
        switch rng.int(in: 0..<10) {
        case 0:
            let key = ["id", "name", "role", "emails", "followUp", "history", "created", "modified", "tags", "groupID"]
                .randomElement(using: &rng)!
            people[index].removeValue(forKey: key)
        case 1: people[index]["renamed-\(rng.next())"] = people[index]["name"] ?? ""
        case 2: people[index]["name"] = rng.next() % 2 == 0 ? 42 : true
        case 3: people[index]["emails"] = "amina@example.com"
        case 4: people[index]["followUp"] = ["0001-01-01", "9999-12-31", "2027-02-30", "10000-01-01", "garbage", 42]
            .randomElement(using: &rng)
        case 5: people[index]["created"] = ["0001-01-01T00:00:00.000Z", "9999-12-31T23:59:59.999Z", "soon", 12_345]
            .randomElement(using: &rng)
        case 6:
            if people.count > 1 { people[1]["id"] = people[0]["id"] } else { people.append(people[0]) }
        case 7:
            if var history = people[index]["history"] as? [[String: Any]] {
                history[0]["day"] = ["0001-01-01", "9999-12-31"].randomElement(using: &rng)
                history[0]["kind"] = "not-a-kind"
                people[index]["history"] = history
            }
        case 8: people[index]["deleted"] = "0001-01-01T00:00:00.000Z"
        default: people[index]["name"] = String(repeating: "🧑🏽‍💻", count: 100)
        }
        object["people"] = people
    }
    switch rng.int(in: 0..<6) {
    case 0: object["version"] = 2 // a newer version
    case 1: object["version"] = "1"
    case 2: object.removeValue(forKey: "format")
    case 3: object["created"] = "9999-12-31T23:59:59.999Z"
    case 4: object["extra"] = ["anything": true]
    default: break
    }
    if rng.chance(1, 10) { return Data() } // 0 bytes
    return try JSONSerialization.data(withJSONObject: object)
}

@Test(arguments: [3, 4_242, 987_654_321])
func backupSurvivesRandomDamage(seed: Int) throws {
    var rng = SeededRandom(seed: UInt64(seed))
    for iteration in 0..<250 {
        let data = try damagedBackupData(using: &rng)
        do {
            let restored = try Backup(data: data)
            // Everything readable was read, so the result must survive its own round trip.
            #expect(try Backup(data: try restored.data()) == restored, "seed \(seed), iteration \(iteration)")
        } catch is BackupError {
            // a clear error is fine
        } catch {
            Issue.record("Backup(data:) threw \(error), seed \(seed), iteration \(iteration)")
        }
    }
    #expect(throws: BackupError.notABackup) { try Backup(data: Data()) } // 0 bytes
}

@Test func backupReadsYearsOneAnd9999() throws {
    let data = Data(#"{"format":"cram-backup","version":1,"created":"0001-01-01T00:00:00.000Z","people":[{"id":"22222222-2222-2222-2222-222222222222","name":"Amina","followUp":"9999-12-31","created":"0001-01-01T00:00:00.000Z","modified":"9999-12-31T23:59:59.999Z"}],"groups":[]}"#.utf8)
    let backup = try Backup(data: data)
    #expect(backup.people[0].followUp == day("9999-12-31"))
    #expect(backup.people[0].created < Date(timeIntervalSince1970: 0))
    #expect(backup.people[0].modified > Date(timeIntervalSince1970: 4_102_444_800)) // 1 January 2100
}

// MARK: - Library folder

private func damagedPersonJSON(using rng: inout SeededRandom) throws -> [String: Any] {
    let base = Person(
        name: nameFragments[rng.int(in: 0..<nameFragments.count)], role: "Director",
        organisation: "Baobab", emails: ["a@example.com"], tags: ["energy"],
        followUp: day("2027-01-13"),
        history: [Interaction(day: day("2026-12-06"), text: "Lunch", kind: .meal)],
        created: fuzzClock
    )
    var object = try #require(JSONSerialization.jsonObject(with: RecordCoding.encoder.encode(base)) as? [String: Any])
    switch rng.int(in: 0..<7) {
    case 0:
        let key = ["id", "name", "role", "emails", "created", "history"].randomElement(using: &rng)!
        object.removeValue(forKey: key)
    case 1: object["name"] = 42
    case 2: object["emails"] = "not-an-array"
    case 3: object["followUp"] = ["0001-01-01", "9999-12-31", "2027-02-30", "not-a-date", 7].randomElement(using: &rng)
    case 4: object["created"] = ["0001-01-01T00:00:00.000Z", "9999-12-31T23:59:59.999Z", "nope"].randomElement(using: &rng)
    case 5: object["modified"] = true
    default: object["history"] = []
    }
    return object
}

@Test(arguments: [3, 4_242, 987_654_321])
func libraryFolderSurvivesRandomDamage(seed: Int) throws {
    var rng = SeededRandom(seed: UInt64(seed))
    var folders: [URL] = []
    defer { for url in folders { try? FileManager.default.removeItem(at: url) } }

    for iteration in 0..<25 {
        let folder = LibraryFolder(url: FileManager.default.temporaryDirectory
            .appendingPathComponent("CramBadInput-\(UUID())"))
        folders.append(folder.url)
        let files = FileManager.default
        try files.createDirectory(at: folder.url, withIntermediateDirectories: true)
        let metadata = folder.url.appendingPathComponent("library.json")
        switch rng.int(in: 0..<5) {
        case 0: try Data(#"{"version": 2}"#.utf8).write(to: metadata) // a newer version
        case 1: try Data("not json".utf8).write(to: metadata)
        case 2: try Data().write(to: metadata) // 0 bytes
        default: try Data(#"{"version": 1}"#.utf8).write(to: metadata)
        }
        let peopleFolder = folder.url.appendingPathComponent("People")
        let groupsFolder = folder.url.appendingPathComponent("Groups")
        try files.createDirectory(at: peopleFolder, withIntermediateDirectories: true)
        try files.createDirectory(at: groupsFolder, withIntermediateDirectories: true)

        var validIDs: [UUID] = []
        for _ in 0..<4 {
            let file = peopleFolder.appendingPathComponent("\(UUID()).json")
            if rng.chance(1, 2) {
                let person = Person(
                    name: randomName(using: &rng), followUp: rng.chance(1, 2) ? day("2027-01-13") : nil,
                    created: fuzzClock
                )
                try RecordCoding.encoder.encode(person).write(to: file)
                validIDs.append(person.id)
            } else if rng.chance(1, 5) {
                try Data().write(to: file) // 0 bytes
            } else {
                try JSONSerialization.data(withJSONObject: damagedPersonJSON(using: &rng)).write(to: file)
            }
        }
        if rng.chance(1, 3) { // doubled ids in two different files
            let object = try damagedPersonJSON(using: &rng)
            let first = peopleFolder.appendingPathComponent("\(UUID()).json")
            let second = peopleFolder.appendingPathComponent("\(UUID()).json")
            try JSONSerialization.data(withJSONObject: object).write(to: first)
            try JSONSerialization.data(withJSONObject: object).write(to: second)
        }
        let group = PersonGroup(name: "Circle", colour: .teal, modified: fuzzClock)
        try RecordCoding.encoder.encode(group).write(to: groupsFolder.appendingPathComponent("\(group.id).json"))
        if rng.chance(1, 3) {
            try JSONSerialization.data(withJSONObject: ["id": UUID().uuidString, "name": 7])
                .write(to: groupsFolder.appendingPathComponent("\(UUID()).json"))
        }

        let before = Set(try files.subpathsOfDirectory(atPath: folder.url.path))
        do {
            let result = try folder.load()
            // Everything readable is read: every record written as valid comes back.
            let loaded = Set(result.people.map(\.id))
            #expect(validIDs.allSatisfy { loaded.contains($0) }, "seed \(seed), iteration \(iteration)")
            #expect(Set(result.people.map(\.id)).count == result.people.count, "seed \(seed), iteration \(iteration)")
            #expect(result.groups.contains { $0.id == group.id }, "seed \(seed), iteration \(iteration)")
        } catch is LibraryError {
            // a clear error is fine
        } catch {
            Issue.record("LibraryFolder.load threw \(error), seed \(seed), iteration \(iteration)")
        }
        let after = Set(try files.subpathsOfDirectory(atPath: folder.url.path))
        // Never a file deleted: each one is still in place or kept aside in Unreadable.
        for path in before where path.hasSuffix(".json") {
            if after.contains(path) { continue }
            let stem = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
            #expect(after.contains { $0.hasPrefix("Unreadable/") && ($0 as NSString).lastPathComponent.hasPrefix(stem) },
                    "seed \(seed), iteration \(iteration): \(path) was deleted, not kept aside")
        }
    }
}

// MARK: - Text parsers

@Test(arguments: [3, 4_242, 987_654_321])
func followUpKindInitialsAndSearchSurviveRandomText(seed: Int) {
    var rng = SeededRandom(seed: UInt64(seed))
    let group = PersonGroup(name: "Circle 🧑🏽‍💻", colour: .teal, modified: fuzzClock)
    let people = [
        Person(name: "Amina Okello", role: "Director", organisation: "Baobab", groupID: group.id,
               tags: ["energy"], followUp: fuzzToday.adding(days: 3), created: fuzzClock),
        Person(name: "👩🏽‍💻 Sharma שלום", followUp: fuzzToday.adding(days: -2), created: fuzzClock),
        Person(name: "مرحبا Marhaba", tags: ["مريم"], created: fuzzClock),
        Person(name: "e\u{301} combining", created: fuzzClock),
        Person(name: String(repeating: "long ", count: 500) + "Name", followUp: fuzzToday, created: fuzzClock),
        Person(name: "Deleted Dan", followUp: fuzzToday, created: fuzzClock, deleted: fuzzClock),
    ]
    let list = PeopleList(people: people, groups: [group], today: fuzzToday)
    let everyoneIDs = Set(list.sections(.everyone).flatMap { $0.people.map { $0.id } })
    let withDate = people.filter { $0.deleted == nil && $0.followUp != nil }.count
    #expect(list.count(.today) + list.count(.upcoming) == withDate)
    #expect(list.count(.everyone) == people.filter { $0.deleted == nil }.count)

    for iteration in 0..<1_500 {
        let text = randomText(using: &rng)
        if let match = FollowUpParser.parse(text, today: fuzzToday) {
            #expect(match.day > fuzzToday, "seed \(seed), iteration \(iteration)")
            #expect(match.range.lowerBound >= text.startIndex && match.range.upperBound <= text.endIndex,
                    "seed \(seed), iteration \(iteration)")
            _ = text[match.range]
        }
        #expect(InteractionKind.allCases.contains(KindDetector.detect(text)), "seed \(seed), iteration \(iteration)")
        #expect(Initials.from(randomName(using: &rng)).count <= 2, "seed \(seed), iteration \(iteration)")
        let searched = list.sections(.everyone, search: text).flatMap { $0.people }
        #expect(searched.count <= everyoneIDs.count, "seed \(seed), iteration \(iteration)")
        #expect(searched.allSatisfy { everyoneIDs.contains($0.id) }, "seed \(seed), iteration \(iteration)")
    }
}

@Test func initialsNeverExceedTwoLetters() {
    for name in ["ß Lin", "Amina ﬀ", "ﬃ Fan", "ŉ Oslo"] {
        #expect(Initials.from(name).count == 2, "name: \(name)")
    }
}
