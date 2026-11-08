import XCTest
@testable import DLCore

final class RelayTests: XCTestCase {
    private let keys = Keys(phrase: try! Phrase.generate(words: 10))
    private let other = Keys(phrase: try! Phrase.generate(words: 10))
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let sentAt = Frame.epoch.addingTimeInterval(300 * 777)

    private func frameBytes(_ text: String = "relay test") throws -> Data {
        try Composer.composeNearby(text: text, keys: keys, sentAt: sentAt)
    }

    func testWireRoundTripAndRejectsNonFrames() throws {
        let frame = try frameBytes()
        let parsed = try XCTUnwrap(NearbyWire.parse(NearbyWire.wire(frame: frame, ttl: 3)))
        XCTAssertEqual(parsed.ttl, 3)
        XCTAssertEqual(parsed.frame, frame)
        XCTAssertNil(NearbyWire.parse(Data()))
        XCTAssertNil(NearbyWire.parse(Data([3, 1, 2, 3])))
        XCTAssertNil(NearbyWire.parse(Data(repeating: 7, count: NearbyWire.maxBytes + 1)))
    }

    func testIncomingHopCountIsCappedToStartTTL() throws {
        let frame = try frameBytes()
        for ttl: UInt8 in [RelayStore.startTTL + 1, 100, 255] {
            let parsed = try XCTUnwrap(NearbyWire.parse(NearbyWire.wire(frame: frame, ttl: ttl)))
            XCTAssertEqual(parsed.ttl, RelayStore.startTTL)
        }
        XCTAssertEqual(NearbyWire.parse(NearbyWire.wire(frame: frame, ttl: RelayStore.startTTL))?.ttl, RelayStore.startTTL)
    }

    func testDuplicateIsNotStoredTwice() throws {
        var store = RelayStore()
        let frame = try frameBytes()
        XCTAssertEqual(store.offer(frame: frame, ttl: 3, now: t0), .stored)
        XCTAssertEqual(store.offer(frame: frame, ttl: 4, now: t0.addingTimeInterval(60)), .duplicate)
        XCTAssertEqual(store.entries.count, 1)
    }

    func testOwnMessageHandedBackIsDuplicate() throws {
        var store = RelayStore()
        let frame = try frameBytes()
        store.originate(frame: frame, now: t0)
        XCTAssertEqual(store.offer(frame: frame, ttl: 1, now: t0.addingTimeInterval(5)), .duplicate)
    }

    func testExpiresAfter24Hours() throws {
        var store = RelayStore()
        let frame = try frameBytes()
        store.offer(frame: frame, ttl: 3, now: t0)
        XCTAssertEqual(store.outgoing(now: t0.addingTimeInterval(24 * 3600 - 1)).count, 1)
        XCTAssertEqual(store.outgoing(now: t0.addingTimeInterval(24 * 3600)).count, 0)
        store.prune(now: t0.addingTimeInterval(24 * 3600))
        XCTAssertTrue(store.entries.isEmpty)
        XCTAssertEqual(store.offer(frame: frame, ttl: 3, now: t0.addingTimeInterval(24 * 3600 + 1)), .stored)
    }

    func testOfferPrunesExpiredFirst() throws {
        var store = RelayStore()
        store.offer(frame: try frameBytes("one"), ttl: 3, now: t0)
        store.offer(frame: try frameBytes("two"), ttl: 3, now: t0.addingTimeInterval(25 * 3600))
        XCTAssertEqual(store.entries.count, 1)
    }

    func testForwardingUsesOneHopAndStopsAtZero() throws {
        var store = RelayStore()
        store.offer(frame: try frameBytes("one"), ttl: 2, now: t0)
        store.offer(frame: try frameBytes("two"), ttl: 0, now: t0)
        let out = store.outgoing(now: t0)
        XCTAssertEqual(out.count, 1)
        XCTAssertEqual(NearbyWire.parse(out[0])?.ttl, 1)
    }

    func testFullStoreDropsOldest() throws {
        var store = RelayStore()
        let base = try frameBytes()
        for i in 0..<(RelayStore.maxEntries + 3) {
            var bytes = base
            bytes[bytes.startIndex] = UInt8(i % 256)
            bytes[bytes.startIndex + 1] = UInt8(i / 256)
            store.offer(frame: bytes, ttl: 1, now: t0.addingTimeInterval(Double(i)))
        }
        XCTAssertEqual(store.entries.count, RelayStore.maxEntries)
        XCTAssertEqual(store.entries.first?.receivedAt, t0.addingTimeInterval(3))
    }

    func testCodableRoundTripAndWipe() throws {
        var store = RelayStore()
        store.offer(frame: try frameBytes(), ttl: 3, now: t0)
        let again = try JSONDecoder().decode(RelayStore.self, from: JSONEncoder().encode(store))
        XCTAssertEqual(again, store)
        store.removeAll()
        XCTAssertTrue(store.entries.isEmpty)
    }

    func testReadNearbyOpensForGroupOnly() throws {
        let wire = NearbyWire.wire(frame: try frameBytes("meet at dawn"), ttl: 2)
        XCTAssertEqual(Receiver.readNearby(wire: wire, trying: [other, keys])?.text, "meet at dawn")
        XCTAssertNil(Receiver.readNearby(wire: wire, trying: [other]))
    }
}
