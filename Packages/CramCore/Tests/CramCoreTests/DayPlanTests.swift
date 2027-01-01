import Foundation
import Testing
@testable import CramCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private let fixed = Date(timeIntervalSince1970: 1_790_000_000)
private let later = Date(timeIntervalSince1970: 1_791_000_000)

private let today = day("2027-01-10") // a Sunday

private func person(
    _ name: String, birthday: Birthday? = nil, family: [FamilyMember] = [],
    organisation: String = "", role: String = "", group: PersonGroup.ID? = nil,
    followUp: CalendarDay? = nil, promised: String = "", history: [Interaction] = [],
    deleted: Date? = nil, created: Date = fixed
) -> Person {
    Person(
        name: name, role: role, organisation: organisation, birthday: birthday,
        groupID: group, followUp: followUp, promised: promised, family: family, history: history,
        created: created, deleted: deleted
    )
}

private let groupA = PersonGroup(id: UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")!, name: "Group A", colour: .slate)
private let groupB = PersonGroup(id: UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000002")!, name: "Group B", colour: .slate)
private let groupC = PersonGroup(id: UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000003")!, name: "Group C", colour: .slate)

/// A person with no history at all, created `daysAgo` days before today.
private func newFace(
    _ name: String, organisation: String = "", role: String = "", group: PersonGroup.ID? = nil,
    createdDaysAgo: Int, birthday: Birthday? = nil, followUp: CalendarDay? = nil
) -> Person {
    person(name, birthday: birthday, organisation: organisation, role: role, group: group,
           followUp: followUp,
           created: today.adding(days: -createdDaysAgo).date(hour: 12))
}

private func member(
    _ relation: FamilyRelation, _ name: String, personID: Person.ID? = nil,
    birthday: Birthday? = nil
) -> FamilyMember {
    FamilyMember(relation: relation, personID: personID, name: name, birthday: birthday)
}

private func entry(_ text: String, on dayText: String, created: Date = fixed) -> Interaction {
    Interaction(day: CalendarDay(dayText)!, text: text, kind: .note, created: created)
}

extension DayPlan.Hello {
    fileprivate var reason: String { text.isEmpty ? when : "\(when): \(text)" }
}

// MARK: Waiting

@Test func waitingIsLateLongestFirstThenDueTodayThenBirthdayOnlyByName() {
    let plan = DayPlan(people: [
        person("Zulu Late", followUp: day("2027-01-05")),
        person("Alpha Late", followUp: day("2027-01-09")),
        person("Bella Due", followUp: today),
        person("Aaron Due", followUp: today),
        person("Birthday Bri", birthday: Birthday(day: 10, month: 1, year: 1990)),
        person("Future Fay", birthday: Birthday(day: 10, month: 1, year: 1990), followUp: day("2027-01-20")),
        person("Nothing Nia"),
    ], today: today)
    #expect(plan.waiting.map(\.person.name) == [
        "Zulu Late", "Alpha Late", "Aaron Due", "Bella Due", "Birthday Bri", "Future Fay"
    ])
    #expect(plan.waiting.map(\.late) == ["5 days late", "1 day late", nil, nil, nil, nil])
    #expect(plan.waiting.map(\.birthday) == [nil, nil, nil, nil, "Turns 37 today", "Turns 37 today"])
    #expect(plan.waiting.map(\.id) == plan.waiting.map(\.person.id))
    #expect(plan.summary == "Six people to talk to, and 2 birthdays.")
    // For today the week lists everyone in waiting, in that order.
    #expect(plan.week[0].people.map(\.name) == plan.waiting.map(\.person.name))
    #expect(plan.week[0].weekday == "Today")
}

@Test func waitingShowsTheNewestWordsWithTheirOwnDayWhenLaterEntriesSayNothing() {
    let plan = DayPlan(people: [person("Amina", followUp: today, history: [
        entry("Got in touch.\r\n", on: "2027-01-09"),
        entry("Lunch\r\nat the market", on: "2027-01-02"),
        entry("First met", on: "2025-11-10"),
    ])], today: today)
    #expect(plan.waiting[0].last?.text == "2 Jan: Lunch at the market")
    #expect(plan.waiting[0].last?.ago == "Yesterday")
}

@Test func waitingWithoutWordsOrHistoryHasNoLastWords() {
    let plan = DayPlan(people: [
        person("Empty", followUp: today),
        person("Silent", followUp: today, history: [entry("Got in touch.", on: "2026-12-01")]),
        person("Future", followUp: today, history: [entry("Later", on: "2027-01-11")]),
    ], today: today)
    #expect(plan.waiting.first { $0.person.name == "Empty" }?.last == nil)
    #expect(plan.waiting.first { $0.person.name == "Silent" }?.last?.text == "")
    #expect(plan.waiting.first { $0.person.name == "Silent" }?.last?.ago == "5 weeks ago")
    #expect(plan.waiting.first { $0.person.name == "Future" }?.last == .init(text: "Later", ago: "Today"))
}

@Test func someoneLateWithABirthdayKeepsBothWords() {
    let mei = person("Mei Tanaka", birthday: Birthday(day: 10, month: 1, year: 1989),
                    followUp: day("2027-01-08"))
    let plan = DayPlan(people: [mei], today: today)
    #expect(plan.waiting.count == 1)
    #expect(plan.waiting[0].late == "2 days late")
    #expect(plan.waiting[0].birthday == "Turns 38 today")
    #expect(plan.summary == "One person to talk to, and Mei Tanaka turns 38.")
}

@Test func anEntryTodayAndABirthdayTodayLeaveWaitingButStayInDone() {
    let logged = person("Logged Lea", birthday: Birthday(day: 10, month: 1, year: 1990),
                         history: [entry("Happy birthday!", on: "2027-01-10")])
    let other = person("Other Omar", history: [entry("A call", on: "2027-01-10")])
    let plan = DayPlan(people: [logged, other], today: today)
    #expect(plan.waiting.isEmpty)
    #expect(plan.inTouch.map(\.person.name) == ["Logged Lea", "Other Omar"])
    #expect(plan.summary == "You were in touch with two people today.")
}

@Test func aMemberBirthdayAloneMakesTheWholeSentence() {
    let amina = person("Amina Okello", family: [member(.child, "Leo", birthday: Birthday(day: 10, month: 1, year: 2025))])
    let plan = DayPlan(people: [amina], today: today)
    #expect(plan.waiting[0].birthday == "Leo turns 2 today")
    #expect(plan.summary == "Leo turns 2 today.")
}

// MARK: The week

@Test func theWeekIsTodayAndSixDaysWithNamesAndBirthdays() {
    let plan = DayPlan(people: [
        person("Late Lena", followUp: day("2027-01-08")),
        person("Today Tom", followUp: today),
        person("Zoe", followUp: day("2027-01-13")),
        person("Amy", followUp: day("2027-01-13")),
        person("Midweek Mia", followUp: day("2027-01-11")),
        person("Weekend Will", followUp: day("2027-01-16")),
        person("Birthday Bob", birthday: Birthday(day: 13, month: 1, year: 1990)),
        person("Far Fred", followUp: day("2027-01-25")),
    ], today: today)
    #expect(plan.week.count == 7)
    #expect(plan.week.map(\.day) == (0...6).map { today.adding(days: $0) })
    #expect(plan.week.map(\.id) == plan.week.map(\.day))
    #expect(plan.week.map(\.weekday) == ["Today", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"])
    #expect(plan.week[0].people.map(\.name) == ["Late Lena", "Today Tom"])
    #expect(plan.week[1].people.map(\.name) == ["Midweek Mia"])
    #expect(plan.week[3].people.map(\.name) == ["Amy", "Zoe"])
    #expect(plan.week[6].people.map(\.name) == ["Weekend Will"])
    #expect(plan.week[3].birthdays.map(\.name) == ["Birthday Bob"])
    #expect(plan.week[2].birthdays.isEmpty)
}

@Test func theWeekCrossesTheTurnOfTheYear() {
    let newYear = day("2026-12-30") // a Wednesday
    let prit = person("Priti Sharma", followUp: day("2027-01-02"))
    let nia = person("New Year Nia", birthday: Birthday(day: 2, month: 1, year: 1990))
    let plan = DayPlan(people: [prit, nia], today: newYear)
    #expect(plan.week.map(\.day).first == newYear)
    #expect(plan.week[2].day == day("2027-01-01"))
    #expect(plan.week.map(\.weekday) == ["Today", "Thu", "Fri", "Sat", "Sun", "Mon", "Tue"])
    #expect(plan.week[3].people.map(\.name) == ["Priti Sharma"])
    #expect(plan.week[3].birthdays.map(\.name) == ["New Year Nia"])
    #expect(plan.summary == "Nobody is waiting for you today. Next is Priti Sharma on Saturday 2 January.")
    #expect(plan.birthdays.map(\.when) == ["Saturday 2 January"])
    #expect(plan.birthdays.map(\.text) == ["New Year Nia turns 37"])
}

@Test func theNextFollowUpSaysTomorrowForTomorrow() {
    let plan = DayPlan(people: [person("Priti Sharma", followUp: day("2027-01-11"))], today: today)
    #expect(plan.summary == "Nobody is waiting for you today. Next is Priti Sharma tomorrow.")
}

// MARK: Coming birthdays

@Test func comingBirthdaysRunFromTomorrowToFourteenDays() {
    let amina = person("Amina Okello", birthday: Birthday(day: 12, month: 1, year: 1986), organisation: "Baobab")
    let james = person("James", family: [member(.child, "Leo", birthday: Birthday(day: 11, month: 1, year: 2025))])
    let mei = person("Mei Chen", birthday: Birthday(day: 24, month: 1))
    let piet = person("Piet Pieters", birthday: Birthday(day: 25, month: 1, year: 1980))
    let plan = DayPlan(people: [amina, james, mei, piet], today: today)
    #expect(plan.birthdays.map(\.day) == [day("2027-01-11"), day("2027-01-12"), day("2027-01-24")])
    #expect(plan.birthdays.map(\.when) == ["Tomorrow", "Tuesday 12 January", "Sunday 24 January"])
    #expect(plan.birthdays.map(\.text) == ["Leo turns 2", "Amina Okello turns 41", "Mei Chen has a birthday"])
    #expect(plan.birthdays.map(\.detail) == ["James' child", "Baobab", ""])
    #expect(plan.birthdays[0].id == james.family[0].id.uuidString)
    #expect(plan.birthdays[1].id == amina.id.uuidString)
    #expect(plan.week[1].birthdays.map(\.name) == ["Leo"])
    #expect(plan.week[2].birthdays.map(\.name) == ["Amina Okello"])
}

@Test func twentyNinthOfFebruaryAndExpectedBabies() {
    let leap = Birthday(day: 29, month: 2, year: 2000)!
    // In a leap year, the day before the birthday it is tomorrow.
    let beforeLeap = DayPlan(people: [person("Leap Lyn", birthday: leap)], today: day("2028-02-28"))
    #expect(beforeLeap.waiting.isEmpty)
    #expect(beforeLeap.birthdays.map(\.when) == ["Tomorrow"])
    #expect(beforeLeap.birthdays.map(\.text) == ["Leap Lyn turns 28"])
    // In a normal year it falls on 28 February, today.
    let inNormalYear = DayPlan(people: [person("Leap Lyn", birthday: leap)], today: day("2027-02-28"))
    #expect(inNormalYear.waiting.map(\.birthday) == ["Turns 27 today"])
    #expect(inNormalYear.summary == "Leap Lyn turns 27 today.")
    // An expected baby and the day of birth itself are no birthdays.
    let amina = person("Amina Okello", family: [
        member(.child, "Expected", birthday: Birthday(day: 9, month: 3, year: 2027)),
        member(.child, "BornToday", birthday: Birthday(day: 10, month: 1, year: 2027)),
    ])
    let plan = DayPlan(people: [amina], today: today)
    #expect(plan.waiting.isEmpty)
    #expect(plan.birthdays.isEmpty)
    #expect(plan.week.flatMap(\.birthdays).isEmpty)
}

@Test func theSameBabyOnTwoPartnersPagesCountsOnce() {
    let amina = person("Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000002")!),
        member(.child, "Leo", birthday: Birthday(day: 10, month: 1, year: 2025)),
    ])
    let jonas = person("Jonas Lindqvist", family: [
        member(.partner, "Amina Okello", personID: amina.id),
        member(.child, "leo", birthday: Birthday(day: 10, month: 1, year: 2025)),
    ])
    let plan = DayPlan(people: [amina, jonas], today: today)
    #expect(plan.waiting.map(\.person.name) == ["Amina Okello"])
    #expect(plan.waiting[0].birthday == "Leo turns 2 today")
    #expect(plan.week[0].birthdays.count == 1)
    #expect(plan.summary == "Leo turns 2 today.")
}

