import AppKit
import CramCore
import UniformTypeIdentifiers

@MainActor
enum FileService {
    private static let csvType = UTType(filenameExtension: "csv") ?? .plainText
    private static let backupType = UTType(filenameExtension: "crambackup") ?? .data

    static func chooseLinkedInCSV() async -> URL? {
        await chooseFile(types: [csvType], title: "Choose a LinkedIn Connections CSV")
    }

    static func chooseBackup() async -> URL? {
        await chooseFile(types: [backupType], title: "Choose a Cram Backup")
    }

    static func saveBackup(_ backup: Backup, today: CalendarDay) async -> URL? {
        let panel = savePanel(
            title: "Save a Cram Backup", name: Backup.fileName(for: today), types: [backupType]
        )
        return await panel.begin() == .OK ? panel.url : nil
    }

    static func savePeopleCSV() async -> URL? {
        await saveFile(title: "Save People CSV", name: "People.csv", types: [csvType])
    }

    static func saveHistoryCSV() async -> URL? {
        await saveFile(title: "Save History CSV", name: "History.csv", types: [csvType])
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
