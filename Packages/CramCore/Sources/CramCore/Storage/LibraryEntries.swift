import Foundation

extension Interaction {
    /// The entry to store after an edit: the text trimmed, empty text refused, and the type
    /// detected from the new words unless the owner has chosen one, so a corrected type
    /// survives later edits. The type also stays when the words are the same as in `stored`, as
    /// after a change of the date.
    public func preparedForSave(replacing stored: Interaction? = nil) -> Interaction? {
        var updated = self
        updated.text = updated.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !updated.text.isEmpty else { return nil }
        if !updated.kindIsChosen, updated.text != stored?.text {
            updated.kind = KindDetector.detect(updated.text)
        }
        return updated
    }
}

extension Library {
    /// Logs a note as the owner typed it: a follow-up phrase in the text sets the follow-up
    /// day, and the type is detected from the words unless the owner chose one.
    /// An ignored date leaves the note and the ordinary follow-up rules unchanged.
    public mutating func log(
        note text: String, for id: Person.ID, today: CalendarDay,
        kind: InteractionKind? = nil, ignoreFollowUp: Bool = false, now: Date
    ) {
        log(
            text, for: id, today: today,
            followUp: ignoreFollowUp ? nil : FollowUpParser.parse(text, today: today)?.day,
            kind: kind ?? KindDetector.detect(text), now: now, kindIsChosen: kind != nil
        )
    }

    /// Corrects the type of one history entry. The corrected type counts as chosen, so editing
    /// the text later never changes it again.
    public mutating func setKind(
        _ kind: InteractionKind, interaction: Interaction.ID, for personID: Person.ID, now: Date
    ) {
        guard var updated = person(personID),
              let entry = updated.history.first(where: { $0.id == interaction })
        else { return }
        var changed = entry
        changed.kind = kind
        changed.kindIsChosen = true
        updated.record(changed)
        put(updated, now: now)
    }

    /// Replaces one history entry with its edited version. Unknown people and entries are ignored.
    public mutating func save(_ entry: Interaction, for personID: Person.ID, now: Date) {
        guard var updated = person(personID),
              updated.history.contains(where: { $0.id == entry.id })
        else { return }
        updated.record(entry)
        put(updated, now: now)
    }

    /// Removes a family member and the reciprocal link held by its contact. Both records change
    /// together, so saving and undo treat the removal as one step.
    public mutating func removeFamilyMember(_ memberID: FamilyMember.ID, owner: Person.ID, now: Date) {
        guard var record = person(owner),
              let member = record.family.first(where: { $0.id == memberID })
        else { return }
        let contactID = member.personID
        record.family.removeAll { $0.id == memberID }
        put(record, now: now)
        guard let contactID, let contact = person(contactID) else { return }
        var updated = contact
        updated.family.removeAll { $0.personID == owner }
        put(updated, now: now)
    }

    /// Deletes one history entry. Unknown people and entries are ignored.
    public mutating func deleteInteraction(_ interaction: Interaction.ID, for personID: Person.ID, now: Date) {
        guard var updated = person(personID),
              updated.history.contains(where: { $0.id == interaction })
        else { return }
        updated.removeInteraction(interaction)
        put(updated, now: now)
    }
}
