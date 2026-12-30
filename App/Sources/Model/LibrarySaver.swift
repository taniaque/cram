import CramCore
import Foundation

/// Keeps writes in the order the owner made them. A failed write stays at the front
/// so the next change retries it before saving anything newer.
actor LibrarySaver {
    private let folder: LibraryFolder
    private let onFailure: @Sendable @MainActor (String) -> Void
    private var pending: [Library.Changes] = []
    private var writer: Task<Void, Never>?

    init(folder: LibraryFolder, onFailure: @escaping @Sendable @MainActor (String) -> Void) {
        self.folder = folder
        self.onFailure = onFailure
    }

    func save(_ changes: Library.Changes) {
        guard !changes.isEmpty else { return }
        pending.append(changes)
        if writer == nil {
            writer = Task { await self.writePending() }
        }
    }

    /// Used when the app closes, after its last change has been handed to the saver.
    func finish() async {
        await writer?.value
    }

    private func writePending() async {
        while !pending.isEmpty {
            let changes = pending.removeFirst()
            do {
                for person in changes.people { try folder.save(person) }
                for group in changes.groups { try folder.save(group) }
            } catch {
                pending.insert(changes, at: 0)
                await onFailure("Cram could not save to your library. \(error.localizedDescription) Check that the Cram folder in Application Support is writable. Cram will try again with your next change.")
                writer = nil
                if !pending.isEmpty {
                    writer = Task { await self.writePending() }
                }
                return
            }
        }
        writer = nil
    }
}
