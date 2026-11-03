import DLCore
import Foundation
import Observation

struct KeySet {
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

    private let book: GroupBook

    init(vault: Vault = Vault()) {
        book = GroupBook(vault: vault)
        reload()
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

    func keys(for group: ChatGroup) throws -> Keys? {
        try book.keys(for: group)
    }

    /// Every key set a received message could belong to: each group's default room, then its named rooms.
    /// Order matches `Receiver`'s `keysIndex`.
    func keySets() -> [KeySet] {
        var out: [KeySet] = []
        for group in groups {
            for room in [""] + group.rooms {
                if let keys = try? book.keys(for: group, room: room) {
                    out.append(KeySet(groupName: group.name, room: room, keys: keys))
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

    func save(name: String, prepared: PreparedGroup) throws {
        try book.add(name: name, prepared: prepared)
        reload()
    }
}

#if DEBUG
extension GroupModel {
    /// `-seed-demo` for simulator screenshots: a separate vault with one throwaway group and a draft.
    /// Only seeds when that vault is empty, so a relaunch shows what was saved.
    static func make(arguments: [String] = ProcessInfo.processInfo.arguments) -> GroupModel {
        guard arguments.contains("-seed-demo") else { return GroupModel() }
        let dir = URL.temporaryDirectory.appending(path: "dlchat-demo-vault", directoryHint: .isDirectory)
        return GroupModel(vault: Vault(service: "app.dlchat.demo", directory: dir))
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