// MARK: Hellos

@Test func oneAndTwoYearsAgoComeFirstClosestDateThenLatestYear() {
    let plan = DayPlan(people: [
        person("Amy A", history: [entry("Coffee then", on: "2026-01-09")]),
        person("Bob B", history: [entry("Two years", on: "2025-01-12"), entry("One year", on: "2026-01-11")]),
        person("Cleo C", history: [entry("Exactly two years", on: "2025-01-10")]),
        person("Got G", history: [entry("Got in touch.", on: "2026-01-10")]),
        person("Recent R", history: [entry("Recent", on: "2026-12-20")]),
        person("Due D", followUp: day("2027-02-01"), history: [entry("Year ago", on: "2026-01-10")]),
    ], today: today)
    #expect(plan.hellos.map(\.person.name) == ["Cleo C", "Amy A", "Got G", "Bob B"])
    #expect(plan.hellos.map(\.reason) == [
        "2 years ago: Exactly two years",
        "A year ago: Coffee then",
        "A year ago",
        "A year ago: One year",
    ])
    #expect(plan.hellos.map(\.id) == plan.hellos.map(\.person.id))
}

@Test func aYearAgoReachesOverTheTurnOfTheYearAndFurtherBack() {
    let plan = DayPlan(people: [
        person("Eve E", history: [entry("Fireworks", on: "2025-12-31")]),
        person("Old O", history: [entry("Long lunch", on: "2022-01-02")]),
        person("Twice T", history: [entry("Newer", on: "2026-01-02"), entry("Older", on: "2025-01-02")]),
    ], today: day("2027-01-02"))
    #expect(plan.hellos.map(\.reason) == ["A year ago: Newer", "5 years ago: Long lunch", "A year ago: Fireworks"])
}

