import Foundation

public struct Library: Sendable, Equatable {
    private var peopleByID: [Person.ID: Person]
    private var groupsByID: [PersonGroup.ID: PersonGroup]
    private var changedPeople: Set<Person.ID>
    private var changedGroups: Set<PersonGroup.ID>

    public init(people: [Person] = [], groups: [PersonGroup] = []) {
        let storedPeople = Dictionary(people.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        let storedGroups = Dictionary(groups.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        let scrubbedPeople = storedPeople.mapValues { Self.scrubbed($0) }
        let scrubbedGroups = storedGroups.mapValues { Self.scrubbed($0) }
        // Records deleted before their details were cleared still hold them on disk. The cleared
        // copies count as changed, so the clearing is saved once; a later load finds nothing.
        let clearedPeople = Set(storedPeople.keys.filter { scrubbedPeople[$0] != storedPeople[$0] })
        let clearedGroups = Set(storedGroups.keys.filter { scrubbedGroups[$0] != storedGroups[$0] })
        peopleByID = scrubbedPeople
        groupsByID = scrubbedGroups
        changedPeople = clearedPeople
        changedGroups = clearedGroups
    }

    public var people: [Person] {
        allPeople.filter { $0.deleted == nil }
    }

    public var groups: [PersonGroup] {
        allGroups.filter { $0.deleted == nil }.sorted {
            $0.order == $1.order ? $0.id.uuidString < $1.id.uuidString : $0.order < $1.order
        }
    }

    public var allPeople: [Person] {
        peopleByID.values.map { $0 }
    }

    public var allGroups: [PersonGroup] {
        groupsByID.values.map { $0 }
    }

    public func person(_ id: Person.ID) -> Person? {
        guard let person = peopleByID[id], person.deleted == nil else { return nil }
        return person
    }

    public func group(_ id: PersonGroup.ID?) -> PersonGroup? {
        guard let id, let group = groupsByID[id], group.deleted == nil else { return nil }
        return group
    }

    public mutating func put(_ person: Person, now: Date) {
        let scrubbed = Self.scrubbed(person)
        guard peopleByID[scrubbed.id] != scrubbed else { return }
        var updated = scrubbed
        if let existing = peopleByID[scrubbed.id] {
            updated.modified = max(existing.modified, scrubbed.modified, now)
        } else {
            updated.modified = max(scrubbed.modified, now)
        }
        guard peopleByID[scrubbed.id] != updated else { return }
        peopleByID[scrubbed.id] = updated
        changedPeople.insert(scrubbed.id)
    }

    public mutating func put(_ group: PersonGroup, now: Date) {
        let scrubbed = Self.scrubbed(group)
        guard groupsByID[scrubbed.id] != scrubbed else { return }
        var updated = scrubbed
        if let existing = groupsByID[scrubbed.id] {
            updated.modified = max(existing.modified, scrubbed.modified, now)
        } else {
            updated.modified = max(scrubbed.modified, now)
        }
        guard groupsByID[scrubbed.id] != updated else { return }
        groupsByID[scrubbed.id] = updated
        changedGroups.insert(scrubbed.id)
    }

    // A restore has already chosen the dates, including the moment a deleted record returns.
    mutating func putRestored(_ person: Person) {
        let scrubbed = Self.scrubbed(person)
        guard peopleByID[scrubbed.id] != scrubbed else { return }
        peopleByID[scrubbed.id] = scrubbed
        changedPeople.insert(scrubbed.id)
    }

    mutating func putRestored(_ group: PersonGroup) {
        let scrubbed = Self.scrubbed(group)
        guard groupsByID[scrubbed.id] != scrubbed else { return }
        groupsByID[scrubbed.id] = scrubbed
        changedGroups.insert(scrubbed.id)
    }

    public mutating func deletePerson(_ id: Person.ID, now: Date) {
        guard let person = peopleByID[id], person.deleted == nil else { return }
        let tombstone = Person(
            id: person.id, name: "", created: person.created,
            modified: max(person.modified, now), deleted: now
        )
        peopleByID[id] = tombstone
        changedPeople.insert(id)
    }

    public mutating func deleteGroup(_ id: PersonGroup.ID, now: Date) {
        guard let group = groupsByID[id], group.deleted == nil else { return }
        let tombstone = PersonGroup(
            id: group.id, name: "", colour: .slate, order: 0,
            modified: max(group.modified, now), deleted: now
        )
        groupsByID[id] = tombstone
        changedGroups.insert(id)

        for person in peopleByID.values where person.groupID == id && person.deleted == nil {
            var updated = person
            updated.groupID = nil
            updated.modified = max(person.modified, now)
            peopleByID[person.id] = updated
            changedPeople.insert(person.id)
        }
    }

    public mutating func moveGroups(_ ids: [PersonGroup.ID], now: Date) {
        var ordered: [PersonGroup.ID] = []
        for id in ids {
            if let group = groupsByID[id], group.deleted == nil, !ordered.contains(id) {
                ordered.append(id)
            }
        }
        for group in groups {
            if !ordered.contains(group.id) { ordered.append(group.id) }
        }
        for (order, id) in ordered.enumerated() {
            guard var group = groupsByID[id], group.order != order else { continue }
            group.order = order
            group.modified = max(group.modified, now)
            groupsByID[id] = group
            changedGroups.insert(id)
        }
    }

    /// Plans one month ahead, or by the rhythm; a follow-up already later than that stays.
    public mutating func gotInTouch(_ id: Person.ID, today: CalendarDay, now: Date) {
        guard let person = person(id) else { return }
        let planned = person.rhythm?.next(after: today) ?? today.adding(months: 1)
        let followUp = person.followUp.map { max($0, planned) } ?? planned
        log("Got in touch.", for: id, today: today, followUp: person.isQuiet ? nil : followUp, kind: .note, now: now, kindIsChosen: false)
    }

    public mutating func log(
        _ text: String, for id: Person.ID, today: CalendarDay, day: CalendarDay? = nil,
        followUp: CalendarDay?, kind: InteractionKind, now: Date, kindIsChosen: Bool = false,
        introduced: [Person.ID] = [], metThrough: [IntroducedBy] = []
    ) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, var person = peopleByID[id], person.deleted == nil else { return }
        // The entry can be about an earlier day; the follow-up rule counts from that day too.
        let entryDay = day ?? today
        var others: [Person] = []
        for other in introduced.compactMap({ self.person($0) }) where other.id != id && !others.contains(where: { $0.id == other.id }) {
            others.append(other)
        }
        // One introduction is one entry: the same id in each history. The page where it was written
        // links to everybody, each of the others only to that page.
        var entry = Interaction(
            day: entryDay, text: text, kind: kind, kindIsChosen: kindIsChosen, created: now,
            introduced: others.map { PersonLink(personID: $0.id, name: $0.name) }
        )
        person.record(entry)
        person.followUp = followUp ?? Self.nextFollowUp(person, today: entryDay)
        put(person, now: now)
        entry.introduced = [PersonLink(personID: id, name: person.name)]
        for var other in others {
            other.record(entry)
            // A date in the note is meant for the person of the page.
            other.followUp = Self.nextFollowUp(other, today: entryDay)
            put(other, now: now)
        }
        for told in metThrough where told.introducer.id != told.newcomer.id {
            guard let introducer = self.person(told.introducer.id), var newcomer = self.person(told.newcomer.id),
                  newcomer.metThrough == nil else { continue }
            newcomer.metThrough = PersonLink(personID: introducer.id, name: introducer.name)
            put(newcomer, now: now)
        }
    }

    /// What a note without a date in it leaves as the follow-up: a future one stays, a due or
    /// passed one comes round again by the rhythm or a month ahead, and a rhythm starts one
    /// where there is none. For a quiet person nothing is planned, and the day that is due has served.
    private static func nextFollowUp(_ person: Person, today: CalendarDay) -> CalendarDay? {
        if let current = person.followUp, current > today { return current }
        if person.isQuiet { return nil }
        if let rhythm = person.rhythm { return rhythm.next(after: today) }
        return person.followUp == nil ? nil : today.adding(months: 1)
    }

    /// "Don’t suggest" and "Suggest again". The first also clears the follow-up and the rhythm.
    public mutating func setQuiet(_ quiet: Bool, for id: Person.ID, now: Date) {
        guard var person = peopleByID[id], person.deleted == nil, person.isQuiet != quiet else { return }
        person.isQuiet = quiet
        if quiet { person.followUp = nil; person.rhythm = nil }
        put(person, now: now)
    }

    /// "Hide from assistants" and "Show to assistants". Nothing else on the record changes.
    public mutating func setPrivate(_ isPrivate: Bool, for id: Person.ID, now: Date) {
        guard var person = peopleByID[id], person.deleted == nil, person.isPrivate != isPrivate else { return }
        person.isPrivate = isPrivate
        put(person, now: now)
    }

    public mutating func setFollowUp(_ day: CalendarDay?, for id: Person.ID, now: Date) {
        guard var person = peopleByID[id], person.deleted == nil, person.followUp != day else { return }
        person.followUp = day
        person.modified = max(person.modified, now)
        peopleByID[id] = person
        changedPeople.insert(id)
    }

    /// Sets the rhythm. Where there is no follow-up yet, one is planned: the last contact plus
    /// the rhythm, or today when that day has passed, and today plus the rhythm with no history.
    /// An existing follow-up stays, and removing the rhythm leaves it as it is. Choosing one for a
    /// person who was not to be suggested takes that back: a rhythm asks Allies to plan.
    public mutating func setRhythm(_ rhythm: Rhythm?, for id: Person.ID, now: Date) {
        guard var person = peopleByID[id], person.deleted == nil, person.rhythm != rhythm else { return }
        person.rhythm = rhythm
        if rhythm != nil { person.isQuiet = false }
        if let rhythm, person.followUp == nil {
            let today = CalendarDay(now)
            let planned = person.lastInteraction.map { rhythm.next(after: $0.day) } ?? rhythm.next(after: today)
            person.followUp = planned < today ? today : planned
        }
        person.modified = max(person.modified, now)
        peopleByID[id] = person
        changedPeople.insert(id)
    }

    /// Every entry that introduces these two to each other, newest first.
    public func introductions(between first: Person.ID, and second: Person.ID) -> [Interaction] {
        person(first)?.history.filter { $0.introduced.contains { $0.personID == second } } ?? []
    }

    /// Everyone living whose `metThrough` points to that person, sorted by name.
    public func metThrough(_ id: Person.ID) -> [Person] {
        people.filter { $0.metThrough?.personID == id }
            .sorted { Text.compare($0.name, $1.name) == .orderedAscending }
    }

    /// The name a link shows: the living person's name when the id is known, else the stored one.
    public func name(of link: PersonLink) -> String {
        guard let personID = link.personID else { return link.name }
        return person(personID)?.name ?? link.name
    }

    /// Makes this library look like `target`, for undo and redo. Whatever `target` does not know is
    /// deleted, and every difference counts as a new change, so it is saved and can be synced.
    public mutating func change(to target: Library, now: Date) {
        for id in peopleByID.keys where target.peopleByID[id] == nil { deletePerson(id, now: now) }
        for id in groupsByID.keys where target.groupsByID[id] == nil { deleteGroup(id, now: now) }
        for group in target.allGroups { put(group, now: now) }
        for person in target.allPeople { put(person, now: now) }
    }

    public mutating func takeChanges() -> Changes {
        let changes = Changes(
            people: allPeople.filter { changedPeople.contains($0.id) },
            groups: allGroups.filter { changedGroups.contains($0.id) }.sorted {
                $0.order == $1.order ? $0.id.uuidString < $1.id.uuidString : $0.order < $1.order
            }
        )
        changedPeople.removeAll()
        changedGroups.removeAll()
        return changes
    }

    public static func == (lhs: Library, rhs: Library) -> Bool {
        lhs.peopleByID == rhs.peopleByID && lhs.groupsByID == rhs.groupsByID
    }

    public struct Changes: Sendable, Equatable {
        public var people: [Person]
        public var groups: [PersonGroup]

        public var isEmpty: Bool {
            people.isEmpty && groups.isEmpty
        }
    }

    /// The living people whose history holds an entry with this id.
    func peopleWithInteraction(_ interaction: Interaction.ID) -> [Person.ID] {
        peopleByID.values.filter {
            $0.deleted == nil && $0.history.contains { $0.id == interaction }
        }.map(\.id)
    }

    /// What stays of a deleted record is only its id, its dates and the deletion mark, so no
    /// personal details remain on disk. Anyone not deleted is left alone, even without a name.
    private static func scrubbed(_ person: Person) -> Person {
        guard let deleted = person.deleted else { return person }
        return Person(
            id: person.id, name: "", created: person.created,
            modified: person.modified, deleted: deleted
        )
    }

    private static func scrubbed(_ group: PersonGroup) -> PersonGroup {
        guard let deleted = group.deleted else { return group }
        return PersonGroup(
            id: group.id, name: "", colour: .slate, order: 0,
            modified: group.modified, deleted: deleted
        )
    }
}
