import Foundation

/// One picture an assistant suggests for a person. Nothing changes on the person until the owner
/// chooses it; until then it waits here.
public struct PictureSuggestion: Identifiable, Hashable, Codable, Sendable {
    /// One waiting picture for each person.
    public var id: Person.ID { personID }
    public let personID: Person.ID
    public let picture: Data
    public let address: String
    public let assistant: String
    public let made: Date

    public init(personID: Person.ID, picture: Data, address: String, assistant: String, made: Date) {
        self.personID = personID
        self.picture = picture
        self.address = address
        self.assistant = assistant
        self.made = made
    }

    /// Where it comes from, to show: "baobab.example", without "www.".
    public var site: String {
        guard let host = URL(string: address)?.host?.lowercased() else { return "" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// The pictures waiting for the owner, and the addresses the owner has refused for each person.
public struct PictureSuggestions: Hashable, Codable, Sendable {
    /// Oldest first.
    public private(set) var waiting: [PictureSuggestion]
    /// Refused addresses by person, oldest first, compared as `key(for:)` makes them.
    private var refused: [Person.ID: [String]]

    public static let limit = 200
    private static let refusedLimit = 50

    public init() {
        waiting = []
        refused = [:]
    }

    /// What to do with a call of the tool: fetch, or answer straight away.
    public enum Step: Equatable, Sendable {
        case fetch(Person.ID, address: String)
        case answer(AssistantAnswer)
    }

    public func step(for call: AssistantCall, in library: Library) -> Step {
        let arguments = call.arguments
        if case .object(let fields) = arguments {
            for name in fields.keys.sorted() where name != "person" && name != "address" {
                return .answer(AssistantAnswer("suggest_picture has no argument called \"\(name)\".", isError: true))
            }
        }
        guard let given = arguments["person"]?.string else {
            return .answer(AssistantAnswer(
                "suggest_picture needs \"person\", the id that find_people gave.", isError: true))
        }
        guard let id = UUID(uuidString: given), let person = library.person(id), !person.isPrivate else {
            return .answer(AssistantAnswer(
                "Nobody in Allies has this id. Look them up with find_people.", isError: true))
        }
        guard let address = arguments["address"]?.string else {
            return .answer(AssistantAnswer(
                "suggest_picture needs \"address\", the address of the picture itself.", isError: true))
        }
        if let refusal = PictureAddress.refusal(URL(string: address)) {
            return .answer(AssistantAnswer(refusal, isError: true))
        }
        let key = Self.key(for: address)
        if refused[id]?.contains(key) == true {
            return .answer(AssistantAnswer(
                "The owner said that this picture is not \(person.name). Do not suggest it again.", isError: true))
        }
        if waiting.contains(where: { $0.personID == id && Self.key(for: $0.address) == key }) {
            return .answer(AssistantAnswer("This picture waits for the owner already."))
        }
        // The owner never sees those of people who are gone, so they must not stand in the way.
        if standing(in: library).count >= Self.limit, !waiting.contains(where: { $0.personID == id }) {
            return .answer(AssistantAnswer(
                "\(Self.limit) pictures wait for the owner. Ask them to open Allies and look, then go on.",
                isError: true))
        }
        return .fetch(id, address: address)
    }

    /// Keeps the fetched picture and says what the assistant is told. It takes the place of an
    /// earlier one for the same person.
    public mutating func add(_ suggestion: PictureSuggestion, in library: Library) -> AssistantAnswer {
        guard let person = library.person(suggestion.personID), !person.isPrivate else {
            return AssistantAnswer("Nobody in Allies has this id. Look them up with find_people.", isError: true)
        }
        waiting.removeAll { $0.personID == suggestion.personID || !Self.isThere($0.personID, in: library) }
        waiting.append(suggestion)
        return AssistantAnswer("The owner sees this picture for \(person.name) in Allies and decides.")
    }

    /// The waiting ones whose person is still there, oldest first.
    public func standing(in library: Library) -> [PictureSuggestion] {
        waiting.filter { Self.isThere($0.personID, in: library) }
    }

    /// Neither deleted nor hidden from assistants.
    private static func isThere(_ id: Person.ID, in library: Library) -> Bool {
        guard let person = library.person(id) else { return false }
        return !person.isPrivate
    }

    /// "Not them": the picture goes, and the same address is never taken for this person again.
    public mutating func refuse(_ id: Person.ID) {
        guard let index = waiting.firstIndex(where: { $0.personID == id }) else { return }
        let address = Self.key(for: waiting[index].address)
        waiting.remove(at: index)
        var addresses = refused[id] ?? []
        addresses.append(address)
        if addresses.count > Self.refusedLimit {
            addresses.removeFirst(addresses.count - Self.refusedLimit)
        }
        refused[id] = addresses
    }

    public mutating func remove(_ ids: Set<Person.ID>) {
        waiting.removeAll { ids.contains($0.personID) }
    }

    /// Nothing about deleted people stays. Somebody whose record could not be read keeps theirs.
    public mutating func forgetDeleted(in library: Library) {
        let deleted = Set(library.allPeople.filter { $0.deleted != nil }.map(\.id))
        remove(deleted)
        refused = refused.filter { !deleted.contains($0.key) }
    }

    public static let tool = AssistantTool(
        name: "suggest_picture", title: "Suggest a picture",
        description: """
            Suggests a picture of exactly this person, from their own site, their employer's site or \
            an event's site. Give the address of the picture itself, not of a page. Check \
            that it is the same person and not a namesake, by their employer or role. Never suggest a \
            picture from LinkedIn. The owner looks at every picture in Allies before it is used; nothing \
            changes on the person until they choose.
            """,
        arguments: [
            "person": ["type": "string", "description": "The id of the person, as find_people gave it."],
            "address": ["type": "string", "description": "The https address of the picture itself, not of a page."],
        ],
        required: ["person", "address"]
    )

    /// The same address with another fragment or another spelling of its host is the same picture.
    private static func key(for address: String) -> String {
        let plain = address.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? address
        guard var components = URLComponents(string: plain), let host = components.host else { return plain }
        components.host = host.lowercased()
        return components.string ?? plain
    }

    private enum CodingKeys: String, CodingKey {
        case waiting, refused
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // One damaged suggestion is skipped, never fatal to the rest.
        waiting = (try? container.decode([LossySuggestion].self, forKey: .waiting))?.compactMap(\.suggestion) ?? []
        let stored = (try? container.decode([String: JSONValue].self, forKey: .refused)) ?? [:]
        refused = Dictionary(stored.compactMap { id, addresses in
            UUID(uuidString: id).map { ($0, (addresses.array ?? []).compactMap(\.string)) }
        }, uniquingKeysWith: { _, latest in latest })
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(waiting, forKey: .waiting)
        var stored: [String: [String]] = [:]
        for (id, addresses) in refused { stored[id.uuidString] = addresses }
        try container.encode(stored, forKey: .refused)
    }
}

/// A suggestion that may be damaged: a bad one decodes to nil and is skipped.
private struct LossySuggestion: Decodable {
    let suggestion: PictureSuggestion?

    init(from decoder: any Decoder) throws {
        suggestion = try? PictureSuggestion(from: decoder)
    }
}

extension Library {
    /// Puts the chosen pictures on their people. Unknown and deleted people are left alone.
    public mutating func use(_ pictures: [PictureSuggestion], now: Date) {
        for suggestion in pictures {
            guard var person = person(suggestion.personID), person.photo != suggestion.picture else { continue }
            person.photo = suggestion.picture
            put(person, now: now)
        }
    }
}