@Test func nobodyIsInTalkToAndWorthAHelloAtOnce() {
    var mei = person("Mei Tanaka", history: [entry("Lunch", on: "2026-01-10")])
    mei.birthday = Birthday(day: 10, month: 1, year: 1988)
    let plan = DayPlan(people: [mei], today: today)
    #expect(plan.waiting.map(\.person.name) == ["Mei Tanaka"])
    #expect(plan.hellos.isEmpty)
}

@Test func threeWaitingKeepsHellosFourClearsThem() {
    let silent = person("Silent Sam", history: [entry("Long ago", on: "2026-09-01")])
    let three = DayPlan(people: [
        person("One", followUp: today), person("Two", followUp: today),
        person("Three", followUp: today), silent,
    ], today: today)
    #expect(three.waiting.count == 3)
    #expect(three.hellos.map(\.reason) == ["4 months ago: Long ago"])
    let four = DayPlan(people: [
        person("One", followUp: today), person("Two", followUp: today),
        person("Three", followUp: today), person("Four", followUp: today), silent,
    ], today: today)
    #expect(four.waiting.count == 4)
    #expect(four.hellos.isEmpty)
}

@Test func theSilentTwentyRotateWithTheDay() {
    func silent(_ name: String) -> Person {
        person(name, history: [entry("Hi", on: "2026-09-01")])
    }
    let people = (1...25).map { silent("Silent \(String(format: "%02d", $0))") }
    let onTheTenth = DayPlan(people: people, today: day("2027-01-10"))
    #expect(onTheTenth.hellos.count == 20)
    #expect(onTheTenth.hellos.first?.person.name == "Silent 11") // 10 % 20 starts at the eleventh
    #expect(onTheTenth.hellos.last?.person.name == "Silent 10")
    #expect(!onTheTenth.hellos.contains { $0.person.name == "Silent 21" })
    let onTheTwentyFifth = DayPlan(people: people, today: day("2027-01-25"))
    #expect(onTheTwentyFifth.hellos.first?.person.name == "Silent 06") // 25 % 20
}

