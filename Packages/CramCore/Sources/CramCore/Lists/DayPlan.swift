import Foundation

/// The rules behind the Today screen: who to talk to today, the week ahead,
/// coming birthdays, a reason to write, and who you were in touch with today.
public struct DayPlan: Sendable {
    public struct Waiting: Identifiable, Equatable, Sendable {
        public struct Last: Equatable, Sendable {
            /// The newest words that say something. When later entries say nothing, they carry their
            /// own day: "3 Sep: Lunch". Empty when no entry says anything.
            public let text: String
            /// DueText.ago of the newest entry.
            public let ago: String

            public init(text: String, ago: String) {
                self.text = text
                self.ago = ago
            }
        }

        public let person: Person
        /// What was last talked about and how long ago. Nil without history.
        public let last: Last?
        /// DueText.short words when the follow-up is late, nil when due today or here for a birthday only.
        public let late: String?
        /// Birthdays.today words for the birthdays today on this page, two joined with ", ".
        public let birthday: String?

        public var id: Person.ID { person.id }

        public init(person: Person, last: Last?, late: String?, birthday: String?) {
            self.person = person
            self.last = last
            self.late = late
            self.birthday = birthday
        }
    }

    public struct Day: Identifiable, Equatable, Sendable {
        public let day: CalendarDay
        /// "Today", then the short weekday: "Thu", "Fri".
        public let weekday: String
        public let people: [Person]
        public let birthdays: [BirthdayEntry]

        public var id: CalendarDay { day }

        public init(day: CalendarDay, weekday: String, people: [Person], birthdays: [BirthdayEntry]) {
            self.day = day
            self.weekday = weekday
            self.people = people
            self.birthdays = birthdays
        }
    }

    public struct Coming: Identifiable, Equatable, Sendable {
        public let id: String
        public let person: Person
        public let day: CalendarDay
        public let when: String
        public let text: String
        public let detail: String

        public init(id: String, person: Person, day: CalendarDay, when: String, text: String, detail: String) {
            self.id = id
            self.person = person
            self.day = day
            self.when = when
            self.text = text
            self.detail = detail
        }
    }

    public struct Hello: Identifiable, Equatable, Sendable {
        public let person: Person
        /// "A year ago", "4 months ago", or "Nothing written yet" for a new face.
        public let when: String
        /// What was written then, on one line, empty when the entry says nothing. For a new face
        /// their role and organisation.
        public let text: String
        /// Somebody nothing was ever written about.
        public let isNew: Bool

        public var id: Person.ID { person.id }

        public init(person: Person, when: String, text: String, isNew: Bool = false) {
            self.person = person
            self.when = when
            self.text = text
            self.isNew = isNew
        }
    }

    public struct InTouch: Identifiable, Equatable, Sendable {
        public let person: Person
        public let entry: Interaction
        /// What was written, on one line. Empty when the entry says nothing.
        public var text: String { DayPlan.saysNothing(entry) ? "" : DayPlan.oneLine(entry.text) }
        /// "Next 13 Jan" from DueText.date, nil without a follow-up.
        public let next: String?

        public var id: Person.ID { person.id }

        public init(person: Person, entry: Interaction, next: String?) {
            self.person = person
            self.entry = entry
            self.next = next
        }
    }

    public let summary: String
    public let waiting: [Waiting]
    public let week: [Day]
    public let birthdays: [Coming]
    public let hellos: [Hello]
    public let inTouch: [InTouch]

