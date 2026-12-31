import AppKit
import SwiftUI

@main
enum Start {
    static func main() {
        if CommandLine.arguments.contains(AssistantBridge.argument) { AssistantBridge.run() }
        if CommandLine.arguments.contains("--picture"), let address = CommandLine.arguments.last {
            Task {
                do throws(PictureHelper.Problem) {
                    print("picture of \(try await PictureHelper.picture(at: address).count) bytes")
                } catch {
                    print("no picture: \(error.text)")
                }
                exit(0)
            }
            dispatchMain()
        }
        CramApp.main()
    }
}

struct CramApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var window = WindowState(keepsDrafts: !CommandLine.arguments.contains("--sample"))

    var body: some Scene {
        Window("Cram", id: "main") {
            MainWindowView()
                .environment(appDelegate.model)
                .environment(window)
                .environment(\.locale, Locale(identifier: "en_GB"))
                .environment(\.calendar, calendar)
                .environment(\.layoutDirection, .leftToRight)
                .frame(minWidth: 960, minHeight: 600)
                // The columns reach up beside the window buttons; there is no separate title bar.
                .ignoresSafeArea(.container, edges: .top)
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
                .environment(\.locale, Locale(identifier: "en_GB"))
                .environment(\.calendar, calendar)
                .environment(\.layoutDirection, .leftToRight)
        }
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.firstWeekday = Calendar.current.firstWeekday
        calendar.locale = Locale(identifier: "en_GB")
        return calendar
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
    private lazy var assistants = AssistantService(model: model)

    /// Two copies of Cram, one in Downloads and one in Applications, would write over each other's
    /// changes. The second one shows the first and goes.
    func applicationWillFinishLaunching(_ notification: Notification) {
        guard !CommandLine.arguments.contains("--sample"), let id = Bundle.main.bundleIdentifier else { return }
        let other = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .first { $0 != .current && !$0.isTerminated }
        guard let other else { return }
        other.activate(options: [])
        exit(0)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let arguments = CommandLine.arguments
        if !arguments.contains("--sample"), !arguments.contains("--snapshots") { assistants.start() }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model.applicationDidBecomeActive()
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
