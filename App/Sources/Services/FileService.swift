import AppKit
import AlliesCore
import UniformTypeIdentifiers

@MainActor
enum FileService {
    private static let csvType = UTType(filenameExtension: "csv") ?? .plainText
    private static let backupType = UTType(filenameExtension: "alliesbackup") ?? .data

    static func chooseLinkedInCSV() async -> URL? {
        await chooseFile(types: [csvType], title: "Choose LinkedIn Connections")
    }

    static func chooseBackup() async -> URL? {
        await chooseFile(types: [backupType], title: "Choose a Backup")
    }

    static func saveBackup(_ backup: Backup, today: CalendarDay) async -> URL? {
        let panel = savePanel(title: "Save a Backup", name: Backup.fileName(for: today), types: [backupType])
        guard await panel.begin() == .OK, let url = panel.url else { return nil }
        do {
            try await Task.detached(priority: .userInitiated) {
                try backup.data().write(to: url, options: .atomic)
            }.value
            restrictToOwner(url)
            return url
        } catch {
            let alert = NSAlert()
            alert.messageText = "The backup could not be saved"
            alert.informativeText = "\(error.localizedDescription) Choose another location and try again."
            alert.runModal()
            return nil
        }
    }

    static func savePeopleCSV() async -> URL? {
        await saveFile(title: "Save People", name: "People.csv", types: [csvType])
    }

    static func saveHistoryCSV() async -> URL? {
        await saveFile(title: "Save History", name: "History.csv", types: [csvType])
    }

    static func saveIntroductionsCSV() async -> URL? {
        await saveFile(title: "Save Introductions", name: "Introductions.csv", types: [csvType])
    }

    /// Backups and spreadsheets hold private details in plain text, so only the owner can read
    /// them. A disk that does not support permissions still keeps the export.
    static func restrictToOwner(_ url: URL) {
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private static func chooseFile(types: [UTType], title: String) async -> URL? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.allowedContentTypes = types
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        return await panel.begin() == .OK ? panel.url : nil
    }

    private static func saveFile(title: String, name: String, types: [UTType]) async -> URL? {
        let panel = savePanel(title: title, name: name, types: types)
        return await panel.begin() == .OK ? panel.url : nil
    }

    private static func savePanel(title: String, name: String, types: [UTType]) -> NSSavePanel {
        let panel = NSSavePanel()
        panel.title = title
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = types
        panel.canCreateDirectories = true
        return panel
    }
}
