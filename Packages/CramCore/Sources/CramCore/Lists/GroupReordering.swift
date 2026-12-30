import Foundation

/// Moving a group to another group's position works in either direction.
public func reorderedGroupIDs(
    _ ids: [PersonGroup.ID], dragged: PersonGroup.ID, over: PersonGroup.ID
) -> [PersonGroup.ID] {
    guard dragged != over,
          let source = ids.firstIndex(of: dragged),
          let target = ids.firstIndex(of: over) else { return ids }
    var reordered = ids
    let moved = reordered.remove(at: source)
    reordered.insert(moved, at: target)
    return reordered
}
