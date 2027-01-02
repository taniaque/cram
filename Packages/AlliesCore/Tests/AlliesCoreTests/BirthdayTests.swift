import Foundation
import Testing
@testable import AlliesCore

private func day(_ text: String) -> CalendarDay { CalendarDay(text)! }

private let fixed = Date(timeIntervalSince1970: 1_790_000_000)
private let later = Date(timeIntervalSince1970: 1_791_000_000)

private func person(
    _ name: String, birthday: Birthday? = nil, family: [FamilyMember] = [],
    role: String = "", organisation: String = "", followUp: CalendarDay? = nil,
    history: [Interaction] = [], deleted: Date? = nil
) -> Person {
    Person(
        name: name, role: role, organisation: organisation, linkedIn: "",
        birthday: birthday, followUp: followUp, family: family, history: history,
        created: fixed, deleted: deleted
    )
}

private func member(
    _ relation: FamilyRelation, _ name: String, personID: Person.ID? = nil,
    birthday: Birthday? = nil
) -> FamilyMember {
    FamilyMember(relation: relation, personID: personID, name: name, birthday: birthday)
}

// MARK: The line on a person's page

@Test func lineOnTheDayItself() {
    let born = Birthday(day: 9, month: 1, year: 1986)!
    #expect(Birthdays.line(born, today: day("2027-01-09")) == "Today, turns 41")
    #expect(Birthdays.line(Birthday(day: 9, month: 1)!, today: day("2027-01-09")) == "Today")
}

@Test func lineTomorrow() {
    let born = Birthday(day: 9, month: 1, year: 1986)!
    #expect(Birthdays.line(born, today: day("2027-01-08")) == "Tomorrow, turns 41")
    #expect(Birthdays.line(Birthday(day: 9, month: 1)!, today: day("2027-01-08")) == "Tomorrow")
}

@Test func lineThirtyAndThirtyOneDaysAhead() {
    let born = Birthday(day: 9, month: 1, year: 1986)!
    // 30 days ahead still names the weekday.
    #expect(Birthdays.line(born, today: day("2026-12-10")) == "Saturday 9 January, turns 41")
    // 31 days ahead is far away: the date as written, with the age now.
    #expect(Birthdays.line(born, today: day("2026-12-09")) == "9 January, 40 years old")
    #expect(Birthdays.line(Birthday(day: 9, month: 1)!, today: day("2026-12-09")) == "9 January")
}

@Test func lineAcrossTheTurnOfTheYear() {
    let born = Birthday(day: 2, month: 1, year: 2000)!
    #expect(Birthdays.line(born, today: day("2026-12-30")) == "Saturday 2 January, turns 27")
    #expect(Birthdays.line(Birthday(day: 2, month: 1)!, today: day("2026-12-30")) == "Saturday 2 January")
    #expect(Birthdays.line(born, today: day("2027-01-02")) == "Today, turns 27")
}

@Test func lineForTwentyNinthOfFebruary() {
    let leap = Birthday(day: 29, month: 2, year: 2000)!
    // Far away in a normal year the date is written as it is.
    #expect(Birthdays.line(leap, today: day("2027-01-06")) == "29 February, 26 years old")
    // Close in a normal year it falls on 28 February.
    #expect(Birthdays.line(leap, today: day("2027-02-27")) == "Tomorrow, turns 27")
    #expect(Birthdays.line(leap, today: day("2027-02-28")) == "Today, turns 27")
    #expect(Birthdays.line(leap, today: day("2027-02-20")) == "Sunday 28 February, turns 27")
    // Close in a leap year it stays 29 February.
    #expect(Birthdays.line(leap, today: day("2028-02-20")) == "Tuesday 29 February, turns 28")
    #expect(Birthdays.line(leap, today: day("2028-02-29")) == "Today, turns 28")
    let expected = Birthday(day: 29, month: 2, year: 2028)!
    #expect(Birthdays.line(expected, today: day("2027-01-06")) == "29 February")
}

@Test func lineWithoutAYear() {
    let noYear = Birthday(day: 3, month: 11)!
    #expect(Birthdays.line(noYear, today: day("2027-01-06")) == "3 November")
    #expect(Birthdays.line(noYear, today: day("2027-10-10")) == "Wednesday 3 November")
    #expect(Birthdays.line(noYear, today: day("2027-11-02")) == "Tomorrow")
    #expect(Birthdays.line(noYear, today: day("2027-11-03")) == "Today")
}

// MARK: The words in a row of the list

