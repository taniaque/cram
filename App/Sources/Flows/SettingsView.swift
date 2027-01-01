import AppKit
import CramCore
import SwiftUI

private enum ExportKind {
    case people, history, introductions
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    @State private var runningJobs = 0
    @State private var restoreBackup: Backup?
    @State private var showingRestore = false
    @State private var backupMessage: String?
    /// Only the snapshots ask for this: Settings opens scrolled to the Assistants section.
    private let scrollToAssistants: Bool

    init(scrollToAssistants: Bool = false) {
        self.scrollToAssistants = scrollToAssistants
    }

    var body: some View {
        @Bindable var model = model
        @Bindable var shortcut = GlobalShortcut.shared
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 32) {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Reminders").font(.sectionTitle)
                            Toggle("Reminders for follow-ups and birthdays", isOn: $model.remindersEnabled)
                                .toggleStyle(.switch)
                                .tint(Palette.done)
                            HStack {
                                Text("Remind me at").font(.bodyText)
                                Picker("Remind me at", selection: $model.reminderHour) {
                                    ForEach(0..<24, id: \.self) { hour in
                                        Text(String(format: "%02d:00", hour)).tag(hour)
                                    }
                                }
                                .labelsHidden()
                                .fixedSize()
                                .disabled(!model.remindersEnabled)
                            }
                            Text(model.reminderStatus)
                                .font(.small)
                                .foregroundStyle(Palette.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("If notifications are off on this Mac, Cram still shows every follow-up in the app.")
                                .font(.small)
                                .foregroundStyle(Palette.secondary)
                            Button("Open Notification Settings") { openNotificationSettings() }
                                .buttonStyle(PillButtonStyle())
                        }
                        Divider()
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Quick note from any app").font(.sectionTitle)
                            Picker("Shortcut for a quick note", selection: $shortcut.choice) {
                                ForEach(QuickNoteShortcut.allCases, id: \.self) { Text($0.title).tag($0) }
                            }
                            .labelsHidden()
                            .fixedSize()
                            if shortcut.isTaken {
                                Text("Another app uses this shortcut. Choose a different one.")
                                    .font(.small)
                                    .foregroundStyle(Palette.secondary)
                            } else if shortcut.choice != .off {
                                Text("Works while Cram is open.")
                                    .font(.small)
                                    .foregroundStyle(Palette.secondary)
                            }
                        }
                        Divider()
                            .id("assistants")
                        AssistantSettings()
                        Divider()
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Your data").font(.sectionTitle)
                            dataRow("Back up everything", detail: "Save people, groups, notes and history in one file.") {
                                backUp()
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                Button("Restore a backup") { restore() }
                                    .buttonStyle(PillButtonStyle())
                                    .disabled(runningJobs > 0)
                                Text("People and groups from the backup are added, and anyone you deleted since then comes back. Where someone is in both, the newer version stays.")
                                    .font(.small)
                                    .foregroundStyle(Palette.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            dataRow("Export people", detail: "Save your people as a spreadsheet.") {
                                export(.people)
                            }
                            dataRow("Export history", detail: "Save every note as a spreadsheet.") {
                                export(.history)
                            }
                            dataRow("Export introductions", detail: "Who introduced whom, and when.") {
                                export(.introductions)
                            }
                            Text("These files are not locked. Anyone who has them can read your notes.")
                                .font(.small)
                                .foregroundStyle(Palette.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button("Show in Finder") { showData() }
                                .buttonStyle(PillButtonStyle())
                                .disabled(runningJobs > 0)
                        }
                        Text(model.assistantsEnabled
                            ? "Cram has no account and no server. Your people stay on this Mac, except for what an assistant sees."
                            : "Cram has no account and no server. Your people stay on this Mac.")
                            .font(.bodyText)
                            .foregroundStyle(Palette.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if runningJobs > 0 {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("Working…").font(.small).foregroundStyle(Palette.secondary)
                            }
                        }
                        if let backupMessage {
                            Text(backupMessage)
                                .font(.bodyText)
                                .foregroundStyle(Palette.doneText)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityLabel("Backup saved")
                        }
                    }
                    .padding(24)
                }
                .onAppear {
                    if scrollToAssistants { proxy.scrollTo("assistants", anchor: .top) }
                }
            }
        }
        .frame(width: 460, height: 600)
        .background(Palette.background)
        // Escape reaches a shortcut wherever the keyboard is, and onExitCommand only a focused view.
        .background {
            Button("Close") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
        }
        .confirmationDialog("Restore this backup?", isPresented: $showingRestore, titleVisibility: .visible) {
            Button("Restore backup") {
                if let restoreBackup { model.restore(restoreBackup) }
                restoreBackup = nil
            }
            Button("Cancel", role: .cancel) { restoreBackup = nil }
        } message: {
            Text("People and groups from the backup are added, and anyone you deleted since then comes back. Where someone is in both, the newer version stays.")
        }
    }

    private func dataRow(_ title: String, detail: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(title, action: action)
                .buttonStyle(PillButtonStyle())
                .disabled(runningJobs > 0)
            Text(detail).font(.small).foregroundStyle(Palette.secondary)
        }
    }

    private func backUp() {
        guard model.canExport() else { return }
        runningJobs += 1
        backupMessage = nil
        let people = model.library.allPeople
        let groups = model.library.allGroups
        let today = model.today
        Task {
            defer { runningJobs -= 1 }
            let backup = await Task.detached(priority: .userInitiated) {
                Backup(created: Date(), people: people, groups: groups)
            }.value
            if let url = await FileService.saveBackup(backup, today: today) {
                backupMessage = "Backed up everything to \(url.lastPathComponent)."
            }
        }
    }

    private func restore() {
        runningJobs += 1
        Task {
            defer { runningJobs -= 1 }
            do {
                guard let url = await FileService.chooseBackup() else { return }
                let backup = try await Task.detached(priority: .userInitiated) {
                    try Backup(data: Data(contentsOf: url))
                }.value
                restoreBackup = backup
                showingRestore = true
            } catch let error as BackupError {
                model.alert = AppAlert(title: "The backup could not be read", message: error.localizedDescription)
            } catch {
                model.alert = AppAlert(title: "The backup could not be read", message: "The file could not be read. Choose a Cram backup file ending in .crambackup. Your library has not changed.")
            }
        }
    }

    private func export(_ kind: ExportKind) {
        guard model.canExport() else { return }
        runningJobs += 1
        let people = model.library.people
        let groups = model.library.groups
        Task {
            defer { runningJobs -= 1 }
            do {
                let url: URL?
                switch kind {
                case .people: url = await FileService.savePeopleCSV()
                case .history: url = await FileService.saveHistoryCSV()
                case .introductions: url = await FileService.saveIntroductionsCSV()
                }
                guard let url else { return }
                try await Task.detached(priority: .userInitiated) {
                    let text: String
                    switch kind {
                    case .people: text = CSVExport.people(people, groups: groups)
                    case .history: text = CSVExport.history(people)
                    case .introductions: text = CSVExport.introductions(people)
                    }
                    try Data(text.utf8).write(to: url, options: .atomic)
                }.value
                FileService.restrictToOwner(url)
            } catch {
                model.alert = AppAlert(title: "The spreadsheet was not saved", message: error.localizedDescription)
            }
        }
    }

    private func showData() {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            model.alert = AppAlert(title: "Your data folder could not be found", message: "Cram could not find Application Support on this Mac.")
            return
        }
        let folder = support.appendingPathComponent("Cram", isDirectory: true)
            .appendingPathComponent("Library", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            NSWorkspace.shared.activateFileViewerSelecting([folder])
        } catch {
            model.alert = AppAlert(title: "Your data folder could not be opened", message: error.localizedDescription)
        }
    }

    private func openNotificationSettings() {
        let query = Bundle.main.bundleIdentifier.map { "?\($0)" } ?? ""
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications\(query)") {
            NSWorkspace.shared.open(url)
        }
    }
}
