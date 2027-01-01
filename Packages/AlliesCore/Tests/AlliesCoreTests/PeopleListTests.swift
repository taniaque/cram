import Foundation
import Testing
@testable import AlliesCore

private let today = CalendarDay("2027-01-10")!
private let created = Date(timeIntervalSince1970: 1_800_000_000)

private func person(
    _ name: String, due: CalendarDay? = nil, organisation: String = "", role: String = "",
    groupID: PersonGroup.ID? = nil, tags: [String] = [], deleted: Date? = nil
) -> Person {
    Person(name: name, role: role, organisation: organisation, groupID: groupID, tags: tags,
           followUp: due, created: created, deleted: deleted)
}

@Test func sectionsUseInclusiveDueBoundaries() {
    let list = PeopleList(people: [
        person("Late", due: today.adding(days: -1)), person("Today", due: today),
        person("Tomorrow", due: today.adding(days: 1)),
        person("Two weeks", due: today.adding(days: 14)),
        person("Later", due: today.adding(days: 15)), person("No date")
    ], groups: [], today: today)

    let sections = list.sections(.everyone)
    #expect(sections.map(\.id) == [.waiting, .today, .nextTwoWeeks, .later, .noDate])
    #expect(sections[0].people.map(\.name) == ["Late"])
    #expect(sections[1].people.map(\.name) == ["Today"])
    #expect(sections[2].people.map(\.name) == ["Tomorrow", "Two weeks"])
    #expect(sections[3].people.map(\.name) == ["Later"])
    #expect(sections[4].people.map(\.name) == ["No date"])
    #expect(DueSection.allCases.map(\.title) == ["Waiting", "Today", "Next two weeks", "Later", "No date yet", "Not suggested"])
}

@Test func filtersAndCachedCountsExcludeDeletedPeople() {
    let group = PersonGroup(name: "Friends", colour: .teal, modified: created)
    let other = PersonGroup(name: "Work", colour: .blue, modified: created)
    let people = [
        person("Late", due: today.adding(days: -20), groupID: group.id),
        person("Today", due: today), person("Next", due: today.adding(days: 1), groupID: group.id),
        person("Later", due: today.adding(days: 20), groupID: other.id), person("No date"),
        person("Deleted", due: today, groupID: group.id, deleted: created)
    ]
    let list = PeopleList(people: people, groups: [group, other], today: today)
    #expect(list.count(.today) == 2)
    #expect(list.count(.upcoming) == 2)
    #expect(list.count(.everyone) == 5)
    #expect(list.count(.group(group.id)) == 2)
    #expect(list.count(.group(other.id)) == 1)
    #expect(list.sections(.today).flatMap(\.people).map(\.name) == ["Late", "Today"])
    #expect(list.sections(.upcoming).flatMap(\.people).map(\.name) == ["Next", "Later"])
    #expect(list.sections(.group(group.id)).flatMap(\.people).map(\.name) == ["Late", "Next"])
    #expect(list.sections(.group(UUID())).isEmpty)
}

@Test func theDueFilterMatchesFollowUpsTodayOrEarlierLikeToday() {
    let people = [
        person("Late", due: today.adding(days: -1)),
        person("Today", due: today),
        person("Tomorrow", due: today.adding(days: 1)),
        person("No date"),
        person("Deleted", due: today, deleted: created)
    ]
    let list = PeopleList(people: people, groups: [], today: today)
    #expect(list.count(.due) == 2)
    #expect(list.count(.today) == 2)
    #expect(list.sections(.due).map(\.id) == [.waiting, .today])
    #expect(list.sections(.due).flatMap(\.people).map(\.name) == ["Late", "Today"])
    #expect(list.sections(.today).flatMap(\.people).map(\.name) == ["Late", "Today"])
}

@Test func emptySectionsAreLeftOut() {
    let list = PeopleList(people: [person("No date")], groups: [], today: today)
    #expect(list.sections(.everyone).map(\.id) == [.noDate])
    #expect(list.sections(.today).isEmpty)
    #expect(PeopleList(people: [], groups: [], today: today).sections(.everyone).isEmpty)
}

@Test func namesSortNaturallyIgnoringCaseAndAccents() {
    let list = PeopleList(people: [
        person("person 10"), person("Person 2"), person("Élodie"), person("alice"),
        person("Álvaro"), person("Bob")
    ], groups: [], today: today)
    #expect(list.sections(.everyone)[0].people.map(\.name) == ["alice", "Álvaro", "Bob", "Élodie", "Person 2", "person 10"])
}