@Test func todayWordsForAContact() {
    let amina = person("Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986))
    let entry = BirthdayEntry(person: amina, member: nil, name: amina.name, birthday: amina.birthday!)
    #expect(Birthdays.today(entry, today: day("2027-01-09")) == "Turns 41 today")
    let noYear = person("Mei Chen", birthday: Birthday(day: 9, month: 1))
    let other = BirthdayEntry(person: noYear, member: nil, name: noYear.name, birthday: noYear.birthday!)
    #expect(Birthdays.today(other, today: day("2027-01-09")) == "Birthday today")
}

@Test func todayWordsForAMember() {
    let amina = person("Amina Okello", family: [member(.child, "Leo", birthday: Birthday(day: 9, month: 1, year: 2025))])
    let leo = BirthdayEntry(person: amina, member: amina.family[0], name: "Leo", birthday: amina.family[0].birthday!)
    #expect(Birthdays.today(leo, today: day("2027-01-09")) == "Leo turns 2 today")
    let james = person("James", family: [member(.child, "Bo", birthday: Birthday(day: 9, month: 1))])
    let bo = BirthdayEntry(person: james, member: james.family[0], name: "Bo", birthday: james.family[0].birthday!)
    #expect(Birthdays.today(bo, today: day("2027-01-09")) == "Bo's birthday")
    let sis = person("Sana", family: [member(.sibling, "James", birthday: Birthday(day: 9, month: 1))])
    let jamesEntry = BirthdayEntry(person: sis, member: sis.family[0], name: "James", birthday: sis.family[0].birthday!)
    #expect(Birthdays.today(jamesEntry, today: day("2027-01-09")) == "James' birthday")
}

// MARK: All birthdays in the network

@Test func allListsContactsAndMembersWhoAreNoContact() {
    let amina = person("Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986), family: [
        member(.child, "Leo", birthday: Birthday(day: 9, month: 1, year: 2025)),
        member(.partner, "Jonas Lindqvist", personID: UUID()),
    ])
    let jonas = person("Jonas Lindqvist", birthday: Birthday(day: 3, month: 11, year: 1980))
    let deleted = person("Deleted Dan", birthday: Birthday(day: 1, month: 5), deleted: later)
    let entries = Birthdays.all([amina, jonas, deleted])
    #expect(entries.map(\.name) == ["Amina Okello", "Jonas Lindqvist", "Leo"])
    #expect(entries.allSatisfy { $0.person.deleted == nil })
    let leo = entries.first { $0.name == "Leo" }!
    #expect(leo.member?.relation == .child)
    #expect(leo.person.name == "Amina Okello")
    #expect(entries.first { $0.name == "Amina Okello" }?.member == nil)
}

@Test func allKeepsTheStoredBirthdayOfAMemberWhoseContactIsGone() {
    let amina = person("Amina Okello")
    let goneID = UUID()
    let withLink = person("Jonas Lindqvist", family: [
        member(.child, "Leo", personID: goneID, birthday: Birthday(day: 9, month: 1, year: 2025)),
    ])
    let deleted = person("Deleted", deleted: later)
    let withDeleted = person("Carla Diaz", family: [
        member(.child, "Maya", personID: deleted.id, birthday: Birthday(day: 1, month: 6, year: 2020)),
    ])
    let entries = Birthdays.all([amina, withLink, withDeleted, deleted])
    #expect(entries.map(\.name).sorted() == ["Leo", "Maya"])
}

@Test func allLeavesOutAMemberWhoIsALivingContact() {
    let amina = person("Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986))
    let jonas = person("Jonas Lindqvist", family: [
        member(.partner, "Amina Okello", personID: amina.id, birthday: Birthday(day: 1, month: 1, year: 1980)),
    ])
    let entries = Birthdays.all([amina, jonas])
    #expect(entries.count == 1)
    #expect(entries[0].name == "Amina Okello")
    #expect(entries[0].member == nil)
}

@Test func allCountsTwinsAsTwo() {
    let amina = person("Amina Okello", family: [
        member(.child, "Ana", birthday: Birthday(day: 10, month: 5, year: 2024)),
        member(.child, "Bo", birthday: Birthday(day: 10, month: 5, year: 2024)),
    ])
    #expect(Birthdays.all([amina]).map(\.name) == ["Ana", "Bo"])
}

@Test func allCountsABabyOnBothPartnersPagesOnce() {
    let amina = person("Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000002")!),
        member(.child, "Leo", birthday: Birthday(day: 9, month: 1, year: 2025)),
    ])
    let jonas = person("Jonas Lindqvist", family: [
        member(.partner, "Amina Okello", personID: amina.id),
        member(.child, "leo", birthday: Birthday(day: 9, month: 1, year: 2025)),
    ])
    let entries = Birthdays.all([amina, jonas])
    let leos = entries.filter { Text.folded($0.name) == "leo" }
    #expect(leos.count == 1)
    // The person whose name sorts first, whichever page is read first.
    #expect(leos[0].person.name == "Amina Okello")
    let other = Birthdays.all([jonas, amina]).filter { Text.folded($0.name) == "leo" }
    #expect(other.map(\.person.name) == ["Amina Okello"])
}

