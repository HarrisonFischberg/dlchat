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
        guard let data = try vault.readStore() else { return [] }
        return try Self.decoder.decode(StoreFile.self, from: data).groups.sorted { $0.sortIndex < $1.sortIndex }
    }

    @discardableResult
    func add(name: String, prepared: PreparedGroup, now: Date = Date()) throws -> ChatGroup {
        var all = try groups()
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
        try vault.writeStore(try Self.encoder.encode(StoreFile(groups: all)))
        return group
    }

    func phraseText(for group: ChatGroup) throws -> String? {
        try vault.secret(account: Self.phraseAccount(group.id)).flatMap { String(data: $0, encoding: .utf8) }
    }

    /// Fast: uses the cached master key. An empty room word means the group's default room.
    func keys(for group: ChatGroup, room: String = "") throws -> Keys? {
        try vault.secret(account: Self.masterAccount(group.id)).map { Keys(masterData: $0, room: room) }
    }

    // MARK: Storage

    private struct StoreFile: Codable {
        var groups: [ChatGroup]
    }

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