@Test func dueDateSortsBeforeName() {
    let list = PeopleList(people: [
        person("Zara", due: today), person("Amina", due: today),
        person("Aaron", due: today.adding(days: -1)), person("No date 2"), person("No date 1")
    ], groups: [], today: today)
    #expect(list.sections(.everyone).flatMap(\.people).map(\.name) == ["Aaron", "Amina", "Zara", "No date 1", "No date 2"])
}

@Test func quietPeopleWithoutAFollowUpHaveTheirOwnSection() {
    var quiet = person("Quiet Q")
    quiet.isQuiet = true
    let list = PeopleList(people: [quiet, person("No date"), person("Due", due: today)], groups: [], today: today)
    let sections = list.sections(.everyone)
    #expect(sections.map(\.id) == [.today, .noDate, .quiet])
    #expect(sections.last?.id.title == "Not suggested")
    #expect(sections.last?.people.map(\.name) == ["Quiet Q"])
    #expect(list.count(.everyone) == 3)
}

@Test func searchChecksPrefixesAcrossAllFieldsAndIgnoresTheFilter() {
    let group = PersonGroup(name: "Baobab Circle", colour: .teal, modified: created)
    let people = [
        person("Amina Okello", organisation: "Growth Partners", role: "Investor", groupID: group.id,
               tags: ["Energy", "climate tech"]),
        person("Someone Else", organisation: "Ok Ltd", role: "Builder", tags: ["Bao"]),
        person("Amina Other", organisation: "Baobab", role: "Director", tags: ["energy"]),
        person("Deleted Match", organisation: "Baobab", deleted: created)
    ]
    let list = PeopleList(people: people, groups: [group], today: today)
    #expect(list.sections(.group(UUID()), search: "ok bao").flatMap(\.people).map(\.name) == ["Amina Okello", "Someone Else"])
    #expect(list.sections(.today, search: "amina okello").count == 1)
    #expect(list.sections(.today, search: "amina ok").count == 1)
    #expect(list.sections(.everyone, search: "investor").count == 1)
    #expect(list.sections(.everyone, search: "growth").count == 1)
    #expect(list.sections(.everyone, search: "circle").count == 1)
    #expect(list.sections(.everyone, search: "climate").count == 1)
    #expect(list.sections(.everyone, search: "ELO").isEmpty)
    #expect(list.sections(.everyone, search: "wth").isEmpty)
    #expect(list.sections(.everyone, search: "ok missing").isEmpty)
    #expect(list.sections(.everyone, search: "  \n ").flatMap(\.people).count == 3)
}

@Test func searchIgnoresCaseAndAccentsAndAcceptsOddText() {
    let list = PeopleList(people: [
        person("Élodie Müller", organisation: "Café", role: "", tags: ["naïve"]),
        person("مريم", role: "مطورة"), person("🎉"), person("")
    ], groups: [], today: today)
    #expect(list.sections(.everyone, search: "elodie").count == 1)
    #expect(list.sections(.everyone, search: "ELODIE MULLER").count == 1)
    #expect(list.sections(.everyone, search: "cafe").count == 1)
    #expect(list.sections(.everyone, search: "naive").count == 1)
    #expect(list.sections(.everyone, search: "مري").count == 1)
    #expect(list.sections(.everyone, search: "🎉").isEmpty)
    #expect(list.sections(.everyone).flatMap(\.people).count == 4)
}

@Test func largeListsKeepCorrectSidebarCounts() {
    let people = (0..<5_000).map { index in
        let due: CalendarDay? = index % 3 == 0 ? nil : today.adding(days: index % 3 == 1 ? -5 : 5)
        return person("Person \(index)", due: due,
                      organisation: index % 2 == 0 ? "Baobab" : "Elsewhere", tags: ["network"])
    }
    let list = PeopleList(people: people, groups: [], today: today)
    #expect(list.count(.everyone) == 5_000)
    #expect(list.count(.today) == 1_667)
    #expect(list.count(.upcoming) == 1_666)
    #expect(list.sections(.everyone, search: "network bao").flatMap(\.people).count == 2_500)
}

@Test func searchFindsNamesWithAnApostropheHoweverTheyAreTyped() {
    let people = [Person(name: "Zuri O'Hara"), Person(name: "Nia D’Souza"), Person(name: "Omar Farouk")]
    let list = PeopleList(people: people, groups: [], today: CalendarDay("2027-03-01")!)
    func found(_ search: String) -> [String] { list.sections(.everyone, search: search).flatMap(\.people).map(\.name) }
    for search in ["ohara", "o'hara", "O’Hara", "hara", "zuri oh"] { #expect(found(search) == ["Zuri O'Hara"], "\(search)") }
    #expect(found("dsouza") == ["Nia D’Souza"])
}
