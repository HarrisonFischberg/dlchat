import DLCore
import Foundation

/// Group metadata kept in the sealed store. Phrases and master keys live in the Keychain.
struct ChatGroup: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var wordCount: Int
    var createdAt: Date
    var lastUsedAt: Date
    var sortIndex: Int
    var rooms: [String]
}

/// What went wrong when a typed phrase was rejected, in words the person can act on.
enum JoinProblem: Error, Equatable {
    case wrongLength(Int)
    case unknownWord(position: Int, word: String)
    case badChecksum
    case alreadyJoined(name: String)

    var message: String {
        switch self {
        case .wrongLength(let n):
            return "A phrase has 10, 15 or 20 words. You entered \(n)."
        case .unknownWord(let position, let word):
            return "Word \(position) (\"\(word)\") is not on the word list. Check how it is spelled."
        case .badChecksum:
            return "The words are all valid but the checksum fails: a word is wrong or out of order. Check each word against the original."
        case .alreadyJoined(let name):
            return "This phrase is already saved as \"\(name)\"."
        }
    }
}

/// A phrase with its slow-to-derive keys, ready to show and then save.
struct PreparedGroup {
    let phrase: Phrase
    let masterData: Data
    let safetyWords: [String]

    /// Runs PBKDF2 (600,000 rounds). Call off the main actor.
    init(phrase: Phrase) {
        let keys = Keys(phrase: phrase)
        self.phrase = phrase
        masterData = keys.masterData
        safetyWords = keys.safetyWords
    }
}

/// Create, join and list groups on top of the Vault.
final class GroupBook {
    private let vault: Vault

    init(vault: Vault) {
        self.vault = vault
    }

    // MARK: Phrase entry

    static func parse(_ text: String) -> Result<Phrase, JoinProblem> {
        do {
            return .success(try Phrase.parse(text))
        } catch PhraseError.unsupportedLength(let n) {
            return .failure(.wrongLength(n))
        } catch PhraseError.unknownWord(let i) {
            let words = text.split(whereSeparator: \.isWhitespace)
            return .failure(.unknownWord(position: i + 1, word: words.indices.contains(i) ? String(words[i]) : ""))
        } catch {
            return .failure(.badChecksum)
        }
    }

    // MARK: Groups

    func groups() throws -> [ChatGroup] {
        try loadStore().groups.sorted { $0.sortIndex < $1.sortIndex }
    }

    /// Adds a room word to a group. Lowercased, so "North" and "north" are one room.
    @discardableResult
    func addRoom(_ name: String, to group: ChatGroup) throws -> ChatGroup {
        let room = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var file = try loadStore()
        guard !room.isEmpty, let i = file.groups.firstIndex(where: { $0.id == group.id }) else { return group }
        if !file.groups[i].rooms.contains(room) {
            file.groups[i].rooms.append(room)
            try saveStore(file)
        }
        return file.groups[i]
    }

    // MARK: Received messages

    func retention() throws -> Retention { try loadStore().retention }

    func setRetention(_ value: Retention, now: Date = Date()) throws {
        var file = try loadStore()
        file.retention = value
        file.purge(now: now)
        try saveStore(file)
    }

    /// Keeps a received message, or says it was heard before. With retention off nothing is kept
    /// and a repeat cannot be told.
    @discardableResult
    func record(_ message: ReadMessage, group: ChatGroup, room: String, now: Date = Date()) throws -> RecordResult {
        var file = try loadStore()
        file.purge(now: now)
        let id = StoredMessage.identity(of: message, groupID: group.id, room: room)
        defer { if file.retention != .off { try? saveStore(file) } }
        if let i = file.messages.firstIndex(where: { $0.id == id }) {
            file.messages[i].timesHeard += 1
            return .repeated(firstHeard: file.messages[i].recordedAt)
        }
        guard file.retention != .off else { return .new }
        file.messages.append(StoredMessage(
            id: id, groupID: group.id, room: room.lowercased(), text: message.text, sentAt: message.sentAt,
            recordedAt: now, repairedWord: message.repair?.replacement, duress: message.duress, timesHeard: 1))
        return .new
    }

    /// Newest first. A nil room means every room of the group.
    func messages(groupID: UUID? = nil, room: String? = nil) throws -> [StoredMessage] {
        try loadStore().messages
            .filter { (groupID == nil || $0.groupID == groupID) && (room == nil || $0.room == room?.lowercased()) }
            .sorted { $0.recordedAt > $1.recordedAt }
    }

