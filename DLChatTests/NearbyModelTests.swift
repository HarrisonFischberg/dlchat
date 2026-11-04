import DLCore
import XCTest
@testable import DLChat

@MainActor
final class NearbyModelTests: XCTestCase {
    private var cleanup: [() -> Void] = []

    override func tearDown() {
        cleanup.forEach { $0() }
        cleanup = []
    }

    private struct Rig {
        let nearby: NearbyModel
        let compose: ComposeModel
        let groups: GroupModel
        let defaults: UserDefaults
    }

    private func makeRig() throws -> Rig {
        let dir = FileManager.default.temporaryDirectory.appending(path: "dlchat-nearby-\(UUID().uuidString)", directoryHint: .isDirectory)
        let vault = Vault(service: "app.dlchat.tests.\(UUID().uuidString)", directory: dir)
        cleanup.append { try? vault.wipe() }
        _ = try GroupBook(vault: vault).add(name: "Maple", prepared: PreparedGroup(phrase: try Phrase.generate(words: 10)))
        let groups = GroupModel(vault: vault)
        let decode = DecodeModel(groups: groups)
        decode.refreshKeys()
        let suite = "dlchat.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        cleanup.append { defaults.removePersistentDomain(forName: suite) }
        let compose = ComposeModel(groups: groups)
        compose.syncGroup()
        return Rig(nearby: NearbyModel(groups: groups, decode: decode, defaults: defaults), compose: compose, groups: groups, defaults: defaults)
    }

    /// A frame sealed for a group this phone is not in: opaque to it.
    private func foreignWire(ttl: UInt8) throws -> Data {
        let keys = Keys(phrase: try Phrase.generate(words: 10))
        return NearbyWire.wire(frame: try Composer.composeNearby(text: "not for you", keys: keys), ttl: ttl)
    }

    func testOffByDefault() throws {
        let rig = try makeRig()
        XCTAssertFalse(rig.nearby.isOn)
        XCTAssertFalse(rig.defaults.bool(forKey: NearbyModel.defaultsKey))
    }

    func testForeignFrameIsHeldOnceAndNotOffered() throws {
        let rig = try makeRig()
        let wire = try foreignWire(ttl: 3)
        XCTAssertEqual(rig.nearby.receive(wire), .stored)
        XCTAssertEqual(rig.nearby.receive(wire), .duplicate)
        XCTAssertEqual(rig.nearby.held, 1)
        XCTAssertNil(rig.nearby.arrived)
        XCTAssertEqual(rig.groups.relayStore().entries.count, 1)
    }

    func testOnlyFramesWithValidShapeAreAccepted() throws {
        let rig = try makeRig()
        XCTAssertEqual(rig.nearby.receive(Data([1, 2, 3, 4])), .duplicate)
        XCTAssertEqual(rig.nearby.held, 0)
        XCTAssertTrue(rig.groups.relayStore().entries.isEmpty)
    }

    func testFrameForTheGroupIsOfferedAndOpens() throws {
        let rig = try makeRig()
        rig.compose.text = "meet at the bridge"
        let wire = try XCTUnwrap(rig.compose.prepareNearby())
        // A neighbour's copy arriving here (not sent from this phone).
        XCTAssertEqual(rig.nearby.receive(wire), .stored)
        XCTAssertNotNil(rig.nearby.arrived)
        XCTAssertTrue(rig.nearby.openArrived())
        XCTAssertNil(rig.nearby.arrived)
    }

    func testOwnMessageHandedBackIsNotStoredAgain() throws {
        let rig = try makeRig()
        rig.compose.text = "hello"
        let wire = try XCTUnwrap(rig.compose.prepareNearby())
        rig.nearby.send(wire)
        XCTAssertEqual(rig.nearby.held, 1)
        XCTAssertEqual(rig.nearby.receive(wire), .duplicate)
        XCTAssertNil(rig.nearby.arrived)
    }

    func testHeldFramesExpireAfter24Hours() throws {
        let rig = try makeRig()
        let start = Date()
        rig.nearby.receive(try foreignWire(ttl: 3), now: start)
        var store = rig.groups.relayStore()
        XCTAssertEqual(store.outgoing(now: start.addingTimeInterval(23 * 3600)).count, 1)
        store.prune(now: start.addingTimeInterval(24 * 3600 + 1))
        XCTAssertTrue(store.entries.isEmpty)
        rig.groups.saveRelay(store)
        rig.nearby.refresh()
        XCTAssertEqual(rig.nearby.held, 0)
    }

    func testWipeTurnsItOffAndErasesWhatWasHeld() throws {
        let rig = try makeRig()
        rig.nearby.setOn(true)
        rig.nearby.receive(try foreignWire(ttl: 3))
        rig.nearby.wipe()
        XCTAssertFalse(rig.nearby.isOn)
        XCTAssertEqual(rig.nearby.held, 0)
        rig.groups.wipeEverything()
        XCTAssertTrue(rig.groups.relayStore().entries.isEmpty)
        XCTAssertFalse(rig.defaults.bool(forKey: NearbyModel.defaultsKey))
    }

    func testDisplayNameIsRandomHexAndDiffersEachSession() {
        let a = NearbyLink.randomName()
        let b = NearbyLink.randomName()
        XCTAssertEqual(a.count, 8)
        XCTAssertNotNil(a.range(of: "^[0-9a-f]{8}$", options: .regularExpression))
        XCTAssertNotEqual(a, b)
    }
}
