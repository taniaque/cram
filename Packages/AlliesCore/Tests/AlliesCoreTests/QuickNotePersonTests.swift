import Foundation
import Testing
@testable import AlliesCore

private let created = Date(timeIntervalSince1970: 1_790_000_000)

private func makePerson(_ name: String) -> Person {
    Person(id: UUID(), name: name, created: created, modified: created)
}

@Test func aCertainFullNamePicksOnlyThatPerson() {
    let amina = makePerson("Amina Okello")
    let other = makePerson("Mei Chen")
    #expect(QuickNotePerson.match(for: "  AMINA OKELLO\r\n", in: [amina, other]) == amina)
}

@Test func accentsAndCaseDoNotMatterForNames() {
    let person = makePerson("Zoë Núñez")
    #expect(QuickNotePerson.match(for: "ZOE NUNEZ", in: [person]) == person)
    #expect(QuickNotePerson.match(for: "zoë", in: [person]) == person)
}

@Test func aUniqueFirstNamePicksWhenNobodyElseBeginsWithIt() {
    let amina = makePerson("Amina Okello")
    let other = makePerson("Mei Chen")
    #expect(QuickNotePerson.match(for: "Amina", in: [amina, other]) == amina)
}

@Test func aFirstNameThatBeginsAnotherNamePicksNobody() {
    let amina = makePerson("Amina Okello")
    #expect(QuickNotePerson.match(for: "Amin", in: [amina]) == nil)
}

@Test func anExactFirstNameAlsoStaysOpenWhenAnotherNameBeginsWithIt() {
    let amin = makePerson("Amin Okello")
    let amina = makePerson("Amina Diallo")
    #expect(QuickNotePerson.match(for: "Amin", in: [amina, amin]) == nil)
}

@Test func aSharedFirstNameOrFullNamePicksNobody() {
    let first = makePerson("Amina Okello")
    let second = makePerson("Amina Diallo")
    #expect(QuickNotePerson.match(for: "Amina", in: [first, second]) == nil)
    let duplicate = makePerson("Amina Okello")
    #expect(QuickNotePerson.match(for: "amina okello", in: [first, duplicate]) == nil)
}

@Test func unknownEmptyAndDeletedNamesPickNobody() {
    let person = makePerson("Mei Chen")
    #expect(QuickNotePerson.match(for: "Nobody", in: [person]) == nil)
    #expect(QuickNotePerson.match(for: " \r\n\t", in: [person]) == nil)
    var deleted = person
    deleted.deleted = created
    #expect(QuickNotePerson.match(for: "Mei", in: [deleted]) == nil)
}

@Test func oddNamesAreComparedWithoutChangingTheirWords() {
    let person = makePerson("مريم حسن")
    #expect(QuickNotePerson.match(for: "مريم", in: [person]) == person)
    let emoji = makePerson("👩🏽‍💻 Dev")
    #expect(QuickNotePerson.match(for: "👩🏽‍💻", in: [emoji]) == emoji)
    let long = makePerson(String(repeating: "Zoë ", count: 500))
    #expect(QuickNotePerson.match(for: long.name, in: [long]) == long)
}
