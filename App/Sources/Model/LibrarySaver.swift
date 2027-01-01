import AlliesCore
import Foundation

/// Keeps writes in the order the owner made them. A failed write stays at the front
/// so the next change retries it before saving anything newer.
actor LibrarySaver {
    private let folder: LibraryFolder
    private let onFailure: @Sendable @MainActor (String) -> Void
    private var pending: [Library.Changes] = []

    init(folder: LibraryFolder, onFailure: @escaping @Sendable @MainActor (String) -> Void) {
        self.folder = folder
        self.onFailure = onFailure
    }

    func save(_ changes: Library.Changes) async {
        guard !changes.isEmpty else { return }
        // Only neighbours are duplicates; an older batch can legitimately come back later.
        if pending.last != changes { pending.append(changes) }
        if let message = writePending() { await onFailure(message) }
    }

    /// Used when the app closes, after its last change has been handed to the saver.
    /// A failed batch gets one more attempt; the returned words explain a second failure.
    func finish() -> String? { writePending() }

    private func writePending() -> String? {
        while !pending.isEmpty {
            let changes = pending.removeFirst()
            do {
                try folder.save(changes)
            } catch {
                pending.insert(changes, at: 0)
                return "Allies could not save to your library. \(error.localizedDescription) Check that the Allies folder in Application Support is writable."
            }
        }
        return nil
    }
}