    /// Removes messages older than the retention period. Returns how many went.
    @discardableResult
    func purgeExpired(now: Date = Date()) throws -> Int {
        var file = try loadStore()
        let before = file.messages.count
        file.purge(now: now)
        if file.messages.count != before { try saveStore(file) }
        return before - file.messages.count
    }

    // MARK: Drafts

    /// Unsent message text for a group (`nil` key: no group yet). Empty when none was saved.
    func draft(for groupID: UUID?) throws -> String {
        try loadStore().drafts[Self.draftKey(groupID)] ?? ""
    }

    func setDraft(_ text: String, for groupID: UUID?) throws {
        var file = try loadStore()
        let key = Self.draftKey(groupID)
        guard (file.drafts[key] ?? "") != text else { return }
        if text.isEmpty { file.drafts[key] = nil } else { file.drafts[key] = text }
        try saveStore(file)
    }

    @discardableResult
    func add(name: String, prepared: PreparedGroup, now: Date = Date()) throws -> ChatGroup {
        var file = try loadStore()
        var all = file.groups.sorted { $0.sortIndex < $1.sortIndex }
        for existing in all where try phraseText(for: existing) == prepared.phrase.text {
            throw JoinProblem.alreadyJoined(name: existing.name)
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let group = ChatGroup(
            id: UUID(), name: trimmed.isEmpty ? "Group \(all.count + 1)" : trimmed,
            wordCount: prepared.phrase.indices.count, createdAt: now, lastUsedAt: now,
            sortIndex: (all.map(\.sortIndex).max() ?? -1) + 1, rooms: [])
        try vault.setSecret(Data(prepared.phrase.text.utf8), account: Self.phraseAccount(group.id))
        try vault.setSecret(prepared.masterData, account: Self.masterAccount(group.id))
        all.append(group)
        file.groups = all
        try saveStore(file)
        return group
    }

    func phraseText(for group: ChatGroup) throws -> String? {
        try vault.secret(account: Self.phraseAccount(group.id)).flatMap { String(data: $0, encoding: .utf8) }
    }

    /// Fast: uses the cached master key. An empty room word means the group's default room.
    func keys(for group: ChatGroup, room: String = "") throws -> Keys? {
        try vault.secret(account: Self.masterAccount(group.id)).map { Keys(masterData: $0, room: room) }
    }

    // MARK: Relay

    func relayStore() throws -> RelayStore { try loadStore().relay }

    func saveRelay(_ relay: RelayStore) throws {
        var file = try loadStore()
        file.relay = relay
        try saveStore(file)
    }

    // MARK: Storage

    private struct StoreFile: Codable {
        var groups: [ChatGroup] = []
        var drafts: [String: String] = [:]
        var messages: [StoredMessage] = []
        var retention = Retention.standard
        var relay = RelayStore()

        init() {}

        mutating func purge(now: Date) {
            guard let keep = retention.seconds else { return }
            messages.removeAll { now.timeIntervalSince($0.recordedAt) >= keep }
        }

        // Stores written before drafts, messages or retention existed lack those keys.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            groups = try c.decode([ChatGroup].self, forKey: .groups)
            drafts = try c.decodeIfPresent([String: String].self, forKey: .drafts) ?? [:]
            messages = try c.decodeIfPresent([StoredMessage].self, forKey: .messages) ?? []
            retention = try c.decodeIfPresent(Retention.self, forKey: .retention) ?? .standard
            relay = try c.decodeIfPresent(RelayStore.self, forKey: .relay) ?? RelayStore()
        }
    }

    private func loadStore() throws -> StoreFile {
        guard let data = try vault.readStore() else { return StoreFile() }
        return try Self.decoder.decode(StoreFile.self, from: data)
    }

    private func saveStore(_ file: StoreFile) throws {
        try vault.writeStore(try Self.encoder.encode(file))
    }

    private static func draftKey(_ id: UUID?) -> String { id?.uuidString ?? "none" }

    private static func phraseAccount(_ id: UUID) -> String { "phrase/\(id.uuidString)" }
    private static func masterAccount(_ id: UUID) -> String { "master/\(id.uuidString)" }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
