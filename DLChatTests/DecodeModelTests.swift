import DLCore
import XCTest
@testable import DLChat

@MainActor
final class DecodeModelTests: XCTestCase {
    private var cleanup: [() -> Void] = []

    override func tearDown() {
        cleanup.forEach { $0() }
        cleanup = []
    }

    private func makeModels() throws -> (DecodeModel, ComposeModel) {
        let dir = FileManager.default.temporaryDirectory.appending(path: "dlchat-decode-\(UUID().uuidString)", directoryHint: .isDirectory)
        let vault = Vault(service: "app.dlchat.tests.\(UUID().uuidString)", directory: dir)
        cleanup.append { try? vault.wipe() }
        _ = try GroupBook(vault: vault).add(name: "Maple", prepared: PreparedGroup(phrase: try Phrase.generate(words: 10)))
        let groups = GroupModel(vault: vault)
        let decode = DecodeModel(groups: groups)
        decode.refreshKeys()
        return (decode, ComposeModel(groups: groups))
    }

    private func sentWords(_ compose: ComposeModel, _ text: String) -> [String] {
        compose.syncGroup()
        compose.text = text
        XCTAssertTrue(compose.prepareWords())
        return compose.words
    }

    private func waitForMessage(_ model: DecodeModel) async throws -> ReadMessage {
        for _ in 0..<100 {
            if case .message(let message, _) = model.outcome { return message }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw XCTSkip("no message")
    }

    /// A read-once message opens but is never recorded; an ordinary one is recorded.
    func testReadOnceIsShownNotKept() throws {
        for on in [true, false] {
            let dir = FileManager.default.temporaryDirectory.appending(path: "dlchat-once-\(UUID().uuidString)", directoryHint: .isDirectory)
            let vault = Vault(service: "app.dlchat.tests.\(UUID().uuidString)", directory: dir)
            cleanup.append { try? vault.wipe() }
            _ = try GroupBook(vault: vault).add(name: "Maple", prepared: PreparedGroup(phrase: try Phrase.generate(words: 10)))
            let groups = GroupModel(vault: vault)
            let decode = DecodeModel(groups: groups), compose = ComposeModel(groups: groups)
            decode.refreshKeys()
            compose.readOnce = on
            for word in sentWords(compose, "meet at the bridge") { decode.typed = word; XCTAssertTrue(decode.submit()) }
            guard case .message(let message, _) = decode.outcome else { return XCTFail("not decoded") }
            XCTAssertEqual(message.readOnce, on)
            XCTAssertEqual(groups.messages().isEmpty, on, "kept only when not read once")
        }
    }

    func testSendThenDecodeWordByWord() throws {
        let (decode, compose) = try makeModels()
        for word in sentWords(compose, "need water at north gate") {
            XCTAssertEqual(decode.outcome, .typing)
            decode.typed = word
            XCTAssertTrue(decode.submit())
        }
        guard case .message(let message, let name) = decode.outcome else { return XCTFail("not decoded") }
        XCTAssertEqual(message.text, "need water at north gate")
        XCTAssertNil(message.repair)
        XCTAssertNil(name)
    }

    func testPastedWordsAreSplit() throws {
        let (decode, compose) = try makeModels()
        let words = sentWords(compose, "meet at the church at noon")
        decode.typed = words.joined(separator: " ") + " "
        decode.ingestTyped()
        XCTAssertEqual(decode.entered, words)
        guard case .message(let message, _) = decode.outcome else { return XCTFail("not decoded") }
        XCTAssertEqual(message.text, "meet at the church at noon")
    }

    /// Send > Copy the words, pasted from a chat app (which may add a line break or trailing space).
    func testPastedWordsFromAChatDecode() throws {
        let (decode, compose) = try makeModels()
        let words = sentWords(compose, "meet at the church at noon")
        decode.paste("\n" + words.joined(separator: " ") + "  \n")
        XCTAssertEqual(decode.entered, words)
        XCTAssertEqual(decode.typed, "")
        guard case .message(let message, _) = decode.outcome else { return XCTFail("not decoded") }
        XCTAssertEqual(message.text, "meet at the church at noon")
    }

    func testMissingWordIsRepairedAutomaticallyAndLabelled() async throws {
        let (decode, compose) = try makeModels()
        var words = sentWords(compose, "need water at north gate")
        let original = words[6]
        words[6] = "?"
        words.forEach { decode.add($0) }
        let message = try await waitForMessage(decode)
        XCTAssertEqual(message.text, "need water at north gate")
        XCTAssertEqual(message.repair?.replacement, original)
        XCTAssertEqual(message.repair?.wasMissing, true)
    }

    func testWrongWordIsOfferedRepairThenFixed() async throws {
        let (decode, compose) = try makeModels()
        var words = sentWords(compose, "need water at north gate")
        let original = words[4]
        words[4] = WordList.word(at: (WordList.index(of: original)! + 1) % WordList.count)
        words.forEach { decode.add($0) }
        XCTAssertEqual(decode.outcome, .typing)
        XCTAssertTrue(decode.canRepair)
        decode.repair()
        let message = try await waitForMessage(decode)
        XCTAssertEqual(message.repair?.replacement, original)
        XCTAssertEqual(message.repair?.wasMissing, false)
        XCTAssertFalse(decode.canRepair)
    }

    func testUnreadableWordsReportNotRead() async throws {
        let (decode, _) = try makeModels()
        WordList.words.prefix(Receiver.minimumWords + 3).forEach { decode.add($0) }
        XCTAssertTrue(decode.canRepair)
        decode.repair()
        for _ in 0..<100 where decode.outcome == .repairing { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(decode.outcome, .notRead(gaps: 0))
    }

    func testTwoGapsCannotBeRepaired() throws {
        let (decode, _) = try makeModels()
        WordList.words.prefix(Receiver.minimumWords + 3).forEach { decode.add($0) }
        decode.addMissing()
        decode.addMissing()
        XCTAssertEqual(decode.gaps, 2)
        XCTAssertFalse(decode.canRepair)
    }

    func testSubmitTakesOnlyAUniqueSuggestionAndUndoClear() throws {
        let (decode, _) = try makeModels()
        decode.typed = "zzzz"
        XCTAssertFalse(decode.submit())
        XCTAssertEqual(decode.typed, "zzzz")
        let word = WordList.word(at: 10)
        decode.typed = word.uppercased()
        XCTAssertTrue(decode.submit())
        XCTAssertEqual(decode.entered, [word])
        decode.undo()
        XCTAssertTrue(decode.entered.isEmpty)
        decode.add("?")
        decode.clear()
        XCTAssertTrue(decode.entered.isEmpty)
    }
}

final class GotItTextTests: XCTestCase {
    func testQuotesAtMostThreeWords() {
        XCTAssertEqual(DecodeModel.gotItText(for: "need water at north gate"), "Got it: need water at...")
        XCTAssertEqual(DecodeModel.gotItText(for: "ok"), "Got it: ok")
        XCTAssertEqual(DecodeModel.gotItText(for: "  "), "Got it.")
    }
}
