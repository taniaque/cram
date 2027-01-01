import AlliesCore
import Foundation

/// What assistants did and the pictures waiting for the owner, in one file of its own. It is not
/// part of the library, so no backup or export holds it, and a file that cannot be read counts as
/// empty: nothing here may stop Allies from opening.
struct AssistantRecord: Codable, Equatable {
    var log = AssistantLog()
    var pictures = PictureSuggestions()

    private enum CodingKeys: String, CodingKey { case log, pictures }

    init() {}

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        log = (try? container.decode(AssistantLog.self, forKey: .log)) ?? AssistantLog()
        pictures = (try? container.decode(PictureSuggestions.self, forKey: .pictures)) ?? PictureSuggestions()
    }

    /// nil when there is no Application Support folder to keep it in.
    static let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first.map {
        $0.appendingPathComponent("Allies", isDirectory: true).appendingPathComponent("assistants.json")
    }

    static func load(from url: URL?) -> AssistantRecord {
        guard let url, let data = try? Data(contentsOf: url) else { return AssistantRecord() }
        return (try? JSONDecoder().decode(AssistantRecord.self, from: data)) ?? AssistantRecord()
    }

    /// Written whole and atomically, so nobody reads half a file. Only the owner may read it.
    func save(to url: URL?) {
        guard let url, let data = try? JSONEncoder().encode(self) else { return }
        let folder = url.deletingLastPathComponent()
        guard (try? FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])) != nil
        else { return }
        do {
            // .atomic writes a draft beside the file and renames it over the old one in one step.
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            // A record that cannot be written must not stop the owner working.
        }
    }
}
