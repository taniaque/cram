import Foundation

/// The rules behind the Today screen: who to talk to today, the week ahead, open promises,
/// coming birthdays, a reason to write, and what was already done today.
public struct DayPlan: Sendable {
    public struct Waiting: Identifiable, Equatable, Sendable {
        public let person: Person
        /// DueText.short words when the follow-up is late, nil when due today or here for a birthday only.
        public let late: String?
        /// Birthdays.today words for the birthdays today on this page, two joined with ", ".
        public let birthday: String?

        public var id: Person.ID { person.id }

        public init(person: Person, late: String?, birthday: String?) {
            self.person = person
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
        public let reason: String

        public var id: Person.ID { person.id }

        public init(person: Person, reason: String) {
            self.person = person
            self.reason = reason
        }
    }

    public struct Done: Identifiable, Equatable, Sendable {
        public let person: Person
        public let entry: Interaction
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
    public let promises: [Person]
    public let birthdays: [Coming]
    public let hellos: [Hello]
    public let done: [Done]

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
            waiting.append(Waiting(person: person, late: late, birthday: birthday))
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

        // Open promises among those not waiting.
        let waitingIDs = Set(waiting.map(\.person.id))
        var promises = living.filter { !$0.promised.isEmpty && !waitingIDs.contains($0.id) }
        promises.sort { a, b in
            switch (a.followUp, b.followUp) {
            case let (left?, right?):
                if left != right { return left < right }
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): break
            }
            switch (a.history.first?.day, b.history.first?.day) {
            case let (left?, right?):
                if left != right { return left > right }
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): break
            }
            return Self.byName(a, b)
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

        // A reason to write, unless the day already has enough on it.
        var hellos: [Hello] = []
        if waiting.count <= 3 {
            let candidates = living.filter { person in
                person.followUp == nil
                    && !person.history.isEmpty
                    && person.history[0].day.days(until: today) > 60
            }
            var yearAgo: [(person: Person, entry: Interaction, distance: Int, years: Int)] = []
            for person in candidates {
                var best: (entry: Interaction, distance: Int, years: Int)?
                for entry in person.history {
                    let years = today.year - entry.day.year
                    guard years == 1 || years == 2,
                          entry.text.trimmingCharacters(in: .whitespacesAndNewlines) != "Got in touch.",
                          let anniversary = Self.anniversary(of: today, in: entry.day.year)
                    else { continue }
                    let distance = abs(entry.day.days(until: anniversary))
                    guard distance <= 3 else { continue }
                    if let current = best {
                        if distance > current.distance || (distance == current.distance && years < current.years) { continue }
                    }
                    best = (entry, distance, years)
                }
                if let best { yearAgo.append((person, best.entry, best.distance, best.years)) }
            }
            yearAgo.sort { a, b in
                if a.distance != b.distance { return a.distance < b.distance }
                if a.years != b.years { return a.years > b.years }
                return Self.byName(a.person, b.person)
            }
            for item in yearAgo {
                let label = item.years == 1 ? "A year ago" : "2 years ago"
                hellos.append(Hello(person: item.person, reason: "\(label): \(Self.oneLine(item.entry.text))"))
            }
            // The silent longest, at most twenty, starting at another one each day.
            let yearAgoIDs = Set(yearAgo.map(\.person.id))
            var silent = candidates.filter {
                !yearAgoIDs.contains($0.id) && $0.history[0].day.days(until: today) > 90
            }
            silent.sort { a, b in
                let dayA = a.history[0].day, dayB = b.history[0].day
                if dayA != dayB { return dayA < dayB }
                return Self.byName(a, b)
            }
            silent = Array(silent.prefix(20))
            if !silent.isEmpty {
                let start = today.day % silent.count
                silent = Array(silent[start...] + silent[..<start])
                for person in silent {
                    let last = person.history[0]
                    let when = DueText.date(last.day, today: today)
                    let text = Self.oneLine(last.text)
                    if last.text.trimmingCharacters(in: .whitespacesAndNewlines) == "Got in touch." {
                        hellos.append(Hello(person: person, reason: "Last time, \(when)"))
                    } else {
                        hellos.append(Hello(person: person, reason: "Last time, \(when): \(text)"))
                    }
                }
            }
        }

        // What was already done today, the newest entry first.
        var done: [Done] = []
        for person in living {
            guard let newest = person.history.first, newest.day == today else { continue }
            let next = person.followUp.map { "Next \(DueText.date($0, today: today))" }
            done.append(Done(person: person, entry: newest, next: next))
        }
        done.sort { a, b in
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
        } else if !done.isEmpty {
            let touched = done.count == 1 ? "one person" : "\(done.count) people"
            summary = "That is everyone for today. You were in touch with \(touched)."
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
        self.promises = promises
        self.birthdays = birthdays
        self.hellos = hellos
        self.done = done
    }

    /// 0 late, 1 due today, 2 birthday only.
    private static func waitingRank(_ person: Person, today: CalendarDay) -> Int {
        guard let followUp = person.followUp else { return 2 }
        if followUp < today { return 0 }
        if followUp == today { return 1 }
        return 2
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

    /// Today's month and day in `year`, moved to 28 February when 29 February does not exist there.
    private static func anniversary(of today: CalendarDay, in year: Int) -> CalendarDay? {
        if today.month == 2, today.day == 29, !Self.isLeap(year) {
            return CalendarDay(year: year, month: 2, day: 28)
        }
        return CalendarDay(year: year, month: today.month, day: today.day)
    }

    private static func isLeap(_ year: Int) -> Bool {
        year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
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
        return String(flat[..<end]) + "…"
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
