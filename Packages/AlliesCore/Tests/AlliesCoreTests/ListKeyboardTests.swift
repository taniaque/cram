import Foundation
import Testing
import AlliesCore

@Test func nextSelectionTakesThePlaceOfARemovedRow() {
    let ids = [UUID(), UUID(), UUID(), UUID()]
    #expect(nextListSelection(before: ids, after: [ids[0], ids[2], ids[3]], lastPosition: 1, direction: .down) == ids[2])
    #expect(nextListSelection(before: ids, after: [ids[0], ids[2], ids[3]], lastPosition: 1, direction: .up) == ids[0])
}

@Test func nextSelectionHandlesRemovedFirstAndLastRows() {
    let ids = [UUID(), UUID(), UUID()]
    #expect(nextListSelection(before: ids, after: [ids[1], ids[2]], lastPosition: 0, direction: .down) == ids[1])
    #expect(nextListSelection(before: ids, after: [ids[1], ids[2]], lastPosition: 0, direction: .up) == ids[1])
    #expect(nextListSelection(before: ids, after: [ids[0], ids[1]], lastPosition: 2, direction: .down) == ids[1])
    #expect(nextListSelection(before: ids, after: [ids[0], ids[1]], lastPosition: 2, direction: .up) == ids[1])
}

@Test func nextSelectionHandlesAnEmptyListAndAnUnselectedList() {
    let ids = [UUID(), UUID()]
    #expect(nextListSelection(before: [], after: [], lastPosition: -1, direction: .down) == nil)
    #expect(nextListSelection(before: ids, after: [], lastPosition: 0, direction: .up) == nil)
    #expect(nextListSelection(before: [], after: ids, lastPosition: -1, direction: .down) == ids[0])
    #expect(nextListSelection(before: [], after: ids, lastPosition: -1, direction: .up) == ids[0])
}

@Test func nextSelectionKeepsARowThatStillExists() {
    let ids = [UUID(), UUID(), UUID()]
    #expect(nextListSelection(before: ids, after: ids, lastPosition: 1, direction: .down) == ids[1])
}

@Test func groupsMoveUpAndDownOntoTheTargetsPosition() {
    let ids = [UUID(), UUID(), UUID()]
    #expect(reorderedGroupIDs(ids, dragged: ids[0], over: ids[2]) == [ids[1], ids[2], ids[0]])
    #expect(reorderedGroupIDs(ids, dragged: ids[2], over: ids[0]) == [ids[2], ids[0], ids[1]])
    #expect(reorderedGroupIDs(ids, dragged: ids[1], over: ids[2]) == [ids[0], ids[2], ids[1]])
    #expect(reorderedGroupIDs(ids, dragged: ids[0], over: ids[1]) == [ids[1], ids[0], ids[2]])
}

@Test func droppingAGroupOnItselfOrAnUnknownGroupChangesNothing() {
    let ids = [UUID(), UUID()]
    let missing = UUID()
    #expect(reorderedGroupIDs(ids, dragged: ids[0], over: ids[0]) == ids)
    #expect(reorderedGroupIDs(ids, dragged: missing, over: ids[1]) == ids)
    #expect(reorderedGroupIDs(ids, dragged: ids[0], over: missing) == ids)
    #expect(reorderedGroupIDs([], dragged: ids[0], over: ids[1]) == [])
}