    public init(people: [Person], today: CalendarDay) {
        let living = people.filter { $0.deleted == nil }
        let allEntries = Birthdays.all(living)

        // The birthdays on each page today: their own or a member's.
        var todayBirthdays: [Person.ID: [BirthdayEntry]] = [:]
        for entry in allEntries where entry.birthday.next(from: today) == today && Birthdays.hasCome(entry.birthday, on: today) {
            todayBirthdays[entry.person.id, default: []].append(entry)
        }

        // Who is in waiting: a follow-up today or earlier, or a birthday today nobody has logged yet.
        var waiting: [Waiting] = []
        for person in living {
            let due = person.followUp.map { $0 <= today } ?? false
            let entries = todayBirthdays[person.id] ?? []
            let loggedToday = person.history.first?.day == today
            if !due && (entries.isEmpty || loggedToday) { continue }
            let late: String?
            if let followUp = person.followUp, followUp < today {
                late = DueText.short(followUp, today: today)
            } else {
                late = nil
            }
            let birthday = entries.isEmpty ? nil : Self.birthdayWords(entries, today: today)
            let last = person.history.first.map { newest in
                let words = person.history.first { !Self.saysNothing($0) }.map { entry in
                    let text = Self.oneLine(entry.text)
                    return entry.day == newest.day ? text : "\(DueText.date(entry.day, today: today)): \(text)"
                }
                return Waiting.Last(
                    text: words ?? "",
                    ago: DueText.ago(newest.day, today: today)
                        + (person.noReplySince == nil ? "" : ", no reply"))
            }
            waiting.append(Waiting(person: person, last: last, late: late, birthday: birthday))
        }
        waiting.sort { a, b in
            let rankA = Self.waitingRank(a.person, today: today)
            let rankB = Self.waitingRank(b.person, today: today)
            if rankA != rankB { return rankA < rankB }
            // The longest waiting first, by name within one day.
            if rankA == 0, let dueA = a.person.followUp, let dueB = b.person.followUp, dueA != dueB {
                return dueA < dueB
            }
            return Self.byName(a.person, b.person)
        }

        // Today and the six days after it.
        var week: [Day] = []
        for offset in 0...6 {
            let day = today.adding(days: offset)
            let people: [Person]
            if offset == 0 {
                people = waiting.map(\.person)
            } else {
                people = living.filter { $0.followUp == day }.sorted(by: Self.byName)
            }
            let birthdays = allEntries.filter {
                $0.birthday.next(from: today) == day && Birthdays.hasCome($0.birthday, on: day)
            }
            week.append(Day(
                day: day,
                weekday: offset == 0 ? "Today" : Self.weekdayName(day),
                people: people,
                birthdays: birthdays))
        }

        // Birthdays from tomorrow to 14 days ahead.
        var coming: [(entry: BirthdayEntry, day: CalendarDay)] = []
        for entry in allEntries {
            let next = entry.birthday.next(from: today)
            let ahead = today.days(until: next)
            guard ahead >= 1, ahead <= 14, Birthdays.hasCome(entry.birthday, on: next) else { continue }
            coming.append((entry, next))
        }
        coming.sort { a, b in
            if a.day != b.day { return a.day < b.day }
            let comparison = Text.compare(a.entry.name, b.entry.name)
            if comparison != .orderedSame { return comparison == .orderedAscending }
            return Self.comingID(a.entry) < Self.comingID(b.entry)
        }
        let birthdays: [Coming] = coming.map { pair in
            let (entry, next) = pair
            let when = today.days(until: next) == 1 ? "Tomorrow" : DueText.dateWithWeekday(next, today: today)
            let text = entry.birthday.turning(on: next).map { "\(entry.name) turns \($0)" }
                ?? "\(entry.name) has a birthday"
            let detail = entry.member == nil ? entry.person.organisation : Birthdays.memberDetail(entry)
            return Coming(
                id: Self.comingID(entry), person: entry.person, day: next,
                when: when, text: text, detail: detail)
        }

        // A reason to write, unless the day already has enough on it: a memory of this date, a long
        // silence, or somebody in Cram nothing was ever written about.
        var hellos: [Hello] = []
        let waitingIDs = Set(waiting.map(\.person.id))
        if waiting.count <= 3 {
            let candidates = living.filter { person in
                guard !person.isQuiet, person.noReplySince == nil, person.followUp == nil,
                      !waitingIDs.contains(person.id), let last = person.history.first
                else { return false }
                return last.day.days(until: today) > 60
            }
            // The days around this date in earlier years, so that each entry needs only one look.
            var anniversaries: [CalendarDay: (distance: Int, years: Int)] = [:]
            for years in 1...60 {
                let date = today.adding(months: -12 * years)
                for offset in -3...3 { anniversaries[date.adding(days: offset)] = (abs(offset), years) }
            }
            var memories: [(person: Person, entry: Interaction, distance: Int, years: Int)] = []
            for person in candidates {
                let found = person.history.compactMap { entry -> (entry: Interaction, distance: Int, years: Int)? in
                    guard let match = anniversaries[entry.day], !Self.saysNothing(entry) else { return nil }
                    return (entry, match.distance, match.years)
                }
                guard let best = found.min(by: { ($0.distance, $0.years) < ($1.distance, $1.years) }) else { continue }
                memories.append((person, best.entry, best.distance, best.years))
            }
            memories.sort { a, b in
                if (a.distance, a.years) != (b.distance, b.years) { return (a.distance, a.years) < (b.distance, b.years) }
                return Self.byName(a.person, b.person)
            }
            let memoryHellos = memories.map { item -> Hello in
                // Not DueText.ago, which would still say "11 months ago" three days before the date.
                let when = item.years == 1 ? "A year ago" : "\(item.years) years ago"
                return Hello(person: item.person, when: when, text: Self.oneLine(item.entry.text))
            }
            // The silent longest, at most twenty, starting at another one each day.
            let memoryIDs = Set(memories.map(\.person.id))
            var silentPeople = candidates.filter {
                !memoryIDs.contains($0.id) && $0.history[0].day.days(until: today) > 90
            }
            silentPeople.sort { a, b in
                let dayA = a.history[0].day, dayB = b.history[0].day
                if dayA != dayB { return dayA < dayB }
                return Self.byName(a, b)
            }
            let silences = Self.turned(Array(silentPeople.prefix(20)), by: today.day).map { person -> Hello in
                let last = person.history[0]
                let when = DueText.ago(last.day, today: today)
                let words = Self.saysNothing(last) ? "" : Self.oneLine(last.text)
                return Hello(person: person, when: when, text: words)
            }
            // Whoever has been in Cram the longest first. Everybody has a turn, however many were
            // imported. The week of waiting holds only while another reason or an older new face
            // is there; otherwise the people just added fill Today too.
            let newFaces = living.filter {
                $0.history.isEmpty && !$0.isQuiet && $0.followUp == nil && !waitingIDs.contains($0.id)
            }.sorted { a, b in
                a.created != b.created ? a.created < b.created : Self.byName(a, b)
            }
            var olderNewFaces: [Person] = []
            var recentNewFaces: [Person] = []
            for person in newFaces {
                let age = CalendarDay(person.created).days(until: today)
                if age >= 7 { olderNewFaces.append(person) }
                else if age >= 0 { recentNewFaces.append(person) }
                // A creation date after today keeps the old behaviour: no suggestion yet.
            }
            let turn = CalendarDay(year: 2000, month: 1, day: 1).map { max(0, $0.days(until: today)) } ?? 0
            let faces = memories.isEmpty && silences.isEmpty && olderNewFaces.isEmpty
                ? recentNewFaces : olderNewFaces
            let newcomers = Self.turned(faces, by: turn).prefix(20).map { person in
                Hello(
                    person: person, when: "Nothing written yet",
                    text: [person.role, person.organisation].filter { !$0.isEmpty }.joined(separator: ", "),
                    isNew: true
                )
            }
            hellos = Self.threes([Array(memoryHellos.prefix(20)), silences, newcomers])
        }

        // Who you were in touch with today, the newest entry first.
        var inTouch: [InTouch] = []
        for person in living {
            guard let newest = person.history.first, newest.day == today else { continue }
            let next = person.followUp.map { "Next \(DueText.date($0, today: today))" }
            inTouch.append(InTouch(person: person, entry: newest, next: next))
        }
        inTouch.sort { a, b in
            if a.entry.created != b.entry.created { return a.entry.created > b.entry.created }
            return Self.byName(a.person, b.person)
        }

        // One sentence in plain words.
        let summary: String
        if living.isEmpty {
            summary = ""
        } else if !waiting.isEmpty {
            let entriesToday = waiting.flatMap { todayBirthdays[$0.person.id] ?? [] }
            let birthdayOnly = waiting.count == 1
                && waiting[0].late == nil
                && !(waiting[0].person.followUp.map { $0 <= today } ?? false)
                && entriesToday.count == 1
            if birthdayOnly {
                summary = Birthdays.title(entriesToday[0], on: today) + "."
            } else {
                var sentence = "\(CountWords.people(waiting.count)) to talk to"
                if entriesToday.count == 1 {
                    let entry = entriesToday[0]
                    sentence += entry.birthday.turning(on: today).map { ", and \(entry.name) turns \($0)" }
                        ?? ", and \(entry.name) has a birthday"
                } else if entriesToday.count > 1 {
                    sentence += ", and \(entriesToday.count) birthdays"
                }
                summary = sentence + "."
            }
        } else if !inTouch.isEmpty {
            let touched = CountWords.people(inTouch.count).lowercased()
            summary = "You were in touch with \(touched) today."
        } else {
            var sentence = "Nobody is waiting for you today."
            let upcoming = living.compactMap { person -> (person: Person, due: CalendarDay)? in
                guard let followUp = person.followUp, followUp > today else { return nil }
                return (person, followUp)
            }.sorted { a, b in
                if a.due != b.due { return a.due < b.due }
                return Self.byName(a.person, b.person)
            }
            if let first = upcoming.first {
                let next = first.due
                if next == today.adding(days: 1) {
                    sentence += " Next is \(first.person.name) tomorrow."
                } else {
                    sentence += " Next is \(first.person.name) on \(DueText.dateWithWeekday(next, today: today))."
                }
            }
            summary = sentence
        }

        self.summary = summary
        self.waiting = waiting
        self.week = week
        self.birthdays = birthdays
        self.hellos = hellos
        self.inTouch = inTouch
    }

