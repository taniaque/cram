import CramCore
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

    func save(_ changes: Library.Changes) async -> String? {
        guard !changes.isEmpty else { return nil }
        // Only neighbours are duplicates; an older batch can legitimately come back later.
        if pending.last != changes { pending.append(changes) }
        return await writePending()
    }

    /// Used when the app closes, after its last change has been handed to the saver.
    /// A failed batch gets one more attempt; the returned words explain a second failure.
    func finish() async -> String? {
        guard !pending.isEmpty else { return nil }
        return await writePending()
    }

    private func writePending() async -> String? {
        while !pending.isEmpty {
            let changes = pending.removeFirst()
            do {
                for person in changes.people { try folder.save(person) }
                for group in changes.groups { try folder.save(group) }
            } catch {
                pending.insert(changes, at: 0)
                let message = "Cram could not save to your library. \(error.localizedDescription) Check that the Cram folder in Application Support is writable."
                await onFailure(message)
                return message
            }
        }
        return nil
    }
}
