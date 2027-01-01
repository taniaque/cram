import Foundation

/// A change the owner makes to the library. Each case carries the name it gets in the Undo menu
/// and the words shown once it is saved, so the menu and the notices cannot drift apart.
public enum Change: Sendable {
    case gotInTouch
    case addEntry
    case changeFollowUp
    case changeRhythm
    case stopSuggesting
    case suggestAgain
    case hideFromAssistants
    case showToAssistants
    case changeEntryKind
    case markNoReply
    case markReplied
    case editEntry
    case keepPromise
    case deleteEntry
    case savePerson
    case removeFamilyMember
    case saveGroup
    case deletePerson
    case deleteGroup
    case moveGroups
    case importPeople
    case restoreBackup
    case spreadLatePeople
    /// One call an assistant made, named by the assistant, so undo says who did it.
    case byAssistant(String)
    case addPictures
    case takeBack

    /// The name in the Undo menu, as in "Undo Got in touch".
    public var actionName: String {
        switch self {
        case .gotInTouch: return "Got in touch"
        case .addEntry: return "Add history entry"
        case .changeFollowUp: return "Change follow-up"
        case .changeRhythm: return "Rhythm"
        case .stopSuggesting: return "Don’t suggest"
        case .suggestAgain: return "Suggest again"
        case .hideFromAssistants: return "Hide from assistants"
        case .showToAssistants: return "Show to assistants"
        case .changeEntryKind: return "Change history type"
        case .markNoReply: return "No reply"
        case .markReplied: return "They replied"
        case .editEntry: return "Edit history entry"
        case .keepPromise: return "Keep promise"
        case .deleteEntry: return "Delete history entry"
        case .savePerson: return "Save person"
        case .removeFamilyMember: return "Remove family member"
        case .saveGroup: return "Save group"
        case .deletePerson: return "Delete person"
        case .deleteGroup: return "Delete group"
        case .moveGroups: return "Move groups"
        case .importPeople: return "Import people"
        case .restoreBackup: return "Restore backup"
        case .spreadLatePeople: return "Spread out people waiting"
        case .byAssistant(let assistant): return "\(assistant)’s change"
        case .addPictures: return "Add pictures"
        case .takeBack: return "Take back"
        }
    }

    /// The words shown once the change is saved, or nil when the change says nothing, as moving
    /// groups does. `followUp` is the person's next follow-up after the change, `rhythm` their
    /// rhythm, `kind` the type of a history entry, `imported` and `updated` how many people an import added and changed,
    /// `spread` how many people waiting were given a new day, and `alsoOn` on whose pages a new
    /// entry stands besides the one where it was written, and `pictures` how many pictures were put
    /// on their people.
    public func notice(
        today: CalendarDay, followUp: CalendarDay? = nil, rhythm: Rhythm? = nil,
        kind: InteractionKind? = nil, imported: Int = 0, updated: Int = 0,
        spread: Int = 0, alsoOn: [String] = [], pictures: Int = 0, locale: Locale = DueText.english
    ) -> String? {
        switch self {
        case .gotInTouch, .addEntry:
            let saved = "Saved\(Self.also(on: alsoOn))."
            guard let followUp else { return saved }
            return "\(saved) Next follow-up \(DueText.date(followUp, today: today, locale: locale))"
        case .changeFollowUp:
            guard let followUp else { return "Follow-up cleared." }
            return "Saved. Next follow-up \(DueText.date(followUp, today: today, locale: locale))"
        case .changeRhythm:
            return rhythm.map { "\($0.title)." } ?? "No rhythm."
        case .stopSuggesting:
            return "Not suggested any more."
        case .suggestAgain:
            return "Suggested again."
        case .hideFromAssistants:
            return "Hidden from assistants."
        case .showToAssistants:
            return "Assistants can find them again."
        case .changeEntryKind, .editEntry:
            guard let kind else { return nil }
            return "Saved as \(kind == .email ? "an" : "a") \(kind.rawValue)."
        case .markNoReply:
            return "Marked as no reply."
        case .markReplied:
            return "Marked as replied."
        case .deleteEntry:
            return "History entry deleted."
        case .keepPromise:
            return "Promise kept"
        case .savePerson, .saveGroup, .removeFamilyMember:
            return "Saved."
        case .deletePerson:
            return "Person deleted."
        case .deleteGroup:
            return "Group deleted."
        case .moveGroups:
            return nil
        case .importPeople:
            let added = imported == 1 ? "Imported 1 person" : "Imported \(imported) people"
            guard updated > 0 else { return added + "." }
            if imported > 0 { return "\(added) and updated \(updated)." }
            return updated == 1 ? "Updated 1 person." : "Updated \(updated) people."
        case .restoreBackup:
            return "Backup restored."
        case .spreadLatePeople:
            return spread == 1 ? "1 person has a new day" : "\(spread) people have a new day"
        case .byAssistant:
            // The app says what the assistant did, with the person's name, where it happened.
            return nil
        case .addPictures:
            return pictures == 1 ? "Added 1 picture." : "Added \(pictures) pictures."
        case .takeBack:
            return "Taken back."
        }
    }

    /// ", also on Jonas Lindqvist’s page", or ", also on the pages of Jonas Lindqvist and Mei Tanaka".
    public static func also(on names: [String]) -> String {
        guard let last = names.last else { return "" }
        if names.count == 1 { return ", also on \(last)’s page" }
        return ", also on the pages of \(names.dropLast().joined(separator: ", ")) and \(last)"
    }
}