@Test func allMergesABabyWhoseYearIsKnownOnOnlyOnePartnersPage() throws {
    let withYear = try #require(Birthday(day: 9, month: 1, year: 2025))
    let withoutYear = try #require(Birthday(day: 9, month: 1))
    let amina = person("Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000002")!),
        member(.child, "Leo", birthday: withoutYear),
    ])
    let jonas = person("Jonas Lindqvist", family: [
        member(.partner, "Amina Okello", personID: amina.id),
        member(.child, "leo", birthday: withYear),
    ])
    let entries = Birthdays.all([amina, jonas]).filter { Text.folded($0.name) == "leo" }
    #expect(entries.count == 1)
    #expect(entries[0].birthday == withYear)
}

@Test func allNeverMergesTwoMembersWithoutAName() throws {
    let birthday = try #require(Birthday(day: 9, month: 1, year: 2025))
    let amina = person("Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000002")!),
        member(.child, "", birthday: birthday),
    ])
    let jonas = person("Jonas Lindqvist", family: [
        member(.partner, "Amina Okello", personID: amina.id),
        member(.child, "", birthday: birthday),
    ])
    #expect(Birthdays.all([amina, jonas]).filter { $0.name.isEmpty }.count == 2)
}

@Test func allCountsAMemberWhoseLivingContactHasNoBirthdayOfTheirOwn() throws {
    let stored = try #require(Birthday(day: 9, month: 1, year: 2025))
    let leo = person("Leo Example")
    let amina = person("Amina Okello", family: [
        member(.child, "Leo", personID: leo.id, birthday: stored),
    ])
    let entries = Birthdays.all([amina, leo])
    #expect(entries.map(\.name) == ["Leo"])
    #expect(entries[0].member?.personID == leo.id)
    #expect(entries[0].birthday == stored)
}

@Test func allCountsOnlyTheContactsOwnBirthdayWhenTheContactHasOne() throws {
    let stored = try #require(Birthday(day: 9, month: 1, year: 2025))
    let contactBirthday = try #require(Birthday(day: 3, month: 11, year: 1980))
    let leo = person("Leo Example", birthday: contactBirthday)
    let amina = person("Amina Okello", family: [
        member(.child, "Leo", personID: leo.id, birthday: stored),
    ])
    let entries = Birthdays.all([amina, leo])
    #expect(entries.count == 1)
    #expect(entries[0].name == "Leo Example")
    #expect(entries[0].member == nil)
    #expect(entries[0].birthday == contactBirthday)
}

@Test func allCountsATwoPagesStoredBirthdayForOneLinkedContactOnce() throws {
    let stored = try #require(Birthday(day: 9, month: 1, year: 2025))
    let leo = person("Leo Example")
    let jonasID = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000002")!
    let amina = person("Amina Okello", family: [
        member(.partner, "Jonas Lindqvist", personID: jonasID),
        member(.child, "Leo", personID: leo.id, birthday: stored),
    ])
    let jonas = person("Jonas Lindqvist", family: [
        member(.partner, "Amina Okello", personID: amina.id),
        member(.child, "Leo", personID: leo.id, birthday: stored),
    ])
    let entries = Birthdays.all([amina, jonas, leo]).filter { $0.name == "Leo" }
    #expect(entries.count == 1)
    #expect(entries[0].member?.personID == leo.id)
    #expect(entries[0].birthday == stored)
}

// MARK: The reminder plan

@Test func aBirthdayGetsOneNotificationOnItsDay() {
    let amina = person("Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986),
                       role: "Director", organisation: "Baobab")
    let reminders = ReminderPlanner.plan([amina], today: day("2027-01-06"), currentHour: 8)
    #expect(reminders.count == 1)
    #expect(reminders[0].id == "birthday-2027-01-09")
    #expect(reminders[0].day == day("2027-01-09"))
    #expect(reminders[0].hour == 9)
    #expect(reminders[0].title == "Amina Okello turns 41 today")
    #expect(reminders[0].body == "Director, Baobab.")
    #expect(reminders[0].people == [amina.id])
}