@Test func helloTextIsOneLineAndCutAtAWord() {
    let longText = Array(repeating: "word", count: 40).joined(separator: " ")
    let plan = DayPlan(people: [
        person("Newlines N", history: [entry("Line one\r\nLine two\nLine three", on: "2027-03-03")]),
        person("Long L", history: [entry(longText, on: "2027-03-03")]),
    ], today: day("2027-06-14")) // the 14th, so 14 % 2 rotates nothing
    #expect(plan.hellos.map(\.reason) == [
        "3 months ago: " + Array(repeating: "word", count: 24).joined(separator: " ") + "…",
        "3 months ago: Line one Line two Line three",
    ])
    #expect(plan.hellos[0].reason.hasPrefix("3 months ago: "))
    #expect(plan.hellos[0].reason.dropFirst("3 months ago: ".count).count == 120)
}

// MARK: New faces

/// Another new face comes first each day, so a test asks for the day on which it is the first's turn.
private func firstTurn(of count: Int) -> CalendarDay {
    today.adding(days: (count - day("2000-01-01").days(until: today) % count) % count)
}

@Test func aNewFaceHasNothingWrittenYetAndRoleAndOrganisation() {
    let plan = DayPlan(people: [
        newFace("Nia New", organisation: "Kheti Finance", role: "Founder", createdDaysAgo: 60),
        newFace("Only Role", role: "Adviser", createdDaysAgo: 50),
        newFace("Only Org", organisation: "Banco Verde", createdDaysAgo: 40),
        newFace("Neither", createdDaysAgo: 30),
    ], today: firstTurn(of: 4))
    #expect(plan.hellos.map(\.person.name) == ["Nia New", "Only Role", "Only Org", "Neither"])
    #expect(plan.hellos.map(\.text) == ["Founder, Kheti Finance", "Adviser", "Banco Verde", ""])
    #expect(plan.hellos.allSatisfy { $0.isNew && $0.when == "Nothing written yet" })
}

