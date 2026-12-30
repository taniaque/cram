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

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task { @MainActor in
            await model.finishSaving()
            NSApplication.shared.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
