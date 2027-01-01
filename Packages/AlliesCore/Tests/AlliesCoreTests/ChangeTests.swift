import Foundation
import Testing
@testable import AlliesCore

private let today = CalendarDay("2027-01-10")!
private let british = Locale(identifier: "en_GB")

@Test func everyChangeHasTheNameTheUndoMenuShows() {
    let names: [(Change, String)] = [
        (.gotInTouch, "Got in touch"),
        (.addEntry, "Add history entry"),
        (.changeFollowUp, "Change follow-up"),
        (.changeRhythm, "Rhythm"),
        (.changeEntryKind, "Change history type"),
        (.markNoReply, "No reply"),
        (.markReplied, "They replied"),
        (.editEntry, "Edit history entry"),
        (.keepPromise, "Keep promise"),
        (.deleteEntry, "Delete history entry"),
        (.savePerson, "Save person"),
        (.saveGroup, "Save group"),
        (.deletePerson, "Delete person"),
        (.deleteGroup, "Delete group"),
        (.moveGroups, "Move groups"),
        (.importPeople, "Import people"),
        (.restoreBackup, "Restore backup"),
        (.addPictures, "Add pictures"),
        (.takeBack, "Take back"),
    ]
    for (change, name) in names {
        #expect(change.actionName == name)
    }
}

@Test func gettingInTouchAndLoggingANotePointAtTheNextFollowUp() {
    let followUp = CalendarDay("2027-02-10")!
    #expect(Change.gotInTouch.notice(today: today, followUp: followUp, locale: british) == "Saved. Next follow-up 10 Feb")
    #expect(Change.addEntry.notice(today: today, followUp: followUp, locale: british) == "Saved. Next follow-up 10 Feb")
    // A follow-up in another year shows the year.
    let nextYear = CalendarDay("2028-02-10")!
    #expect(Change.addEntry.notice(today: today, followUp: nextYear, locale: british) == "Saved. Next follow-up 10 Feb 2028")
    // With no follow-up there is nothing to point at.
    #expect(Change.gotInTouch.notice(today: today, locale: british) == "Saved.")
    #expect(Change.addEntry.notice(today: today, locale: british) == "Saved.")
}

@Test func aNoteThatStandsOnOtherPagesNamesThem() {
    let followUp = CalendarDay("2027-02-10")!
    #expect(Change.addEntry.notice(today: today, alsoOn: ["Jonas Lindqvist"], locale: british)
        == "Saved, also on Jonas Lindqvist’s page.")
    #expect(Change.addEntry.notice(today: today, followUp: followUp, alsoOn: ["Jonas", "Mei", "Rafael"], locale: british)
        == "Saved, also on the pages of Jonas, Mei and Rafael. Next follow-up 10 Feb")
}

@Test func changingAFollowUpSaysWhatItBecame() {
    #expect(Change.changeFollowUp.notice(today: today, locale: british) == "Follow-up cleared.")
    let followUp = CalendarDay("2027-01-17")!
    #expect(Change.changeFollowUp.notice(today: today, followUp: followUp, locale: british) == "Saved. Next follow-up 17 Jan")
}

@Test func changingARhythmSaysWhatItBecame() {
    #expect(Change.changeRhythm.notice(today: today, rhythm: Rhythm(count: 3, unit: .months)) == "Every 3 months.")
    #expect(Change.changeRhythm.notice(today: today, rhythm: Rhythm(count: 1, unit: .weeks)) == "Every week.")
    #expect(Change.changeRhythm.notice(today: today) == "No rhythm.")
}

@Test func aCorrectedTypeIsSaidWithItsArticle() {
    #expect(Change.changeEntryKind.notice(today: today, kind: .email) == "Saved as an email.")
    #expect(Change.changeEntryKind.notice(today: today, kind: .call) == "Saved as a call.")
    #expect(Change.changeEntryKind.notice(today: today, kind: .meal) == "Saved as a meal.")
    #expect(Change.changeEntryKind.notice(today: today, kind: .meeting) == "Saved as a meeting.")
    #expect(Change.changeEntryKind.notice(today: today, kind: .note) == "Saved as a note.")
}