@Test func threePeopleOfDifferentGroupsStandTogether() {
    let plan = DayPlan(people: [
        person("Memory", group: groupA.id, history: [entry("Coffee", on: "2026-01-10")]),
        person("Silent, same group", group: groupA.id, history: [entry("Long ago", on: "2026-08-01")]),
        person("Silent, other group", group: groupB.id, history: [entry("Long ago", on: "2026-09-01")]),
        newFace("New", createdDaysAgo: 30),
    ], today: today)
    #expect(plan.hellos.map(\.person.name) == ["Memory", "Silent, other group", "New", "Silent, same group"])
}

@Test func peopleOfOneGroupStandTogetherWhenThereIsNobodyElse() {
    let plan = DayPlan(people: ["A", "B", "C"].map {
        person($0, group: groupA.id, history: [entry("Long ago", on: "2026-09-01")])
    }, today: today)
    #expect(plan.hellos.map(\.person.name).sorted() == ["A", "B", "C"])
}

@Test func thereIsOneNewFaceInThreeUntilNobodyElseIsLeft() {
    let day = firstTurn(of: 4)
    let plan = DayPlan(people: [
        person("Silent", history: [entry("Long ago", on: "2026-09-01")]),
        person("Memory 1", history: [Interaction(day: day.adding(months: -12), text: "Coffee", kind: .meal)]),
        person("Memory 2", history: [Interaction(day: day.adding(months: -12), text: "Coffee", kind: .meal)]),
        person("Memory 3", history: [Interaction(day: day.adding(months: -12), text: "Coffee", kind: .meal)]),
    ] + (1...4).map { newFace("New \($0)", createdDaysAgo: 40 - $0) }, today: day)
    #expect(plan.hellos.map(\.person.name) == [
        "Memory 1", "Silent", "New 1",
        "Memory 2", "Memory 3", "New 2",
        "New 3", "New 4",
    ])
}

