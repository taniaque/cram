import AppKit
import CramCore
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
            Toggle("Let assistants work with Cram", isOn: $model.assistantsEnabled)
                .toggleStyle(.switch)
                .tint(Palette.done)
            Text("An assistant such as Claude can then add people, notes, follow-ups and pictures for you. It sees names, roles, organisations and groups, never your notes or how to reach people. What it sees goes to the company that runs it. Only assistants on this Mac can connect.")
                .font(.small)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if model.assistantsEnabled {
                setup
                otherAssistant
                assistants
                Button("Show what assistants added") {
                    // The sheet belongs to the main window, which the shared state opens there.
                    model.showWindow?()
                    window.sheet = .assistantReview
                }
                    .buttonStyle(PillButtonStyle())
            }
        }
    }

    // MARK: Setting up Claude

    private var setup: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button("Set up Claude") { openBundle() }
                .buttonStyle(PillButtonStyle())
                .disabled(!inApplications)
            if !inApplications {
                Text("Move Cram into your Applications folder first.")
                    .font(.small).foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let setupMessage {
                Text(setupMessage)
                    .font(.small).foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Cram.mcpb starts the copy of Cram in Applications, so the button is off anywhere else.
    private var inApplications: Bool {
        Bundle.main.bundleURL.path.hasPrefix("/Applications/")
    }

    private func openBundle() {
        setupMessage = nil
        guard let url = Bundle.main.url(forResource: "Cram", withExtension: "mcpb") else {
            setupMessage = "The Claude app is not on this Mac."
            return
        }
        // False when no app on this Mac opens the file.
        if !NSWorkspace.shared.open(url) {
            setupMessage = "The Claude app is not on this Mac."
        }
    }

    // MARK: Another assistant

    private var otherAssistant: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("For another assistant").font(.bodyStrong)
            Button("Copy command") { copyCommand() }
                .buttonStyle(PillButtonStyle())
        }
    }

    /// The real path, quoted when it has spaces.
    private var command: String {
        let path = "\(Bundle.main.bundleURL.path)/Contents/MacOS/Cram"
        let quoted = path.contains(" ") ? "\"\(path)\"" : path
        return "\(quoted) --assistant"
    }

    private func copyCommand() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(command, forType: .string)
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
