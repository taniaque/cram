import AppKit
import CramCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage(QuickNoteShortcut.defaultsKey) private var shortcutChoice = QuickNoteShortcut.default.rawValue
    @State private var shortcutFailed = GlobalShortcut.shared.failed

    @State private var busy = false
    @State private var restoreBackup: Backup?
    @State private var showingRestore = false
    @State private var backupMessage: String?

    init() {}

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Text("Settings").font(.composerTitle)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(DoneButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Quick note from any app").font(.sectionTitle)
                        Picker("Shortcut", selection: $shortcutChoice) {
                            ForEach(QuickNoteShortcut.allCases) { choice in
                                Text(choice.title).tag(choice.storedValue)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                        .onChange(of: shortcutChoice) {
                            GlobalShortcut.shared.register()
                            shortcutFailed = GlobalShortcut.shared.failed
                        }
                        Text("Works while Cram is open.")
                            .font(.small)
                            .foregroundStyle(Palette.secondary)
                        if shortcutFailed {
                            Text("That shortcut is already in use.")
                                .font(.small)
                                .foregroundStyle(Palette.secondary)
                        }
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Reminders").font(.sectionTitle)
                        Toggle("Follow-up reminders", isOn: $model.remindersEnabled)
                            .toggleStyle(.switch)
                            .tint(Palette.done)
                        HStack {
                            Text("At").font(.bodyText)
                            Picker("Hour", selection: $model.reminderHour) {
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
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Your data").font(.sectionTitle)
                        dataRow("Back up everything", detail: "Save people, groups, notes and history in one file.") {
                            backUp()
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Button("Restore a backup") { restore() }
                                .buttonStyle(PillButtonStyle())
                                .disabled(busy)
                            Text("Adds people and groups from a backup. If the same record is in both places, the newer one wins. Nothing is removed.")
                                .font(.small)
                                .foregroundStyle(Palette.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        dataRow("Export people", detail: "Save your people as a spreadsheet.") {
                            export(history: false)
                        }
                        dataRow("Export history", detail: "Save every note as a spreadsheet.") {
                            export(history: true)
                        }
                        Button("Show in Finder") { showData() }
                            .buttonStyle(PillButtonStyle())
                    }
                    Text("Cram has no account and no server. Your people stay on this Mac.")
                        .font(.bodyText)
                        .foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if busy {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Working…").font(.small).foregroundStyle(Palette.secondary)
                        }
                    }
                    if let backupMessage {
                        Text(backupMessage)
                            .font(.bodyText)
                            .foregroundStyle(Palette.done)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel("Backup saved")
                    }
                }
                .padding(24)
            }
            .scrollIndicators(.visible)
        }
        .frame(width: 460)
        .background(Palette.background)
        .confirmationDialog("Restore this backup?", isPresented: $showingRestore, titleVisibility: .visible) {
            Button("Restore backup") {
                if let restoreBackup { model.restore(restoreBackup) }
                restoreBackup = nil
            }
            Button("Cancel", role: .cancel) { restoreBackup = nil }
        } message: {
            Text("People and groups will be added to Cram. Where the same record is already here, the newer copy wins. Nothing will be removed.")
        }
    }

    private func dataRow(_ title: String, detail: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(title, action: action)
                .buttonStyle(PillButtonStyle())
                .disabled(busy)
            Text(detail).font(.small).foregroundStyle(Palette.secondary)
        }
    }

    private func backUp() {
        busy = true
        backupMessage = nil
        Task {
            defer { busy = false }
            if let url = await FileService.saveBackup(model.makeBackup(), today: model.today) {
                backupMessage = "Backed up everything to \(url.lastPathComponent)."
            }
        }
    }

    private func restore() {
        busy = true
        Task {
            defer { busy = false }
            do {
                guard let url = await FileService.chooseBackup() else { return }
                let backup = try await Task.detached(priority: .userInitiated) {
                    try Backup(data: Data(contentsOf: url))
                }.value
                restoreBackup = backup
                showingRestore = true
            } catch {
                model.alert = AppAlert(title: "The backup could not be read", message: "Choose a Cram backup file ending in .crambackup. Your library has not changed.")
            }
        }
    }

    private func export(history: Bool) {
        busy = true
        let people = model.library.people
        let groups = model.library.groups
        Task {
            defer { busy = false }
            do {
                let url = history ? await FileService.saveHistoryCSV() : await FileService.savePeopleCSV()
                guard let url else { return }
                try await Task.detached(priority: .userInitiated) {
                    let text = history ? CSVExport.history(people) : CSVExport.people(people, groups: groups)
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