@Test func everyNewFaceHasATurn() {
    let people = (1...5).map { newFace("New \($0)", createdDaysAgo: 25 - $0) }
    let firsts = (0..<5).compactMap { DayPlan(people: people, today: today.adding(days: $0)).hellos.first?.person.name }
    #expect(Set(firsts).count == 5)
}

@Test func fivePeopleAddedTodayAreSuggestedToday() {
    let people = (1...5).map { newFace("New \($0)", createdDaysAgo: 0) }
    let plan = DayPlan(people: people, today: today)
    #expect(plan.waiting.isEmpty)
    #expect(plan.hellos.count == 5)
    #expect(Set(plan.hellos.map(\.person.name)) == Set(people.map(\.name)))
    #expect(plan.hellos.allSatisfy { $0.isNew && $0.when == "Nothing written yet" })
}

@Test func anOlderNewFaceTakesThePlaceOfPeopleAddedThisWeek() {
    let plan = DayPlan(people: [
        newFace("Added today", createdDaysAgo: 0),
        newFace("Added six days ago", createdDaysAgo: 6),
        newFace("Added seven days ago", createdDaysAgo: 7),
    ], today: today)
    #expect(plan.hellos.map(\.person.name) == ["Added seven days ago"])
}

@Test func aMemoryOrSilenceStillTakesThePlaceOfSomebodyAddedToday() {
    let recent = newFace("Added today", createdDaysAgo: 0)
    let memory = DayPlan(people: [
        recent, person("Memory", history: [entry("Coffee", on: "2026-01-10")]),
    ], today: today)
    #expect(memory.hellos.map(\.person.name) == ["Memory"])
    let silence = DayPlan(people: [
        recent, person("Silence", history: [entry("Hello", on: "2026-08-01")]),
    ], today: today)
    #expect(silence.hellos.map(\.person.name) == ["Silence"])
}

@Test func quietNewcomersAndNewcomersWithAFollowUpAreNotSuggested() {
    var quiet = newFace("Quiet", createdDaysAgo: 0)
    quiet.isQuiet = true
    let plan = DayPlan(people: [
        quiet,
        newFace("Follow-up", createdDaysAgo: 0, followUp: day("2027-02-01")),
        newFace("Ordinary", createdDaysAgo: 0),
    ], today: today)
    #expect(plan.hellos.map(\.person.name) == ["Ordinary"])
}

@Test func moreThanThreeWaitingStillLeavesNoNewcomerSuggestions() {
    let people = (1...4).map { person("Waiting \($0)", followUp: today) }
        + [newFace("Added today", createdDaysAgo: 0)]
    let plan = DayPlan(people: people, today: today)
    #expect(plan.waiting.count == 4)
    #expect(plan.hellos.isEmpty)
}

@Test func aNewFaceWaitsAWeekAndNeedsAReason() {
    let plan = DayPlan(people: [
        newFace("Six days", createdDaysAgo: 6),
        newFace("Seven days", createdDaysAgo: 7),
        newFace("Has a follow-up", createdDaysAgo: 30, followUp: day("2027-02-01")),
        newFace("Birthday today", createdDaysAgo: 30, birthday: Birthday(day: 10, month: 1, year: 1990)),
        person("Deleted", deleted: later, created: today.adding(days: -30).date(hour: 12)),
    ], today: today)
    #expect(plan.hellos.map(\.person.name) == ["Seven days"])
}