    /// 0 late, 1 due today, 2 birthday only.
    private static func waitingRank(_ person: Person, today: CalendarDay) -> Int {
        guard let followUp = person.followUp else { return 2 }
        if followUp < today { return 0 }
        if followUp == today { return 1 }
        return 2
    }

    /// The same people, starting at another one.
    private static func turned<Element>(_ list: [Element], by count: Int) -> [Element] {
        guard !list.isEmpty else { return [] }
        let start = count % list.count
        return Array(list[start...] + list[..<start])
    }

    /// Memories, silences and new faces in the threes the screen shows: one of each, and people of
    /// different groups where there are any. New faces fill up a three only when nobody else is left.
    private static func threes(_ sources: [[Hello]]) -> [Hello] {
        var sources = sources
        var result: [Hello] = []
        while !sources.allSatisfy(\.isEmpty) {
            var three: [[Hello]] = [[], [], []]
            // One of each, then who is left, a second new face last of all.
            for source in [0, 1, 2, 0, 1, 0, 2, 2] {
                let chosen = three.joined()
                guard chosen.count < 3, !sources[source].isEmpty else { continue }
                if source == 2, !three[2].isEmpty, !(sources[0] + sources[1]).isEmpty { continue }
                let groups = Set(chosen.compactMap(\.person.groupID))
                let index = sources[source].firstIndex { hello in
                    hello.person.groupID.map { !groups.contains($0) } ?? true
                } ?? 0
                three[source].append(sources[source].remove(at: index))
            }
            result += three.joined()
        }
        return result
    }

