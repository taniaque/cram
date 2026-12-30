import AppKit
import SwiftUI

@main
struct CramApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var window = WindowState()

    var body: some Scene {
        Window("Cram", id: "main") {
            MainWindowView()
                .environment(appDelegate.model)
                .environment(window)
                .onAppear {
                    appDelegate.openMainWindow = { openWindow(id: "main") }
                }
                .frame(minWidth: 960, minHeight: 600)
                .task { await Snapshots.takeIfRequested() }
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
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel.live()
    private let quickLogPanel = QuickLogPanel(model: model)
    var openMainWindow: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        GlobalShortcut.shared.showPanel = { [weak self] in self?.quickLogPanel.show() }
        GlobalShortcut.shared.register()
    }

    func applicationShouldTerminateWhenLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openMainWindow?()
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Whatever is still being typed joins the last save.
        NotificationCenter.default.post(name: .cramWillQuit, object: nil)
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