@Test func nobodyAppearsTwiceAndTwentyOfEachAreEnough() {
    let groups = [groupA.id, groupB.id, groupC.id]
    let people = (0..<300).map { index in
        switch index % 3 {
        case 0: newFace("New \(index)", group: groups[index % 2], createdDaysAgo: 30)
        case 1: person("Memory \(index)", group: groups[index % 3], history: [entry("Then", on: "2026-01-10")])
        default: person("Silent \(index)", group: groups[index % 2], history: [entry("Then", on: "2026-08-01")])
        }
    }
    let hellos = DayPlan(people: people, today: today).hellos
    #expect(hellos.count == 60)
    #expect(Set(hellos.map(\.id)).count == 60)
    for start in stride(from: 0, to: 60, by: 3) {
        #expect(hellos[start..<start + 3].filter(\.isNew).count == 1)
    }
}

@Test func fiveThousandNewFacesStayQuick() {
    let people = (0..<5_000).map { newFace("New \($0)", createdDaysAgo: 30) }
    let start = ContinuousClock.now
    let plan = DayPlan(people: people, today: today)
    #expect(ContinuousClock.now - start < .seconds(1))
    #expect(plan.hellos.count == 20)
}

@Test func quietPeopleAreInNoneOfTheThreeHelloSources() {
    let plan = DayPlan(people: [
        person("Memory Q", history: [entry("Coffee", on: "2026-01-10")]),
        person("Silent Q", history: [entry("Hello", on: "2026-08-01")]),
        newFace("New Q", createdDaysAgo: 30),
    ].map { person in
        var quiet = person
        quiet.isQuiet = true
        return quiet
    } + [person("Memory M", history: [entry("Coffee", on: "2026-01-10")]),
         person("Silent S", history: [entry("Hello", on: "2026-08-01")]),
         newFace("New N", createdDaysAgo: 30)], today: today)
    #expect(plan.hellos.map(\.person.name) == ["Memory M", "Silent S", "New N"])
}

// MARK: In touch

@Test func inTouchIsTheNewestEntryFirstWithTheNextFollowUp() {
    let a = person("A A", followUp: day("2027-01-13"), history: [
        entry("First", on: "2027-01-10", created: fixed),
        entry("Newer", on: "2027-01-10", created: later),
    ])
    let b = person("B B", history: [entry("Only", on: "2027-01-10")])
    let c = person("C C", history: [entry("Yesterday", on: "2027-01-09")])
    let plan = DayPlan(people: [a, b, c], today: today)
    #expect(plan.inTouch.map(\.person.name) == ["A A", "B B"])
    #expect(plan.inTouch[0].text == "Newer")
    #expect(plan.inTouch[0].next == "Next 13 Jan")
    #expect(plan.inTouch[1].next == nil)
    #expect(plan.inTouch.map(\.id) == plan.inTouch.map(\.person.id))
    #expect(plan.summary == "You were in touch with two people today.")
}

// MARK: Summary

@Test func summaryForInTouchUsesWordsInASentence() {
    func touched(_ count: Int) -> DayPlan {
        DayPlan(people: (1...count).map {
            person("Person \($0)", history: [entry("Hello", on: today.description)])
        }, today: today)
    }
    #expect(touched(1).summary == "You were in touch with one person today.")
    #expect(touched(4).summary == "You were in touch with four people today.")
    #expect(touched(11).summary == "You were in touch with 11 people today.")
}

@Test func summaryNumbersInWordsUpToTenThenDigits() {
    func planWith(_ count: Int) -> DayPlan {
        DayPlan(people: (1...count).map { person("Person \($0)", followUp: today) }, today: today)
    }
    #expect(planWith(1).summary == "One person to talk to.")
    #expect(planWith(3).summary == "Three people to talk to.")
    #expect(planWith(10).summary == "Ten people to talk to.")
    #expect(planWith(11).summary == "11 people to talk to.")
    #expect(planWith(23).summary == "23 people to talk to.")
}

