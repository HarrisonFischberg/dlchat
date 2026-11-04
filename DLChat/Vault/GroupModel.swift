import DLCore
import Foundation
import Observation

struct KeySet {
    let groupID: UUID
    let groupName: String
    let room: String
    let keys: Keys
}

/// App-level group state for the UI. Key derivation runs off the main actor.
@MainActor
@Observable
final class GroupModel {
    private(set) var groups: [ChatGroup] = []
    private(set) var loadFailed = false

    private(set) var wipeFailed = false

    let vault: Vault
    private let book: GroupBook

    init(vault: Vault = Vault()) {
        self.vault = vault
        book = GroupBook(vault: vault)
        reload()
    }

    /// Panic wipe: the store key goes first, then every Keychain item and the store file. Callers
    /// reset any screen state that holds plaintext before calling this.
    @discardableResult
    func wipeEverything() -> Bool {
        do {
            try vault.wipe()
            wipeFailed = false
        } catch {
            wipeFailed = true
        }
        retention = .standard
        reload()
        return !wipeFailed
    }

    func reload() {
        do {
            groups = try book.groups()
            loadFailed = false
        } catch {
            groups = []
            loadFailed = true
        }
    }

    func prepareNew(words: Int) async throws -> PreparedGroup {
        let phrase = try Phrase.generate(words: words)
        return await Task.detached { PreparedGroup(phrase: phrase) }.value
    }

    func prepareJoin(_ text: String) async -> Result<PreparedGroup, JoinProblem> {
        switch GroupBook.parse(text) {
        case .failure(let problem):
            return .failure(problem)
        case .success(let phrase):
            return .success(await Task.detached { PreparedGroup(phrase: phrase) }.value)
        }
    }

    func keys(for group: ChatGroup, room: String = "") throws -> Keys? {
        try book.keys(for: group, room: room)
    }

    /// Every key set a received message could belong to: each group's default room, then its named rooms.
    /// Order matches `Receiver`'s `keysIndex`.
    func keySets() -> [KeySet] {
        var out: [KeySet] = []
        for group in groups {
            for room in [""] + group.rooms {
                if let keys = try? book.keys(for: group, room: room) {
                    out.append(KeySet(groupID: group.id, groupName: group.name, room: room, keys: keys))
                }
            }
        }
        return out
    }

    func draft(for groupID: UUID?) -> String {
        (try? book.draft(for: groupID)) ?? ""
    }

    func setDraft(_ text: String, for groupID: UUID?) throws {
        try book.setDraft(text, for: groupID)
    }

    // MARK: Rooms, received messages, retention

    func addRoom(_ name: String, to group: ChatGroup) {
        _ = try? book.addRoom(name, to: group)
        reload()
    }

    private(set) var retention = Retention.standard

    func loadRetention() { retention = (try? book.retention()) ?? .standard }

    func setRetention(_ value: Retention) {
        try? book.setRetention(value)
        retention = value
    }

    func record(_ message: ReadMessage, from keySet: KeySet) -> RecordResult {
        guard let group = groups.first(where: { $0.id == keySet.groupID }) else { return .new }
        return (try? book.record(message, group: group, room: keySet.room)) ?? .new
    }

    func relayStore() -> RelayStore { (try? book.relayStore()) ?? RelayStore() }

    func saveRelay(_ relay: RelayStore) { try? book.saveRelay(relay) }

    func messages() -> [StoredMessage] { (try? book.messages()) ?? [] }

    /// Drops what has outlived the retention period. Called at launch, on returning to the app, and on each record.
    func purgeExpired() { _ = try? book.purgeExpired() }

    func save(name: String, prepared: PreparedGroup) throws {
        try book.add(name: name, prepared: prepared)
        reload()
    }
}

#if DEBUG
extension GroupModel {
    /// `-seed-demo` for simulator screenshots: a separate vault with one throwaway group and a draft.
    /// Only seeds when that vault is empty, so a relaunch shows what was saved. Add `-reset-demo` for a clean start.
    static func make(arguments: [String] = ProcessInfo.processInfo.arguments) -> GroupModel {
        guard arguments.contains("-seed-demo") else { return GroupModel() }
        let dir = URL.temporaryDirectory.appending(path: "dlchat-demo-vault", directoryHint: .isDirectory)
        let vault = Vault(service: "app.dlchat.demo", directory: dir)
        // `-reset-demo` starts clean. The demo Keychain items survive between simulator runs, so a PIN left
        // behind by an earlier or failed run would otherwise open the next launch on the lock screen.
        if arguments.contains("-reset-demo") { try? vault.wipe() }
        return GroupModel(vault: vault)
    }

    func seedDemoIfNeeded(arguments: [String] = ProcessInfo.processInfo.arguments) async {
        guard arguments.contains("-seed-demo"), groups.isEmpty else { return }
        guard let prepared = try? await prepareNew(words: 10) else { return }
        try? save(name: "Demo group", prepared: prepared)
        try? setDraft("need water at north gate", for: groups.first?.id)
    }
}
#else
extension GroupModel {
    static func make() -> GroupModel { GroupModel() }
}
#endif
