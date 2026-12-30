import Foundation

/// A change the owner makes to the library. Each case carries the name it gets in the Undo menu
/// and the words shown once it is saved, so the menu and the notices cannot drift apart.
public enum Change: Sendable {
    case gotInTouch
    case addEntry
    case changeFollowUp
    case changeRhythm
    case changeEntryKind
    case editEntry
    case keepPromise
    case deleteEntry
    case savePerson
    case saveGroup
    case deletePerson
    case deleteGroup
    case moveGroups
    case importPeople
    case restoreBackup
    case spreadLatePeople

    /// The name in the Undo menu, as in "Undo Got in touch".
    public var actionName: String {
        switch self {
        case .gotInTouch: return "Got in touch"
        case .addEntry: return "Add history entry"
        case .changeFollowUp: return "Change follow-up"
        case .changeRhythm: return "Rhythm"
        case .changeEntryKind: return "Change history type"
        case .editEntry: return "Edit history entry"
        case .keepPromise: return "Keep promise"
        case .deleteEntry: return "Delete history entry"
        case .savePerson: return "Save person"
        case .saveGroup: return "Save group"
        case .deletePerson: return "Delete person"
        case .deleteGroup: return "Delete group"
        case .moveGroups: return "Move groups"
        case .importPeople: return "Import people"
        case .restoreBackup: return "Restore backup"
        case .spreadLatePeople: return "Spread out late people"
        }
    }

    /// The words shown once the change is saved, or nil when the change says nothing, as moving
    /// groups does. `followUp` is the person's next follow-up after the change, `rhythm` their
    /// rhythm, `kind` the type of a history entry, `imported` how many people an import added, and
    /// `spread` how many late people were given a new day.
    public func notice(
        today: CalendarDay, followUp: CalendarDay? = nil, rhythm: Rhythm? = nil,
        kind: InteractionKind? = nil, imported: Int = 0, spread: Int = 0, locale: Locale = DueText.english
    ) -> String? {
        switch self {
        case .gotInTouch, .addEntry:
            guard let followUp else { return "Saved." }
            return "Saved. Next follow-up \(DueText.date(followUp, today: today, locale: locale))"
        case .changeFollowUp:
            guard let followUp else { return "Follow-up cleared." }
            return "Saved. Next follow-up \(DueText.date(followUp, today: today, locale: locale))"
        case .changeRhythm:
            return rhythm.map { "\($0.title)." } ?? "No rhythm."
        case .changeEntryKind, .editEntry:
            guard let kind else { return nil }
            return "Saved as \(kind == .email ? "an" : "a") \(kind.rawValue)."
        case .deleteEntry:
            return "History entry deleted."
        case .keepPromise:
            return "Promise kept"
        case .savePerson, .saveGroup:
            return "Saved."
        case .deletePerson:
            return "Person deleted."
        case .deleteGroup:
            return "Group deleted."
        case .moveGroups:
            return nil
        case .importPeople:
            return imported == 1 ? "Imported 1 person." : "Imported \(imported) people."
        case .restoreBackup:
            return "Backup restored."
        case .spreadLatePeople:
            return spread == 1 ? "1 person has a new day" : "\(spread) people have a new day"
        }
    }
}