@Test func summaryForOneBirthdayAndForNone() {
    let mei = person("Mei Tanaka", birthday: Birthday(day: 10, month: 1, year: 1989), followUp: today)
    #expect(DayPlan(people: [mei], today: today).summary == "One person to talk to, and Mei Tanaka turns 38.")
    let noYear = person("Mei Tanaka", birthday: Birthday(day: 10, month: 1), followUp: today)
    #expect(DayPlan(people: [noYear], today: today).summary == "One person to talk to, and Mei Tanaka has a birthday.")
    let plain = person("Plain Pia")
    let plan = DayPlan(people: [plain], today: today)
    #expect(plan.summary == "Nobody is waiting for you today.")
    #expect(DayPlan(people: [], today: today).summary == "")
}

// MARK: Deleted people and odd names

@Test func aDeletedPersonAppearsNowhere() {
    let deleted = person("Deleted Dan", birthday: Birthday(day: 10, month: 1, year: 1990),
                         followUp: today, promised: "Something",
                         history: [entry("Today", on: "2027-01-10"), entry("Year ago", on: "2026-01-11")],
                         deleted: later)
    let plan = DayPlan(people: [deleted], today: today)
    #expect(plan.summary == "")
    #expect(plan.waiting.isEmpty)
    #expect(plan.week.count == 7)
    #expect(plan.week.allSatisfy { $0.people.isEmpty && $0.birthdays.isEmpty })
    #expect(plan.birthdays.isEmpty)
    #expect(plan.hellos.isEmpty)
    #expect(plan.inTouch.isEmpty)
}

@Test func namesWithEmojiAndEmptyNamesDoNotCrash() {
    let plan = DayPlan(people: [
        person("🎉 Party", followUp: today),
        person("", followUp: day("2027-01-09")),
        person("مريم", birthday: Birthday(day: 10, month: 1, year: 1990)),
    ], today: today)
    #expect(plan.waiting.map(\.person.name) == ["", "🎉 Party", "مريم"])
    #expect(plan.summary == "Three people to talk to, and مريم turns 37.")
}

// MARK: Quick with a large library

@Test func fiveThousandPeopleWithFortyEntriesEachStayQuick() {
    var people: [Person] = []
    for index in 0..<5_000 {
        var history: [Interaction] = []
        for j in 0..<40 {
            history.append(Interaction(
                // A step of 25 days keeps every entry clear of the three days around an anniversary.
                day: today.adding(days: -(400 + j * 25)), text: "Note \(j)", kind: .note, created: fixed))
        }
        let followUp: CalendarDay? = index < 3 ? (index == 0 ? today.adding(days: -3) : today) : nil
        let birthday = index % 10 == 0 ? Birthday(day: 20, month: 1, year: 1990) : nil
        people.append(person(
            "Person \(index)", birthday: birthday, followUp: followUp,
            promised: index % 7 == 0 ? "Something" : "", history: history))
    }
    let start = ContinuousClock.now
    let plan = DayPlan(people: people, today: today)
    #expect(ContinuousClock.now - start < .seconds(5))
    #expect(plan.waiting.count == 3)
    #expect(plan.week[0].people.count == 3)
    #expect(plan.birthdays.count == 500)
    #expect(plan.hellos.count == 20)
    #expect(plan.inTouch.isEmpty)
}

@Test func anExpectedBabyIsNoBirthdayOnToday() {
    let today = CalendarDay("2027-01-05")!
    let amina = Person(name: "Amina Okello", family: [
        FamilyMember(relation: .child, name: "Expected", birthday: Birthday(day: 9, month: 1, year: 2027)),
        FamilyMember(relation: .child, name: "Leo", birthday: Birthday(day: 9, month: 1, year: 2025)),
    ])
    let plan = DayPlan(people: [amina], today: today)
    #expect(plan.birthdays.map(\.text) == ["Leo turns 2"])
    #expect(plan.week.flatMap(\.birthdays).map(\.name) == ["Leo"])
    // On the day of birth itself nobody turns anything yet.
    #expect(DayPlan(people: [amina], today: CalendarDay("2027-01-09")!).waiting.map(\.birthday) == ["Leo turns 2 today"])
}
