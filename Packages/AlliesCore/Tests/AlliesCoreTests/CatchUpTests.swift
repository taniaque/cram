import Foundation
import Testing
@testable import AlliesCore

// Wednesday 6 January 2027, so the two weeks on offer without Saturday and Sunday are
// 6, 7, 8, 11, 12, 13, 14, 15, 18, 19 January.
private let today = CalendarDay("2027-01-06")!
private let now = Date(timeIntervalSince1970: 1_790_000_000)
private let later = now.addingTimeInterval(60)

private func weekend(_ day: CalendarDay) -> Bool { day.weekday == 1 || day.weekday == 7 }

private func person(
    _ id: UUID = UUID(), name: String = "Amina Okello",
    followUp: CalendarDay? = nil, deleted: Date? = nil
) -> Person {
    Person(id: id, name: name, followUp: followUp, created: now, modified: now, deleted: deleted)
}

/// Twelve people whose days have passed, the longest waiting first, named so the order is easy to read.
private func passedPeople(_ count: Int) -> [Person] {
    (1...count).map { index in
        person(name: "Person \(index)", followUp: today.adding(days: -index))
    }
}

private func counts(of days: [Person.ID: CalendarDay]) -> [CalendarDay: Int] {
    days.reduce(into: [:]) { counts, entry in counts[entry.value, default: 0] += 1 }
}

@Test func nobodyLateMeansNoDays() {
    let people = [
        person(name: "Due today", followUp: today),
        person(name: "Due later", followUp: today.adding(days: 5)),
        person(name: "No date", followUp: nil),
    ]
    #expect(CatchUp.days(for: people, today: today, isWeekend: weekend).isEmpty)
}

@Test func oneLatePersonGetsToday() {
    let passed = person(followUp: today.adding(days: -10))
    let days = CatchUp.days(for: [passed], today: today, isWeekend: weekend)
    #expect(days == [passed.id: today])
}

@Test func twelveLatePeopleFillTheTenWeekdaysThenStartAgain() {
    let people = passedPeople(12)
    let days = CatchUp.days(for: people, today: today, isWeekend: weekend)
    #expect(days.count == 12)
    let byWaiting = people.sorted { $0.followUp! < $1.followUp! }
    let offered: [CalendarDay] = (0..<14).map { today.adding(days: $0) }.filter { !weekend($0) }
    // The ten longest waiting take the ten offered days in order.
    for (person, day) in zip(byWaiting.prefix(10), offered) {
        #expect(days[person.id] == day)
    }
    // The eleventh and twelfth find every day taken once and take the earliest two again.
    #expect(days[byWaiting[10].id] == offered[0])
    #expect(days[byWaiting[11].id] == offered[1])
    #expect(counts(of: days).values.allSatisfy { $0 == 1 || $0 == 2 })
    // The same answer every time.
    #expect(CatchUp.days(for: people, today: today, isWeekend: weekend) == days)
}

@Test func twoHundredLatePeopleShareTheTenWeekdaysEvenly() {
    let people = passedPeople(200)
    let days = CatchUp.days(for: people, today: today, isWeekend: weekend)
    #expect(days.count == 200)
    let offered: [CalendarDay] = (0..<14).map { today.adding(days: $0) }.filter { !weekend($0) }
    for day in offered {
        #expect(counts(of: days)[day] == 20)
    }
}

@Test func daysThatAreAlreadyFullAreSkipped() {
    let full = (1...10).map { _ in person(name: "Due today \(UUID().uuidString)", followUp: today) }
    let passed = passedPeople(3)
    let days = CatchUp.days(for: full + passed, today: today, isWeekend: weekend)
    let byWaiting = passed.sorted { $0.followUp! < $1.followUp! }
    // Today is already full, so the three whose days passed start on the next days.
    #expect(days[byWaiting[0].id] == today.adding(days: 1))
    #expect(days[byWaiting[1].id] == today.adding(days: 2))
    #expect(days[byWaiting[2].id] == today.adding(days: 5))
}

@Test func todayOnASaturdayIsNotOnOffer() {
    let saturday = CalendarDay("2027-01-09")!
    let passed = person(followUp: saturday.adding(days: -3))
    let days = CatchUp.days(for: [passed], today: saturday, isWeekend: weekend)
    #expect(days == [passed.id: CalendarDay("2027-01-11")!])
}

@Test func aWeekWithItsWeekendOnFridayAndSaturday() {
    let fridayAndSaturday = { (day: CalendarDay) in day.weekday == 6 || day.weekday == 7 }
    let people = passedPeople(3)
    let days = CatchUp.days(for: people, today: today, isWeekend: fridayAndSaturday)
    let byWaiting = people.sorted { $0.followUp! < $1.followUp! }
    #expect(days[byWaiting[0].id] == today)
    #expect(days[byWaiting[1].id] == today.adding(days: 1))
    #expect(days[byWaiting[2].id] == today.adding(days: 4))
}

