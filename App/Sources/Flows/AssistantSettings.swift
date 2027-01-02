import AppKit
import AlliesCore
import SwiftUI

/// The Assistants section of Settings, between Reminders and Your data.
struct AssistantSettings: View {
    @Environment(AppModel.self) private var model
    @Environment(WindowState.self) private var window

    @State private var setupMessage: String?

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 14) {
            Text("Assistants").font(.sectionTitle)
            Toggle("Let assistants work with Allies", isOn: $model.assistantsEnabled)
                .toggleStyle(.switch)
                .tint(Palette.done)
            Text("An assistant such as Claude can then add people, notes, follow-ups and pictures for you. It sees names, roles, organisations and groups, never your notes or how to reach people. What it sees goes to the company that runs it. Only assistants on this Mac can connect.")
                .font(.small)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if model.assistantsEnabled {
                setup
                if !names.isEmpty { assistants }
                Button("Show what assistants added") {
                    // The sheet belongs to the main window, which the shared state opens there. It
                    // replaces no sheet that is open: an editor with unsaved words keeps the window.
                    model.showWindow?()
                    if window.sheet == nil { window.sheet = .assistantReview }
                }
                .buttonStyle(PillButtonStyle())
            }
        }
    }

    // MARK: Setting up Claude

    private var setup: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button("Set up Claude") { openBundle() }
                    .disabled(!inApplications)
                Button("Copy command for others") { copyCommand() }
            }
            .buttonStyle(PillButtonStyle())
            if let words = setupMessage ?? (inApplications ? nil : "To set up Claude, move Allies into your Applications folder first.") {
                Text(words)
                    .font(.small).foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Allies.mcpb starts the copy of Allies in Applications, so the button is off anywhere else.
    private var inApplications: Bool {
        Bundle.main.bundleURL.path == "/Applications/Allies.app"
    }

    private func openBundle() {
        setupMessage = nil
        // False when no app on this Mac opens the file.
        guard let url = Bundle.main.url(forResource: "Allies", withExtension: "mcpb"), NSWorkspace.shared.open(url)
        else {
            setupMessage = "The Claude app is not on this Mac."
            return
        }
    }

    // MARK: Another assistant

    /// The real path, quoted when it has spaces.
    private var command: String {
        let path = "\(Bundle.main.bundleURL.path)/Contents/MacOS/Allies"
        let quoted = path.contains(" ") ? "\"\(path)\"" : path
        return "\(quoted) --assistant"
    }

    private func copyCommand() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(command, forType: .string)
        setupMessage = "Copied. Paste it where the assistant asks for the command of a local MCP server."
    }

    // MARK: The assistants that have asked

    /// Everyone allowed, also from an earlier opening, and everyone that has asked since.
    private var names: [String] {
        var names = model.allowedAssistants
        for name in model.askedAssistants where !names.contains(name) { names.append(name) }
        return names
    }

    private var assistants: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(names, id: \.self) { name in
                HStack(spacing: 12) {
                    Text(name).font(.bodyText).foregroundStyle(Palette.ink)
                    Spacer(minLength: 8)
                    if model.allowedAssistants.contains(name) {
                        Button("Remove") { model.removeAssistant(name) }
                            .buttonStyle(PillButtonStyle())
                            .accessibilityLabel("Remove \(name)")
                    } else {
                        Button("Allow") { model.allowAssistant(name) }
                            .buttonStyle(PillButtonStyle())
                            .accessibilityLabel("Allow \(name)")
                    }
                }
            }
        }
    }
}
