import Foundation

public enum ListDirection: Sendable {
    case up, down
}

/// The row to select after the previous selection has left the list.
public func nextListSelection(
    before: [Person.ID], after: [Person.ID], lastPosition: Int, direction: ListDirection
) -> Person.ID? {
    guard !after.isEmpty else { return nil }
    if before.indices.contains(lastPosition), after.contains(before[lastPosition]) { return before[lastPosition] }
    let index: Int
    switch direction {
    case .down: index = max(0, min(lastPosition, after.count - 1))
    case .up: index = max(0, min(lastPosition - 1, after.count - 1))
    }
    return after[index]
}
