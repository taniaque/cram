import Foundation

/// One line of family as it appears on a person's page.
public struct FamilyEntry: Identifiable, Hashable, Sendable {
    public let id: FamilyMember.ID
    /// Whose record holds the member.
    public let owner: Person.ID
    public let member: FamilyMember
    /// Seen from the person whose page is open.
    public let relation: FamilyRelation
    /// The living contact behind the member, if any.
    public let person: Person?
    public let name: String
    /// Set when the member comes through a partner of the page's person.
    public let through: Person?

    public init(
        id: FamilyMember.ID, owner: Person.ID, member: FamilyMember, relation: FamilyRelation,
        person: Person?, name: String, through: Person? = nil
    ) {
        self.id = id
        self.owner = owner
        self.member = member
        self.relation = relation
        self.person = person
        self.name = name
        self.through = through
    }
}

/// All family links, built in one pass so each person's page stays quick with many people.
/// A link is stored once and seen on both pages.
public struct FamilyIndex: Sendable {
    private let peopleByID: [Person.ID: Person]
    private let linksTo: [Person.ID: [(owner: Person, member: FamilyMember)]]

    public init(people: [Person]) {
        var peopleByID: [Person.ID: Person] = [:]
        var linksTo: [Person.ID: [(owner: Person, member: FamilyMember)]] = [:]
        for person in people where person.deleted == nil {
            peopleByID[person.id] = person
            for member in person.family {
                guard let personID = member.personID else { continue }
                linksTo[personID, default: []].append((person, member))
            }
        }
        self.peopleByID = peopleByID
        self.linksTo = linksTo
    }

    public func entries(for id: Person.ID) -> [FamilyEntry] {
        guard let person = peopleByID[id] else { return [] }
        var entries: [FamilyEntry] = []
        var memberIDs = Set<FamilyMember.ID>()
        var contactIDs = Set<Person.ID>()
        var children: [FamilyEntry] = []

        // a. The person's own list. A linked contact gives today's name and their own birthday;
        // without one of their own the stored birthday and note stay.
        for member in person.family {
            guard member.personID != id else { continue }
            let linked = member.personID.flatMap { peopleByID[$0] }
            var shown = member
            if let linked, let birthday = linked.birthday { shown.birthday = birthday }
            let entry = FamilyEntry(
                id: member.id, owner: id, member: shown, relation: member.relation,
                person: linked, name: linked?.name ?? member.name
            )
            if memberIDs.insert(entry.id).inserted {
                entries.append(entry)
                if let personID = member.personID { contactIDs.insert(personID) }
                if entry.relation == .child { children.append(entry) }
            }
        }

        // b. Everyone whose list links to this person, with the inverse relation. The entry is
        // the link's owner, so the birthday and note stored for the member are not theirs.
        for (owner, member) in linksTo[id] ?? [] {
            guard owner.id != id, !contactIDs.contains(owner.id) else { continue }
            var shown = member
            shown.birthday = owner.birthday
            shown.note = ""
            let entry = FamilyEntry(
                id: member.id, owner: owner.id, member: shown, relation: member.relation.inverse,
                person: owner, name: owner.name
            )
            if memberIDs.insert(entry.id).inserted {
                entries.append(entry)
                contactIDs.insert(owner.id)
                if entry.relation == .child { children.append(entry) }
            }
        }

        // c. The children of each partner who is a contact, through that partner.
        var partners: [Person] = []
        for entry in entries {
            guard entry.relation == .partner, let partner = entry.person, partner.id != id else { continue }
            if !partners.contains(where: { $0.id == partner.id }) { partners.append(partner) }
        }
        for partner in partners {
            for member in partner.family {
                guard member.relation == .child, member.personID != id else { continue }
                let linked = member.personID.flatMap { peopleByID[$0] }
                let name = linked?.name ?? member.name
                if let personID = member.personID, contactIDs.contains(personID) { continue }
                var shown = member
                if let linked, let birthday = linked.birthday { shown.birthday = birthday }
                let entry = FamilyEntry(
                    id: member.id, owner: partner.id, member: shown, relation: .child,
                    person: linked, name: name, through: partner
                )
                if children.contains(where: { Self.sameChild($0, entry) }) { continue }
                if memberIDs.insert(entry.id).inserted {
                    entries.append(entry)
                    children.append(entry)
                    if let personID = member.personID { contactIDs.insert(personID) }
                }
            }
        }

        return entries.sorted(by: Self.precedes)
    }

    /// A missing birthday or year says nothing, so it cannot contradict the other record.
    private static func sameChild(_ first: FamilyEntry, _ second: FamilyEntry) -> Bool {
        guard Text.folded(first.name) == Text.folded(second.name) else { return false }
        guard let a = first.member.birthday, let b = second.member.birthday else { return true }
        if a.month != b.month || a.day != b.day { return false }
        return a.year == nil || b.year == nil || a.year == b.year
    }

    private static func precedes(_ a: FamilyEntry, _ b: FamilyEntry) -> Bool {
        let rankA = Self.rank(a.relation), rankB = Self.rank(b.relation)
        if rankA != rankB { return rankA < rankB }
        if a.relation == .child {
            let orderA = Self.childOrder(a), orderB = Self.childOrder(b)
            if orderA != orderB { return orderA < orderB }
        }
        return Text.compare(a.name, b.name) == .orderedAscending
    }

    private static func rank(_ relation: FamilyRelation) -> Int {
        switch relation {
        case .partner: return 0
        case .child: return 1
        case .parent: return 2
        case .sibling: return 3
        case .relative: return 4
        }
    }

    /// Own children before children through a partner, oldest first, those without a year of
    /// birth after them.
    private static func childOrder(_ entry: FamilyEntry) -> (Int, Int, Int, Int, Int) {
        let birthday = entry.member.birthday
        return (
            entry.through == nil ? 0 : 1,
            birthday?.year == nil ? 1 : 0,
            birthday?.year ?? 0,
            birthday?.month ?? 0,
            birthday?.day ?? 0
        )
    }
}