    private static func byName(_ a: Person, _ b: Person) -> Bool {
        let comparison = Text.compare(a.name, b.name)
        if comparison != .orderedSame { return comparison == .orderedAscending }
        return a.id.uuidString < b.id.uuidString
    }

    private static func comingID(_ entry: BirthdayEntry) -> String {
        entry.member?.id.uuidString ?? entry.person.id.uuidString
    }

    private static func birthdayWords(_ entries: [BirthdayEntry], today: CalendarDay) -> String {
        entries
            .sorted { Text.compare($0.name, $1.name) == .orderedAscending }
            .map { Birthdays.today($0, today: today) }
            .joined(separator: ", ")
    }

    /// The short weekday, "Thu".
    private static func weekdayName(_ day: CalendarDay) -> String {
        let utc = TimeZone(identifier: "UTC")!
        let formatter = DateFormatter()
        formatter.locale = DueText.english
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        formatter.calendar = calendar
        formatter.timeZone = utc
        formatter.setLocalizedDateFormatFromTemplate("EEE")
        return formatter.string(from: day.date(hour: 0, in: utc))
    }

    /// The green button leaves only these words.
    private static func saysNothing(_ entry: Interaction) -> Bool {
        entry.text.trimmingCharacters(in: .whitespacesAndNewlines) == "Got in touch."
    }

    /// One line, line breaks as spaces, at most 120 characters, cut at a word with "…".
    private static func oneLine(_ text: String) -> String {
        let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let limit = 120
        guard flat.count > limit else { return flat }
        let end = flat.index(flat.startIndex, offsetBy: limit)
        if let space = flat[..<end].lastIndex(of: " ") {
            return flat[..<space] + "…"
        }
        return String(flat[..<end].dropLast()) + "…"
    }
}

/// Numbers in words up to ten, digits from eleven.
private enum CountWords {
    static func people(_ count: Int) -> String {
        switch count {
        case 1: return "One person"
        case 2: return "Two people"
        case 3: return "Three people"
        case 4: return "Four people"
        case 5: return "Five people"
        case 6: return "Six people"
        case 7: return "Seven people"
        case 8: return "Eight people"
        case 9: return "Nine people"
        case 10: return "Ten people"
        default: return "\(count) people"
        }
    }
}
