import Foundation

public struct Library: Sendable, Equatable {
    private var peopleByID: [Person.ID: Person]
    private var groupsByID: [PersonGroup.ID: PersonGroup]
    private var changedPeople: Set<Person.ID>
    private var changedGroups: Set<PersonGroup.ID>

    public init(people: [Person] = [], groups: [PersonGroup] = []) {
        peopleByID = Dictionary(people.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        groupsByID = Dictionary(groups.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        changedPeople = []
        changedGroups = []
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
        guard peopleByID[person.id] != person else { return }
        var updated = person
        if let existing = peopleByID[person.id] {
            updated.modified = max(existing.modified, person.modified, now)
        } else {
            updated.modified = max(person.modified, now)
        }
        guard peopleByID[person.id] != updated else { return }
        peopleByID[person.id] = updated
        changedPeople.insert(person.id)
    }

    public mutating func put(_ group: PersonGroup, now: Date) {
        guard groupsByID[group.id] != group else { return }
        var updated = group
        if let existing = groupsByID[group.id] {
            updated.modified = max(existing.modified, group.modified, now)
        } else {
            updated.modified = max(group.modified, now)
        }
        guard groupsByID[group.id] != updated else { return }
        groupsByID[group.id] = updated
        changedGroups.insert(group.id)
    }

    public mutating func deletePerson(_ id: Person.ID, now: Date) {
        guard let person = peopleByID[id], person.deleted == nil else { return }
        let tombstone = Person(
            id: person.id, name: person.name, created: person.created,
            modified: max(person.modified, now), deleted: now
        )
        peopleByID[id] = tombstone
        changedPeople.insert(id)
    }

    public mutating func deleteGroup(_ id: PersonGroup.ID, now: Date) {
        guard var group = groupsByID[id], group.deleted == nil else { return }
        group.modified = max(group.modified, now)
        group.deleted = now
        groupsByID[id] = group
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

    public mutating func gotInTouch(_ id: Person.ID, today: CalendarDay, now: Date) {
        guard person(id) != nil else { return }
        log("Got in touch.", for: id, today: today, followUp: today.adding(months: 1), kind: .note, now: now, kindIsChosen: false)
    }

    public mutating func log(
        _ text: String, for id: Person.ID, today: CalendarDay,
        followUp: CalendarDay?, kind: InteractionKind, now: Date, kindIsChosen: Bool = false
    ) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, var person = peopleByID[id], person.deleted == nil else { return }
        person.record(Interaction(
            day: today, text: text, kind: kind, kindIsChosen: kindIsChosen, created: now
        ))
        let next = followUp ?? {
            guard let current = person.followUp else { return nil as CalendarDay? }
            return current <= today ? today.adding(months: 1) : current
        }()
        person.followUp = next
        person.modified = max(person.modified, now)
        peopleByID[id] = person
        changedPeople.insert(id)
    }

    public mutating func setFollowUp(_ day: CalendarDay?, for id: Person.ID, now: Date) {
        guard var person = peopleByID[id], person.deleted == nil, person.followUp != day else { return }
        person.followUp = day
        person.modified = max(person.modified, now)
        peopleByID[id] = person
        changedPeople.insert(id)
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
}