@Test func aBirthdayWithoutAYearSaysSo() {
    let mei = person("Mei Chen", birthday: Birthday(day: 9, month: 1))
    let reminder = ReminderPlanner.plan([mei], today: day("2027-01-06"), currentHour: 8)[0]
    #expect(reminder.title == "Mei Chen has a birthday today")
}

@Test func aMembersBirthdayNamesTheRelationInTheBody() {
    let amina = person("Amina Okello", family: [member(.child, "Leo", birthday: Birthday(day: 9, month: 1, year: 2025))])
    let reminder = ReminderPlanner.plan([amina], today: day("2027-01-06"), currentHour: 8)[0]
    #expect(reminder.title == "Leo turns 2 today")
    #expect(reminder.body == "Amina Okello's child.")
    #expect(reminder.people == [amina.id])

    let james = person("James", family: [member(.child, "Bo", birthday: Birthday(day: 9, month: 1, year: 2025))])
    let jamesReminder = ReminderPlanner.plan([james], today: day("2027-01-06"), currentHour: 8)[0]
    #expect(jamesReminder.body == "James' child.")

    let sana = person("Sana", family: [member(.sibling, "James", birthday: Birthday(day: 9, month: 1, year: 2025))])
    let siblingReminder = ReminderPlanner.plan([sana], today: day("2027-01-06"), currentHour: 8)[0]
    #expect(siblingReminder.body == "Sana's brother or sister.")
}

