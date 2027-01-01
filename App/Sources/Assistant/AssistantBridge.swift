import AppKit
import AlliesCore

/// What runs when an assistant starts Allies: no window, only lines in and lines out. It passes each
/// request to the Allies the owner uses, which alone decides, reads and changes anything.
enum AssistantBridge {
    static let argument = "--assistant"

    static func run() -> Never {
        // The assistant may leave in the middle of an answer.
        signal(SIGPIPE, SIG_IGN)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        var conversation = AssistantConversation(
            appVersion: version, instructions: AssistantDesk.instructions, tools: AssistantDesk.tools, deliver: deliver)
        while let line = readLine() {
            guard let answer = conversation.answer(to: line) else { continue }
            FileHandle.standardOutput.write(Data((answer + "\n").utf8))
        }
        exit(0)
    }

    private static func deliver(_ call: AssistantCall) -> AssistantAnswer {
        // Nothing opens by itself while the owner has assistants turned off.
        guard UserDefaults.standard.bool(forKey: AssistantService.onKey) else { return AssistantService.off }
        guard let mailbox = AssistantService.mailbox, (try? mailbox.open()) != nil,
              let id = try? mailbox.post(call, now: Date())
        else { return AssistantAnswer("Allies could not take this. Nothing was changed.", isError: true) }
        openAllies()
        let end = Date().addingTimeInterval(30)
        while Date() < end {
            if let answer = mailbox.answer(to: id) { return answer }
            usleep(50_000)
        }
        return mailbox.withdraw(id)
            ? AssistantAnswer("Allies did not open. Nothing was changed. Ask the owner to open Allies.", isError: true)
            : AssistantAnswer(
                "Allies took this but has not answered. It may have been done, so look before you try again.", isError: true)
    }

    private static func openAllies() {
        guard let id = Bundle.main.bundleIdentifier,
              NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
    }
}
