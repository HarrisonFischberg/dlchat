import DLCore
import Foundation
import Observation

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

    func save(name: String, prepared: PreparedGroup) throws {
        try book.add(name: name, prepared: prepared)
        reload()
    }
}
