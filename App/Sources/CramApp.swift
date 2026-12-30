import AppKit
import SwiftUI

@main
struct CramApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var window = WindowState(keepsDrafts: !CommandLine.arguments.contains("--sample"))

    var body: some Scene {
        Window("Cram", id: "main") {
            MainWindowView()
                .environment(appDelegate.model)
                .environment(window)
                .frame(minWidth: 960, minHeight: 600)
                // The columns reach up beside the window buttons; there is no separate title bar.
                .ignoresSafeArea(.container, edges: .top)
                .onAppear { appDelegate.window = window }
                .task {
                    keepWindowOnScreen()
                    await Snapshots.takeIfRequested()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 760)
        .windowResizability(.contentMinSize)
        .commands {
            ScreenCommands(model: appDelegate.model, window: window)
        }

        Settings {
            SettingsView()
                .environment(appDelegate.model)
        }
    }

    /// The first size suits most screens. On a small one the window would reach past the edges.
    private func keepWindowOnScreen() {
        for window in NSApp.windows where window.canBecomeMain {
            guard let area = (window.screen ?? NSScreen.main)?.visibleFrame else { continue }
            var frame = window.frame
            frame.size.width = min(frame.width, area.width)
            frame.size.height = min(frame.height, area.height)
            frame.origin.x = max(area.minX, min(frame.minX, area.maxX - frame.width))
            frame.origin.y = max(area.minY, min(frame.minY, area.maxY - frame.height))
            if frame != window.frame { window.setFrame(frame, display: true) }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel.live()
    weak var window: WindowState?

    func applicationDidBecomeActive(_ notification: Notification) {
        model.applicationDidBecomeActive()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if let window, window.sheetHasUnsavedChanges {
            guard window.quitsAfterDiscard else {
                window.requestDiscard()
                return .terminateCancel
            }
            window.quitsAfterDiscard = false
        }
        // Whatever is still being typed joins the last save.
        NotificationCenter.default.post(name: .cramWillQuit, object: window)
        Task { @MainActor in
            var failure = await model.finishSaving()
            while let message = failure {
                let alert = NSAlert()
                alert.messageText = "Your last changes are not saved"
                alert.informativeText = message
                // The first button is the default, so Return tries again.
                alert.addButton(withTitle: "Try Again")
                alert.addButton(withTitle: "Quit Anyway")
                alert.addButton(withTitle: "Cancel")
                switch alert.runModal() {
                case .alertFirstButtonReturn:
                    failure = await model.finishSaving()
                case .alertSecondButtonReturn:
                    NSApplication.shared.reply(toApplicationShouldTerminate: true)
                    return
                default:
                    NSApplication.shared.reply(toApplicationShouldTerminate: false)
                    return
                }
            }
            NSApplication.shared.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

extension Notification.Name {
    /// Posted before the last save, while a change can still be written.
    static let cramWillQuit = Notification.Name("cramWillQuit")
}