@Test func todayCountsOnlyBeforeTheHourForBirthdaysToo() {
    let amina = person("Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986))
    #expect(ReminderPlanner.plan([amina], today: day("2027-01-09"), currentHour: 8).count == 1)
    #expect(ReminderPlanner.plan([amina], today: day("2027-01-09"), currentHour: 9).isEmpty)
    #expect(ReminderPlanner.plan([amina], today: day("2027-01-09"), currentHour: 21).isEmpty)
    // Only the next birthday is planned, not the one after.
    let reminders = ReminderPlanner.plan([amina], today: day("2027-01-10"), currentHour: 8)
    #expect(reminders.map(\.id) == ["birthday-2028-01-09"])
}

@Test func oneDayOneBirthdayNotificationAndTheFollowUpFirst() {
    let amina = person("Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986),
                       followUp: day("2027-01-09"))
    let jonas = person("Jonas Lindqvist", followUp: day("2027-01-09"))
    let reminders = ReminderPlanner.plan([amina, jonas], today: day("2027-01-06"), currentHour: 8)
    #expect(reminders.map(\.id) == ["followup-2027-01-09", "birthday-2027-01-09"])
    #expect(reminders[0].people == [amina.id, jonas.id])
    #expect(reminders[1].people == [amina.id])
}

@Test func twoAndMoreBirthdaysShareOneNotification() {
    let amina = person("Amina Okello", family: [member(.child, "Leo", birthday: Birthday(day: 9, month: 1, year: 2025))])
    let mei = person("Mei Chen", birthday: Birthday(day: 9, month: 1, year: 1990))
    let two = ReminderPlanner.plan([amina, mei], today: day("2027-01-06"), currentHour: 8)
    #expect(two.count == 1)
    #expect(two[0].title == "Leo and Mei have birthdays today")
    #expect(two[0].body == "Leo, Mei Chen")
    #expect(two[0].people == [amina.id, mei.id])

    let jonas = person("Jonas Lindqvist", birthday: Birthday(day: 9, month: 1, year: 1980))
    let piet = person("Pieter de Vries", birthday: Birthday(day: 9, month: 1, year: 1970))
    let more = ReminderPlanner.plan([amina, mei, jonas, piet], today: day("2027-01-06"), currentHour: 8)
    #expect(more[0].title == "Jonas, Leo and 2 others have birthdays today")
    #expect(more[0].body == "Jonas Lindqvist, Leo, Mei Chen, Pieter de Vries")
    let oneOther = ReminderPlanner.plan([amina, mei, jonas], today: day("2027-01-06"), currentHour: 8)
    #expect(oneOther[0].title == "Jonas, Leo and 1 other have birthdays today")
}

@Test func theLimitCountsBothKindsTogether() {
    let amina = person("Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986))
    let jonas = person("Jonas Lindqvist", followUp: day("2027-01-10"))
    let mei = person("Mei Chen", followUp: day("2027-01-11"))
    let reminders = ReminderPlanner.plan([amina, jonas, mei], today: day("2027-01-06"), currentHour: 8, limit: 2)
    #expect(reminders.map(\.id) == ["birthday-2027-01-09", "followup-2027-01-10"])
}

@Test func aLinkedContactWithABirthdayGetsOneReminderNotTwo() {
    let amina = person("Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986))
    let jonas = person("Jonas Lindqvist", family: [
        member(.partner, "Amina Okello", personID: amina.id, birthday: Birthday(day: 1, month: 1, year: 1980)),
    ])
    let reminders = ReminderPlanner.plan([amina, jonas], today: day("2027-01-06"), currentHour: 8)
    #expect(reminders.map(\.id) == ["birthday-2027-01-09"])
    #expect(reminders[0].people == [amina.id])
    #expect(reminders[0].title == "Amina Okello turns 41 today")
}

@Test func theLateSentenceStaysWithTheFirstFollowUpNeverWithABirthday() {
    let passed = person("Late Lina", followUp: day("2027-01-05"))
    let amina = person("Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986))
    let soon = person("Soon Mei", followUp: day("2027-01-10"))
    let reminders = ReminderPlanner.plan([passed, amina, soon], today: day("2027-01-09"), currentHour: 8)
    #expect(reminders.map(\.id) == ["birthday-2027-01-09", "followup-2027-01-10"])
    #expect(reminders[0].body == "")
    #expect(reminders[1].body == "1 other is still waiting.")
}

@Test func anExpectedBabyAndTheDayOfBirthItselfGetNoReminder() {
    let amina = person("Amina Okello", family: [
        member(.child, "Expected", birthday: Birthday(day: 9, month: 3, year: 2027)),
        member(.child, "BornToday", birthday: Birthday(day: 9, month: 1, year: 2027)),
        member(.child, "Leo", birthday: Birthday(day: 9, month: 1, year: 2025)),
    ])
    let reminders = ReminderPlanner.plan([amina], today: day("2027-01-09"), currentHour: 8)
    #expect(reminders.map(\.title) == ["Leo turns 2 today"])
    // The day before the expected birth nothing either.
    let expecting = person("Wait Wai", family: [member(.child, "Expected", birthday: Birthday(day: 9, month: 3, year: 2027))])
    let before = ReminderPlanner.plan([expecting], today: day("2027-03-08"), currentHour: 8)
    #expect(!before.contains { $0.id == "birthday-2027-03-09" })
}

@Test func oddNamesInBirthdaysDoNotCrash() {
    let weird = person("🙂🙃", birthday: Birthday(day: 9, month: 1, year: 1986))
    let empty = person("", family: [member(.child, "و" + String(repeating: "و", count: 500), birthday: Birthday(day: 9, month: 1))])
    let reminders = ReminderPlanner.plan([weird, empty], today: day("2027-01-06"), currentHour: 8)
    #expect(reminders.count == 1)
    #expect(reminders[0].people.count == 2)
}

// MARK: Opening and removing delivered notifications

@Test func birthdayIdsParseAndOpenToTheRightPage() {
    #expect(ReminderPlanner.day(named: "birthday-2027-01-09") == day("2027-01-09"))
    #expect(ReminderPlanner.day(named: "birthday-2027-02-30") == nil)
    #expect(ReminderPlanner.day(named: "birthday-") == nil)
    #expect(ReminderPlanner.day(named: "Birthday-2027-01-09") == nil)

    let amina = person("Amina Okello", family: [member(.child, "Leo", birthday: Birthday(day: 9, month: 1, year: 2025))])
    let reminders = ReminderPlanner.plan([amina], today: day("2027-01-06"), currentHour: 8)
    #expect(ReminderPlanner.day(named: reminders[0].id) == reminders[0].day)
    #expect(ReminderPlanner.person(toShowFor: reminders[0].id, in: [amina]) == amina.id)
    #expect(ReminderPlanner.person(toShowFor: "birthday-2027-01-10", in: [amina]) == nil)
}

@Test func aDeliveredBirthdayNotificationStaysWhileItStillReadsTheSame() {
    let amina = person("Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986))
    let reminder = ReminderPlanner.plan([amina], today: day("2027-01-06"), currentHour: 8)[0]
    let delivered = DeliveredReminder(id: reminder.id, title: reminder.title, body: reminder.body)
    #expect(ReminderPlanner.deliveredToRemove([delivered], people: [amina], today: day("2027-01-06"), enabled: true).isEmpty)
}

@Test func aDeliveredBirthdayNotificationGoesWhenCorrectedOrDeleted() {
    let amina = person("Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986))
    let reminder = ReminderPlanner.plan([amina], today: day("2027-01-06"), currentHour: 8)[0]
    let delivered = DeliveredReminder(id: reminder.id, title: reminder.title, body: reminder.body)
    let corrected = person("Amina Okello", birthday: Birthday(day: 10, month: 1, year: 1986))
    #expect(ReminderPlanner.deliveredToRemove([delivered], people: [corrected], today: day("2027-01-06"), enabled: true) == [reminder.id])
    let deleted = person("Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986), deleted: later)
    #expect(ReminderPlanner.deliveredToRemove([delivered], people: [deleted], today: day("2027-01-06"), enabled: true) == [reminder.id])
    #expect(ReminderPlanner.deliveredToRemove([delivered], people: [amina], today: day("2027-01-06"), enabled: false) == [reminder.id])
}

// MARK: Whether there is anything to remember

@Test func hasSomethingToRememberStopsAtTheFirst() {
    #expect(!ReminderPlanner.hasSomethingToRemember([]))
    #expect(ReminderPlanner.hasSomethingToRemember([person("Amina Okello", followUp: day("2027-01-13"))]))
    #expect(ReminderPlanner.hasSomethingToRemember([person("Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986))]))
    #expect(ReminderPlanner.hasSomethingToRemember([person("Amina Okello", family: [member(.child, "Leo", birthday: Birthday(day: 9, month: 1, year: 2025))])]))
    #expect(!ReminderPlanner.hasSomethingToRemember([person("Amina Okello")]))
    #expect(!ReminderPlanner.hasSomethingToRemember([person("Deleted Dan", birthday: Birthday(day: 9, month: 1, year: 1986), deleted: later)]))
}

// MARK: The linked contact's birthday on both sides of the link

@Test func aLinkedContactShowsTheirOwnBirthdayOnBothSides() {
    let jonas = person("Jonas Lindqvist", birthday: Birthday(day: 3, month: 11, year: 1980))
    let amina = person("Amina Okello", birthday: Birthday(day: 5, month: 5, year: 1990), family: [
        member(.partner, "Jonas Lindqvist", personID: jonas.id),
    ])
    var jonasWithLink = jonas
    jonasWithLink.family = [
        member(.partner, "Amina Okello", personID: amina.id, birthday: Birthday(day: 1, month: 1, year: 1970)),
    ]
    let index = FamilyIndex(people: [amina, jonasWithLink])
    // Each side of the link shows the other contact's own birthday, not the stored one.
    let jonasPartner = index.entries(for: jonas.id).first { $0.relation == .partner }!
    #expect(jonasPartner.member.birthday == Birthday(day: 5, month: 5, year: 1990))
    let aminasPartner = index.entries(for: amina.id).first { $0.relation == .partner }!
    #expect(aminasPartner.member.birthday == Birthday(day: 3, month: 11, year: 1980))

    // A contact without a birthday shows nil on both sides.
    let nora = person("Nora No")
    let plain = person("Plain Pia", family: [member(.partner, "Nora No", personID: nora.id)])
    let index2 = FamilyIndex(people: [plain, nora])
    #expect(index2.entries(for: plain.id).first?.member.birthday == nil)
    #expect(index2.entries(for: nora.id).first?.member.birthday == nil)
}

// MARK: Import

@Test func aNewPersonFromAnImportGetsTheBirthday() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let candidate = ImportCandidate(name: "Amina Okello", birthday: Birthday(day: 9, month: 1, year: 1986))
    let plan = ImportPlan(candidates: [candidate], existing: [])
    let saved = plan.apply([:], existing: [], now: now)
    #expect(saved[0].birthday == candidate.birthday)
}

@Test func aMergeFillsTheBirthdayOnlyWhereThereIsNone() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let created = Date(timeIntervalSince1970: 1_700_000_000)
    let original = Person(name: "Amina Okello", emails: ["amina@example.com"], created: created)
    let candidate = ImportCandidate(name: "Amina Okello", emails: ["AMINA@example.com"], birthday: Birthday(day: 9, month: 1, year: 1986))
    let plan = ImportPlan(candidates: [candidate], existing: [original])
    // A birthday alone counts as a change.
    guard case .same(let id) = plan.items[0].outcome else { Issue.record("Expected a certain match"); return }
    #expect(id == original.id)
    let saved = plan.apply([:], existing: [original], now: now)
    #expect(saved[0].birthday == candidate.birthday)
    #expect(saved[0].modified == now)

    // Never replaced: the contact already has one.
    let withBirthday = Person(name: "Amina Okello", emails: ["amina@example.com"], birthday: Birthday(day: 1, month: 1, year: 1980), created: created)
    let other = ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"], birthday: Birthday(day: 9, month: 1, year: 1986))
    let plan2 = ImportPlan(candidates: [other], existing: [withBirthday])
    guard case .unchanged(let id2) = plan2.items[0].outcome else { Issue.record("The birthday must not affect matching"); return }
    #expect(id2 == withBirthday.id)
    #expect(plan2.apply([:], existing: [withBirthday], now: now).isEmpty)
    #expect(withBirthday.birthday == Birthday(day: 1, month: 1, year: 1980))
}

@Test func twoCandidatesForOnePersonKeepTheFirstBirthdayKnown() {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let first = ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"], birthday: Birthday(day: 9, month: 1, year: 1986))
    let second = ImportCandidate(name: "Amina Okello", emails: ["AMINA@example.com"], birthday: Birthday(day: 1, month: 1, year: 1980))
    let plan = ImportPlan(candidates: [first, second], existing: [])
    #expect(plan.items.count == 1)
    #expect(plan.items[0].candidate.birthday == first.birthday)
    let saved = plan.apply([:], existing: [], now: now)
    #expect(saved[0].birthday == first.birthday)
    // A first candidate without a birthday takes the one of the second.
    let without = ImportCandidate(name: "Amina Okello", emails: ["amina@example.com"])
    let filled = ImportPlan(candidates: [without, second], existing: [])
    #expect(filled.items.map(\.candidate.birthday) == [second.birthday])
}

// MARK: Reading a birthday from date components

@Test func birthdayFromDateComponents() {
    #expect(Birthday(DateComponents(year: 1990, month: 5, day: 12)) == Birthday(day: 12, month: 5, year: 1990))
    // No year, 1604 as Apple writes it, and anything before 1850 are dropped.
    #expect(Birthday(DateComponents(month: 5, day: 12)) == Birthday(day: 12, month: 5))
    #expect(Birthday(DateComponents(year: 1604, month: 5, day: 12)) == Birthday(day: 12, month: 5))
    #expect(Birthday(DateComponents(year: 1849, month: 5, day: 12)) == Birthday(day: 12, month: 5))
    #expect(Birthday(DateComponents(year: 1850, month: 5, day: 12)) == Birthday(day: 12, month: 5, year: 1850))
    // Day and month are needed.
    #expect(Birthday(DateComponents(year: 1990)) == nil)
    #expect(Birthday(DateComponents(year: 1990, month: 5)) == nil)
    #expect(Birthday(DateComponents(month: 5)) == nil)
    // Impossible dates are refused.
    #expect(Birthday(DateComponents(year: 2027, month: 2, day: 29)) == nil)
    #expect(Birthday(DateComponents(year: 2028, month: 2, day: 29)) != nil)
}

// MARK: Records, backups and the CSV column

@Test func aPersonsBirthdayRoundTripsAndUnreadableReadsAsNil() throws {
    let amina = person("Amina Okello", birthday: Birthday(day: 3, month: 11, year: 2025))
    let copy = try JSONDecoder().decode(Person.self, from: JSONEncoder().encode(amina))
    #expect(copy.birthday == amina.birthday)

    // An old record without the field, and an unreadable one, both read as nil.
    let old = """
    {"id":"AAAAAAAA-0000-0000-0000-000000000001","name":"Amina Okello","role":"","organisation":"",
     "emails":[],"phones":[],"linkedIn":"","tags":[],"caresAbout":"","promised":"",
     "family":[],"history":[],"created":800000000,"modified":800000000}
    """
    #expect(try JSONDecoder().decode(Person.self, from: Data(old.utf8)).birthday == nil)
    let damaged = """
    {"id":"AAAAAAAA-0000-0000-0000-000000000001","name":"Amina Okello","birthday":"soon",
     "history":[],"created":800000000,"modified":800000000}
    """
    #expect(try JSONDecoder().decode(Person.self, from: Data(damaged.utf8)).birthday == nil)
}

@Test func aDeletedPersonsRecordIsClearedOfTheBirthday() {
    let amina = person("Amina Okello", birthday: Birthday(day: 3, month: 11, year: 2025))
    var library = Library(people: [amina])
    library.deletePerson(amina.id, now: later)
    #expect(library.allPeople.first { $0.id == amina.id }?.birthday == nil)
}

@Test func backupAndRestoreKeepTheBirthdayAndStayAtVersionFive() throws {
    let amina = person("Amina Okello", birthday: Birthday(day: 3, month: 11, year: 2025))
    let backup = Backup(created: fixed, people: [amina], groups: [])
    let data = try backup.data()
    #expect(String(data: data, encoding: .utf8)!.contains("\"version\":5"))
    let restored = try Backup(data: data)
    #expect(restored.people.first?.birthday == amina.birthday)

    var library = Library()
    library.restore(restored, now: restored.created)
    #expect(library.person(amina.id)?.birthday == amina.birthday)
}

@Test func theCSVColumnAfterLinkedInHoldsTheStoredBirthday() {
    let withYear = person("Amina Okello", birthday: Birthday(day: 3, month: 11, year: 2025))
    let withoutYear = person("Mei Chen", birthday: Birthday(day: 3, month: 11))
    let csv = CSVExport.people([withYear, withoutYear], groups: [])
    let lines = csv.dropFirst("\u{FEFF}".count).components(separatedBy: "\r\n")
    #expect(lines[0].hasPrefix("Name,Role,Organisation,Emails,Phones,LinkedIn,Birthday,Group,"))
    #expect(lines[1].contains(",2025-11-03,"))
    // A value that starts with a dash gets the spreadsheet apostrophe, as every field does.
    #expect(lines[2].contains(",'--11-03,"))
}

@Test func allLeavesOutQuietContactsTheirMembersAndMembersLinkedToThem() throws {
    let birthday = try #require(Birthday(day: 10, month: 1, year: 1990))
    let stored = try #require(Birthday(day: 9, month: 1, year: 2025))
    var quiet = person("Quiet Q", birthday: birthday, family: [member(.child, "Quiet baby", birthday: stored)])
    quiet.isQuiet = true
    var linked = person("Linked Q", birthday: birthday)
    linked.isQuiet = true
    let other = person("Other O", family: [
        member(.child, "Linked Q", personID: linked.id, birthday: birthday),
        member(.child, "Other baby", birthday: stored),
    ])
    let entries = Birthdays.all([quiet, linked, other])
    #expect(entries.map(\.name) == ["Other baby"])
}

@Test func aBabyOnAPartnersPagesStillCountsWhenOnePartnerIsQuiet() throws {
    let stored = try #require(Birthday(day: 9, month: 1, year: 2025))
    var quiet = person("Amina Okello", family: [
        member(.child, "Leo", birthday: stored),
    ])
    quiet.isQuiet = true
    let other = person("Jonas Lindqvist", family: [
        member(.partner, "Amina Okello", personID: quiet.id),
        member(.child, "leo", birthday: stored),
    ])
    let entries = Birthdays.all([quiet, other])
    #expect(entries.map(\.name) == ["leo"])
    #expect(entries.first?.person.id == other.id)
}

@Test func hasSomethingToRememberIgnoresOnlyAQuietBirthday() {
    let birthday = Birthday(day: 9, month: 1, year: 1986)!
    var quiet = person("Quiet Q", birthday: birthday)
    quiet.isQuiet = true
    #expect(!ReminderPlanner.hasSomethingToRemember([quiet]))
    quiet.followUp = day("2027-01-13")
    #expect(ReminderPlanner.hasSomethingToRemember([quiet]))
}

@Test func aBackupKeepsQuietAtVersionFiveAndAnOldBackupStillOpens() throws {
    let quiet = Person(name: "Daniel Mensah", isQuiet: true, created: fixed)
    let data = try Backup(created: fixed, people: [quiet], groups: []).data()
    #expect(String(decoding: data, as: UTF8.self).contains("\"version\":5"))
    #expect(try Backup(data: data).people.first?.isQuiet == true)
    let old = Data("""
        {"format":"allies-backup","version":1,"created":"2026-12-21T10:00:00Z","people":[{"id":"22222222-2222-2222-2222-222222222222","name":"Daniel Mensah","created":"2026-12-20T09:00:00Z","modified":"2026-12-21T10:00:00Z"}],"groups":[]}
        """.utf8)
    #expect(try Backup(data: old).people.first?.isQuiet == false)
}

@Test func aDeliveredFollowUpStaysWhenTheNumberOfLatePeopleChanges() {
    let mei = person("Mei Tanaka", role: "Buyer", followUp: day("2027-01-06"))
    let passed = person("Jonas Lindqvist", followUp: day("2027-01-02"))
    let other = person("Sofie Madsen", followUp: day("2027-01-03"))
    let reminder = ReminderPlanner.plan([mei, passed], today: day("2027-01-06"), currentHour: 8)[0]
    #expect(reminder.body.hasSuffix("1 other is still waiting."))
    let delivered = DeliveredReminder(id: reminder.id, title: reminder.title, body: reminder.body)
    for people in [[mei], [mei, passed], [mei, passed, other]] {
        #expect(ReminderPlanner.deliveredToRemove([delivered], people: people, today: day("2027-01-06"), enabled: true).isEmpty)
    }
}
