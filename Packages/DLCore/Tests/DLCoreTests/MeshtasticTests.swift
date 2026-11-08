import XCTest
@testable import DLCore

final class MeshtasticTests: XCTestCase {
    func testWantConfigBytes() {
        XCTAssertEqual([UInt8](Meshtastic.wantConfig(id: 1)), [0x18, 0x01])
        XCTAssertEqual([UInt8](Meshtastic.wantConfig(id: 300)), [0x18, 0xAC, 0x02])
    }

    /// Worked out by hand from the field numbers: ToRadio.packet(1) { to(2) fixed32, decoded(4) {
    /// portnum(1)=256, payload(2) }, id(6) fixed32, hop_limit(9)=3 }.
    func testBroadcastPacketBytes() throws {
        let bytes = [UInt8](try Meshtastic.broadcastPacket(payload: Data([0xAA]), id: 0x0102_0304))
        XCTAssertEqual(bytes, [0x0A, 0x14,
                               0x15, 0xFF, 0xFF, 0xFF, 0xFF,
                               0x22, 0x06, 0x08, 0x80, 0x02, 0x12, 0x01, 0xAA,
                               0x35, 0x04, 0x03, 0x02, 0x01,
                               0x48, 0x03])
    }

    func testSizeLimits() {
        XCTAssertThrowsError(try Meshtastic.broadcastPacket(payload: Data(count: 234), id: 1))
        XCTAssertThrowsError(try Meshtastic.broadcastPacket(payload: Data(), id: 1))
        XCTAssertNoThrow(try Meshtastic.broadcastPacket(payload: Data(count: 233), id: 1))
    }

    /// A received packet is a FromRadio.packet(2) carrying from(1); build one with our writer.
    func testParsesAReceivedPacket() {
        var data = Meshtastic.Writer(); data.varint(field: 1, 256); data.bytes(field: 2, Data([1, 2, 3]))
        var packet = Meshtastic.Writer(); packet.fixed32(field: 1, 0xDEAD_BEEF); packet.fixed32(field: 2, Meshtastic.broadcast)
        packet.bytes(field: 4, data.data); packet.fixed32(field: 6, 7); packet.varint(field: 9, 2)
        var from = Meshtastic.Writer(); from.varint(field: 1, 42); from.bytes(field: 2, packet.data)
        XCTAssertEqual(Meshtastic.parse(from.data), .packet(from: 0xDEAD_BEEF, port: 256, payload: Data([1, 2, 3])))
    }

    func testEncryptedPacketIsOther() {
        var packet = Meshtastic.Writer(); packet.fixed32(field: 1, 5); packet.bytes(field: 5, Data([9, 9]))
        var from = Meshtastic.Writer(); from.bytes(field: 2, packet.data)
        XCTAssertEqual(Meshtastic.parse(from.data), .other)
    }

    func testParsesHandshakeAndLicensedFlag() {
        var my = Meshtastic.Writer(); my.varint(field: 1, 0x1234_5678)
        var f1 = Meshtastic.Writer(); f1.bytes(field: 3, my.data)
        XCTAssertEqual(Meshtastic.parse(f1.data), .myInfo(nodeNum: 0x1234_5678))

        var user = Meshtastic.Writer(); user.bytes(field: 1, Data("!12345678".utf8))
        user.bytes(field: 2, Data("Porch radio".utf8)); user.bytes(field: 3, Data("PR".utf8)); user.varint(field: 6, 1)
        var node = Meshtastic.Writer(); node.varint(field: 1, 0x1234_5678); node.bytes(field: 2, user.data); node.varint(field: 9, 0)
        var f2 = Meshtastic.Writer(); f2.bytes(field: 4, node.data)
        XCTAssertEqual(Meshtastic.parse(f2.data), .nodeInfo(num: 0x1234_5678, longName: "Porch radio", shortName: "PR", isLicensed: true))

        var f3 = Meshtastic.Writer(); f3.varint(field: 7, 99)
        XCTAssertEqual(Meshtastic.parse(f3.data), .configComplete(id: 99))
        var f4 = Meshtastic.Writer(); f4.varint(field: 1, 3); f4.varint(field: 8, 1)
        XCTAssertEqual(Meshtastic.parse(f4.data), .rebooted)
    }

    func testSkipsUnknownFieldsAndRejectsGarbage() {
        var f = Meshtastic.Writer(); f.varint(field: 1, 5); f.bytes(field: 11, Data([1, 2])); f.fixed32(field: 13, 1)
        XCTAssertEqual(Meshtastic.parse(f.data), .other)
        XCTAssertNil(Meshtastic.parse(Data([0x12, 0x05, 0x01])))  // length runs past the end
        XCTAssertNil(Meshtastic.parse(Data([0x0B])))              // group wire type
        XCTAssertNil(Meshtastic.parse(Data([0x80])))              // varint never ends
    }

    func testRoundTripsADLChatWire() throws {
        let keys = Keys(phrase: try Phrase.generate(words: 10))
        let wire = NearbyWire.wire(frame: try Composer.composeNearby(text: "need water at north gate", keys: keys), ttl: 0)
        XCTAssertLessThanOrEqual(wire.count, Meshtastic.maxPayload, "a short message fits one packet")
        let out = try Meshtastic.broadcastPacket(payload: wire, id: 9)
        // The radio echoes our packet back as FromRadio.packet; same MeshPacket bytes.
        let packet = try XCTUnwrap(Meshtastic.Reader.fields(out)?.bytes(1))
        var from = Meshtastic.Writer(); from.bytes(field: 2, packet)
        guard case .packet(_, 256, let payload)? = Meshtastic.parse(from.data) else { return XCTFail() }
        XCTAssertEqual(Receiver.readNearby(wire: payload, trying: [keys])?.text, "need water at north gate")
    }
}