@Test func anEditedEntrySaysTheTypeItWasSavedAs() {
    #expect(Change.editEntry.notice(today: today, kind: .email) == "Saved as an email.")
    #expect(Change.editEntry.notice(today: today, kind: .call) == "Saved as a call.")
    #expect(Change.editEntry.notice(today: today, kind: .note) == "Saved as a note.")
}

@Test func deletionsSavesAndRestoresSayTheirPiece() {
    #expect(Change.deleteEntry.notice(today: today) == "History entry deleted.")
    #expect(Change.keepPromise.notice(today: today) == "Promise kept")
    #expect(Change.savePerson.notice(today: today) == "Saved.")
    #expect(Change.saveGroup.notice(today: today) == "Saved.")
    #expect(Change.deletePerson.notice(today: today) == "Person deleted.")
    #expect(Change.deleteGroup.notice(today: today) == "Group deleted.")
    #expect(Change.restoreBackup.notice(today: today) == "Backup restored.")
}

@Test func movingGroupsSaysNothingAfterwards() {
    #expect(Change.moveGroups.notice(today: today) == nil)
}

@Test func stoppingAndRestartingSuggestionsSayTheirPiece() {
    #expect(Change.stopSuggesting.actionName == "Don’t suggest")
    #expect(Change.stopSuggesting.notice(today: today) == "Not suggested any more.")
    #expect(Change.suggestAgain.actionName == "Suggest again")
    #expect(Change.suggestAgain.notice(today: today) == "Suggested again.")
}

@Test func hidingFromAndShowingToAssistantsSayTheirPiece() {
    #expect(Change.hideFromAssistants.actionName == "Hide from assistants")
    #expect(Change.hideFromAssistants.notice(today: today) == "Hidden from assistants.")
    #expect(Change.showToAssistants.actionName == "Show to assistants")
    #expect(Change.showToAssistants.notice(today: today) == "Assistants can find them again.")
}

@Test func markingNoReplyAndRepliedSayTheirPiece() {
    #expect(Change.markNoReply.notice(today: today) == "Marked as no reply.")
    #expect(Change.markReplied.notice(today: today) == "Marked as replied.")
}

@Test func anAssistantChangeNamesTheAssistantAndSaysNothingOfItsOwn() {
    #expect(Change.byAssistant("Claude").actionName == "Claude’s change")
    #expect(Change.byAssistant("Claude Code").actionName == "Claude Code’s change")
    #expect(Change.byAssistant("Claude").notice(today: today) == nil)
}

@Test func addingPicturesCountsOneAndMany() {
    #expect(Change.addPictures.actionName == "Add pictures")
    #expect(Change.addPictures.notice(today: today, pictures: 1) == "Added 1 picture.")
    #expect(Change.addPictures.notice(today: today, pictures: 12) == "Added 12 pictures.")
}

@Test func takingBackSaysItsPiece() {
    #expect(Change.takeBack.actionName == "Take back")
    #expect(Change.takeBack.notice(today: today) == "Taken back.")
}

@Test func anImportCountsOnePersonAndMany() {
    #expect(Change.importPeople.notice(today: today, imported: 1) == "Imported 1 person.")
    #expect(Change.importPeople.notice(today: today, imported: 2) == "Imported 2 people.")
    #expect(Change.importPeople.notice(today: today, imported: 0) == "Imported 0 people.")
}

@Test func anImportThatOnlyUpdatesPeopleSaysSo() {
    #expect(Change.importPeople.notice(today: today, imported: 0, updated: 50) == "Updated 50 people.")
    #expect(Change.importPeople.notice(today: today, imported: 0, updated: 1) == "Updated 1 person.")
    #expect(Change.importPeople.notice(today: today, imported: 3, updated: 50) == "Imported 3 people and updated 50.")
    #expect(Change.importPeople.notice(today: today, imported: 1, updated: 1) == "Imported 1 person and updated 1.")
    #expect(Change.importPeople.notice(today: today, imported: 0, updated: 0) == "Imported 0 people.")
}
