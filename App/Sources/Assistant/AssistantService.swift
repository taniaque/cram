import AppKit
import AlliesCore

/// Answers what assistants ask, in the Allies the owner uses. Off until the owner turns it on, and
/// each assistant needs the owner's yes. Calls are answered one after another, in their order, so a
/// picture being fetched never lets a later call overtake it.
@MainActor
final class AssistantService {
    static let onKey = "assistants.on"
    static let allowedKey = "assistants.allowed"
    static let off = AssistantAnswer(
        "Assistants are turned off in Allies. The owner can turn them on in Allies, under Settings.", isError: true)

    /// Inside Allies' own folder, where macOS lets no other app look.
    static let mailbox = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first.map {
        AssistantMailbox(folder: $0.appendingPathComponent("Allies/Assistant", isDirectory: true))
    }

    private let model: AppModel
    private var watch: (any DispatchSourceFileSystemObject)?
    private var queue: [AssistantMailbox.Letter] = []
    private var working = false
    private var running = false

    init(model: AppModel) {
        self.model = model
    }

    /// While assistants are on. Turning them off ends the watch at once.
    func start() {
        guard !running, let mailbox = Self.mailbox, (try? mailbox.open()) != nil else { return }
        let folder = open(mailbox.folder.path, O_EVTONLY)
        guard folder >= 0 else { return }
        running = true
        let watch = DispatchSource.makeFileSystemObjectSource(fileDescriptor: folder, eventMask: .write, queue: .main)
        watch.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.collect(from: mailbox) }
        }
        watch.setCancelHandler { close(folder) }
        watch.resume()
        self.watch = watch
        // What was asked while Allies was still opening.
        collect(from: mailbox)
    }

    func stop() {
        running = false
        watch?.cancel()
        watch = nil
        queue.removeAll()
    }

    private func collect(from mailbox: AssistantMailbox) {
        guard running else { return }
        queue.append(contentsOf: mailbox.take(now: Date()))
        answerNext(from: mailbox)
    }

    private func answerNext(from mailbox: AssistantMailbox) {
        guard running, !working, let letter = queue.first else { return }
        working = true
        Task { [weak self] in
            guard let self else { return }
            let answer = await self.answer(letter.call)
            // A copy an assistant started answers by itself once the owner turns assistants off.
            let reply = self.running ? answer : Self.off
            try? mailbox.reply(reply, to: letter.id)
            // Turning assistants off empties the queue in the meantime.
            if self.queue.first?.id == letter.id { self.queue.removeFirst() }
            self.working = false
            self.answerNext(from: mailbox)
        }
    }

    private func answer(_ call: AssistantCall) async -> AssistantAnswer {
        guard model.assistantsEnabled else { return Self.off }
        guard model.allowedAssistants.contains(call.assistant) else {
            model.assistantAsked(call.assistant)
            return AssistantAnswer(
                "The owner has not allowed \(call.assistant) yet. Ask them to allow it in Allies, then try again.",
                isError: true)
        }
        return await model.answer(call)
    }
}