@Test func whenEveryDayIsWeekendAllFourteenDaysAreOnOffer() {
    let people = passedPeople(15)
    let days = CatchUp.days(for: people, today: today, isWeekend: { _ in true })
    #expect(days.count == 15)
    #expect(days.values.contains(today))
    let all = (0..<14).map { today.adding(days: $0) }
    for day in all.dropFirst() { #expect(counts(of: days)[day] == 1) }
    #expect(counts(of: days)[today] == 2)
}

@Test func twoWithTheSameNameAreOrderedById() {
    let first = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    let second = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    let sameDay = today.adding(days: -4)
    let people = [
        person(second, name: "Robin Adeyemi", followUp: sameDay),
        person(first, name: "Robin Adeyemi", followUp: sameDay),
    ]
    let days = CatchUp.days(for: people, today: today, isWeekend: weekend)
    #expect(days[first] == today)
    #expect(days[second] == today.adding(days: 1))
}

@Test func twoLateSinceTheSameDayAreTakenByName() {
    let sameDay = today.adding(days: -4)
    let zoe = person(name: "Zoe Adeyemi", followUp: sameDay)
    let amina = person(name: "Amina Okello", followUp: sameDay)
    let days = CatchUp.days(for: [zoe, amina], today: today, isWeekend: weekend)
    #expect(days[amina.id] == today)
    #expect(days[zoe.id] == today.adding(days: 1))
}

@Test func deletedPeopleGetNoDayAndAreNotCounted() {
    let passed = person(name: "Late", followUp: today.adding(days: -2))
    let deleted = person(name: "Deleted", followUp: today.adding(days: -9), deleted: now)
    let days = CatchUp.days(for: [passed, deleted], today: today, isWeekend: weekend)
    #expect(days == [passed.id: today])
}

@Test func setFollowUpsChangesOnlyTheFollowUp() {
    var original = person(followUp: today.adding(days: -2))
    original.role = "Director"
    original.organisation = "Baobab"
    original.emails = ["amina@example.com"]
    original.caresAbout = "Trees"
    original.record(Interaction(day: today.adding(days: -30), text: "Lunch", kind: .meal, created: now))
    var library = Library(people: [original])
    _ = library.takeChanges()
    let newDay = today.adding(days: 3)
    library.setFollowUps([original.id: newDay], now: later)
    let updated = library.person(original.id)
    #expect(updated?.followUp == newDay)
    #expect(updated?.name == original.name)
    #expect(updated?.role == original.role)
    #expect(updated?.organisation == original.organisation)
    #expect(updated?.emails == original.emails)
    #expect(updated?.caresAbout == original.caresAbout)
    #expect(updated?.history == original.history)
    #expect(updated?.modified == later)
}

@Test func setFollowUpsIgnoresUnknownAndDeletedIds() {
    let kept = person(name: "Kept", followUp: today.adding(days: -2))
    let deleted = person(name: "Deleted", followUp: today.adding(days: -5), deleted: now)
    var library = Library(people: [kept, deleted])
    _ = library.takeChanges()
    library.setFollowUps(
        [kept.id: today, deleted.id: today, UUID(): today],
        now: later
    )
    #expect(library.person(kept.id)?.followUp == today)
    // A deleted record keeps only its dates, so its follow-up is already gone.
    #expect(library.allPeople.first { $0.id == deleted.id }?.followUp == nil)
    #expect(library.allPeople.first { $0.id == deleted.id }?.deleted == now)
    #expect(library.takeChanges().people.map(\.id) == [kept.id])
}

@Test func oneChangeBringsEveryOldDateBack() {
    let people = passedPeople(6)
    var library = Library(people: people)
    _ = library.takeChanges()
    let before = library
    let oldFollowUps = Dictionary(uniqueKeysWithValues: library.people.map { ($0.id, $0.followUp) })
    let days = CatchUp.days(for: library.people, today: today, isWeekend: weekend)
    library.setFollowUps(days, now: now)
    #expect(library.people.allSatisfy { $0.followUp != oldFollowUps[$0.id] })
    // The undo of the whole spread, as the change record does it.
    library.change(to: before, now: later)
    #expect(library.people.allSatisfy { $0.followUp == oldFollowUps[$0.id] })
}

@Test func theNoticeCountsOneAndMany() {
    #expect(Change.spreadLatePeople.actionName == "Spread out people waiting")
    #expect(Change.spreadLatePeople.notice(today: today, spread: 1) == "1 person has a new day")
    #expect(Change.spreadLatePeople.notice(today: today, spread: 12) == "12 people have a new day")
}
