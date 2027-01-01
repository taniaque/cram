import Foundation

/// How the small copy of Allies that an assistant starts speaks with the one the owner uses: each call
/// is a file in a folder that only Allies can reach, and so is each answer. Only the owner's copy ever
/// touches the library. A file is gone as soon as it has been read.
public struct AssistantMailbox: Sendable {
    public struct Letter: Codable, Sendable {
        public let id: UUID
        public let sent: Date
        public let call: AssistantCall
    }

    public let folder: URL
    /// Nobody waits this long for an answer.
    public static let patience: TimeInterval = 60

    public init(folder: URL) {
        self.folder = folder
    }

    public func open() throws {
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    // MARK: The copy an assistant started

    public func post(_ call: AssistantCall, now: Date) throws -> UUID {
        let letter = Letter(id: UUID(), sent: now, call: call)
        try write(letter, to: file(letter.id, "call"))
        return letter.id
    }

    public func answer(to id: UUID) -> AssistantAnswer? {
        let url = file(id, "answer")
        guard let data = try? Data(contentsOf: url) else { return nil }
        try? FileManager.default.removeItem(at: url)
        return try? JSONDecoder().decode(AssistantAnswer.self, from: data)
    }

    /// Takes back a call nobody has answered. False means it has been read, and may have been done.
    public func withdraw(_ id: UUID) -> Bool {
        (try? FileManager.default.removeItem(at: file(id, "call"))) != nil
    }

    // MARK: The owner's copy

    /// The waiting calls, oldest first. Those that nobody waits for any more are thrown away, and so
    /// are old answers nobody has fetched.
    public func take(now: Date) -> [Letter] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        var letters: [Letter] = []
        for url in files {
            if url.pathExtension == "call" {
                guard let data = try? Data(contentsOf: url) else { continue }
                // Whoever removes the file has the call, so it is never done after it was taken back.
                guard (try? FileManager.default.removeItem(at: url)) != nil,
                      let letter = try? JSONDecoder().decode(Letter.self, from: data),
                      abs(now.timeIntervalSince(letter.sent)) < Self.patience else { continue }
                letters.append(letter)
            } else {
                let written = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                if now.timeIntervalSince(written ?? now) > Self.patience { try? FileManager.default.removeItem(at: url) }
            }
        }
        return letters.sorted { $0.sent < $1.sent }
    }

    public func reply(_ answer: AssistantAnswer, to id: UUID) throws {
        try write(answer, to: file(id, "answer"))
    }

    private func file(_ id: UUID, _ kind: String) -> URL {
        folder.appendingPathComponent("\(id.uuidString).\(kind)")
    }

    /// Written beside its place and then moved there, so that nobody reads half a file.
    private func write(_ value: some Encodable, to url: URL) throws {
        let draft = folder.appendingPathComponent("\(UUID().uuidString).draft")
        let made = FileManager.default.createFile(
            atPath: draft.path, contents: try JSONEncoder().encode(value), attributes: [.posixPermissions: 0o600])
        guard made else { throw CocoaError(.fileWriteUnknown) }
        do {
            try FileManager.default.moveItem(at: draft, to: url)
        } catch {
            try? FileManager.default.removeItem(at: draft)
            throw error
        }
    }
}
