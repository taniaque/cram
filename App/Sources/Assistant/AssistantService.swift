import AppKit
import CramCore

/// Answers what assistants ask, in the Cram the owner uses. Off until the owner turns it on, and
/// each assistant needs the owner's yes.
final class AssistantService {
    static let onKey = "assistants.on"
    static let allowedKey = "assistants.allowed"
    static let off = AssistantAnswer(
        "Assistants are turned off in Cram. The owner can turn them on in Cram, under Settings.", isError: true)

    /// Inside Cram's own folder, where macOS lets no other app look.
    static let mailbox = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first.map {
        AssistantMailbox(folder: $0.appendingPathComponent("Cram/Assistant", isDirectory: true))
    }

    private let model: AppModel
    private let defaults: UserDefaults
    private var watch: (any DispatchSourceFileSystemObject)?

    init(model: AppModel, defaults: UserDefaults = .standard) {
        self.model = model
        self.defaults = defaults
    }

    func start() {
        guard watch == nil, let mailbox = Self.mailbox, (try? mailbox.open()) != nil else { return }
        let folder = open(mailbox.folder.path, O_EVTONLY)
        guard folder >= 0 else { return }
        let watch = DispatchSource.makeFileSystemObjectSource(fileDescriptor: folder, eventMask: .write, queue: .main)
        watch.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.answerAll(from: mailbox) }
        }
        watch.setCancelHandler { close(folder) }
        watch.resume()
        self.watch = watch
        // What was asked while Cram was still opening.
        answerAll(from: mailbox)
    }

    private func answerAll(from mailbox: AssistantMailbox) {
        for letter in mailbox.take(now: Date()) {
            try? mailbox.reply(answer(letter.call), to: letter.id)
        }
    }

    private func answer(_ call: AssistantCall) -> AssistantAnswer {
        guard defaults.bool(forKey: Self.onKey) else { return Self.off }
        guard defaults.stringArray(forKey: Self.allowedKey)?.contains(call.assistant) == true else {
            return AssistantAnswer(
                "The owner has not allowed \(call.assistant) yet. Ask them to allow it in Cram, then try again.",
                isError: true)
        }
        var library = model.library
        return AssistantDesk.answer(call, in: &library, now: Date())
    }
}
