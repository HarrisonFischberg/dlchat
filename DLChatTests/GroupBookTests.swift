import DLCore
import XCTest
@testable import DLChat

final class GroupBookTests: XCTestCase {
    private var cleanup: [() -> Void] = []

    override func tearDown() {
        cleanup.forEach { $0() }
        cleanup = []
    }

    /// A fresh vault on a unique Keychain service and temp directory: one "phone".
    private func makePhone() -> (Vault, GroupBook) {
        let dir = FileManager.default.temporaryDirectory.appending(path: "dlchat-groups-\(UUID().uuidString)", directoryHint: .isDirectory)
        let vault = Vault(service: "app.dlchat.tests.\(UUID().uuidString)", directory: dir)
        cleanup.append { try? vault.wipe() }
        return (vault, GroupBook(vault: vault))
    }

    func testTwoPhonesGetSameKeysAndSafetyWords() throws {
        let (_, phoneA) = makePhone()
        let (_, phoneB) = makePhone()

        let created = PreparedGroup(phrase: try Phrase.generate(words: 10))
        let groupA = try phoneA.add(name: "Maple Street", prepared: created)

        // Phone B types the words that phone A displayed, in different case and spacing.
        let typed = created.phrase.words.joined(separator: "  ").uppercased()
        guard case .success(let parsed) = GroupBook.parse(typed) else { return XCTFail("phrase should parse") }
        let joined = PreparedGroup(phrase: parsed)
        let groupB = try phoneB.add(name: "Maple", prepared: joined)

        XCTAssertEqual(created.safetyWords.count, 3)
        XCTAssertEqual(created.safetyWords, joined.safetyWords)
        XCTAssertEqual(created.masterData, joined.masterData)

        // Stored keys are interchangeable: a frame sealed on A opens with B's keys, and not with another room's.
        let keysA = try XCTUnwrap(phoneA.keys(for: groupA))
        let keysB = try XCTUnwrap(phoneB.keys(for: groupB))
        let sealed = try Frame.seal(body: Bits(bytes: [0xA5, 0x5A, 0x11], count: 24), flags: 0, sentAt: Date(), keys: keysA, tagBits: 64)
        XCTAssertNotNil(Frame.open(sealed, tagBits: 64, trying: [keysB]))
        let otherRoom = try XCTUnwrap(phoneB.keys(for: groupB, room: "north"))
        XCTAssertNil(Frame.open(sealed, tagBits: 64, trying: [otherRoom]))
    }

    func testBadChecksumNamesTheProblem() throws {
        let phrase = try Phrase.generate(words: 15)
        var indices = phrase.indices
        var result: Result<Phrase, JoinProblem>?
        // Swap one word for another valid word until the checksum fails (15 of 16 swaps do).
        for candidate in 1..<1024 {
            indices[3] = (phrase.indices[3] + candidate) % 1024
            let text = indices.map(WordList.word(at:)).joined(separator: " ")
            let attempt = GroupBook.parse(text)
            if case .failure = attempt { result = attempt; break }
        }
        guard case .failure(let problem) = try XCTUnwrap(result) else { return XCTFail() }
        XCTAssertEqual(problem, .badChecksum)
        XCTAssertTrue(problem.message.contains("checksum"))
    }

    func testUnknownWordAndLengthAreNamed() throws {
        let words = try Phrase.generate(words: 10).words
        var typed = words
        typed[4] = "zzzzqx"
        XCTAssertEqual(GroupBook.parse(typed.joined(separator: " ")).failureValue, .unknownWord(position: 5, word: "zzzzqx"))
        XCTAssertTrue(JoinProblem.unknownWord(position: 5, word: "zzzzqx").message.contains("Word 5"))

        XCTAssertEqual(GroupBook.parse(words.dropLast().joined(separator: " ")).failureValue, .wrongLength(9))
        XCTAssertTrue(JoinProblem.wrongLength(9).message.contains("9"))
    }

    func testGroupsPersistAndDuplicatePhraseIsRejected() throws {
        let (vault, book) = makePhone()
        let prepared = PreparedGroup(phrase: try Phrase.generate(words: 10))
        let saved = try book.add(name: "  ", prepared: prepared)
        XCTAssertEqual(saved.name, "Group 1")

        // A new book over the same vault sees the group; the store file is not plaintext.
        let reopened = GroupBook(vault: vault)
        XCTAssertEqual(try reopened.groups().map(\.id), [saved.id])
        XCTAssertEqual(try reopened.phraseText(for: saved), prepared.phrase.text)
        let file = try Data(contentsOf: vault.storeURL)
        XCTAssertNil(file.range(of: Data("Group 1".utf8)))

        XCTAssertThrowsError(try reopened.add(name: "Again", prepared: prepared)) {
            XCTAssertEqual($0 as? JoinProblem, .alreadyJoined(name: "Group 1"))
        }
        XCTAssertEqual(try reopened.groups().count, 1)
    }

    func testWipeRemovesGroupsAndKeys() throws {
        let (vault, book) = makePhone()
        let group = try book.add(name: "Gone", prepared: PreparedGroup(phrase: try Phrase.generate(words: 10)))
        try vault.wipe()
        XCTAssertEqual(try book.groups(), [])
        XCTAssertNil(try book.keys(for: group))
        XCTAssertNil(try book.phraseText(for: group))
    }
}

private extension Result {
    var failureValue: Failure? {
        if case .failure(let e) = self { return e }
        return nil
    }
}
