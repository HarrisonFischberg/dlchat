import DLCore
import XCTest
@testable import DLChat

/// A pretend radio: answers the config request like Meshtastic firmware, and passes what one phone
/// sends to every other phone on the same "air" as a received packet.
@MainActor
final class FakeRadio: RadioLink {
    var onFound: ((RadioLinkRadio) -> Void)?
    var onState: ((RadioLinkState) -> Void)?
    var onFrame: ((Data) -> Void)?
    let node: UInt32
    var licensed = false
    var air: [FakeRadio] = []
    private(set) var written: [Data] = []
    private(set) var scanning = false
    let radio = RadioLinkRadio(id: UUID(), name: "Heltec 1234")

    init(node: UInt32) { self.node = node }

    func scan() { scanning = true; onState?(.scanning); onFound?(radio) }
    func connect(_ id: UUID) { onState?(.connecting); onState?(.ready) }
    func disconnect() { scanning = false }
    func write(_ data: Data) {
        written.append(data)
        guard let fields = Meshtastic.Reader.fields(data) else { return }
        if let id = fields.varint(3) {  // want_config_id
            var my = Meshtastic.Writer(); my.varint(field: 1, UInt64(node))
            var f = Meshtastic.Writer(); f.bytes(field: 3, my.data); onFrame?(f.data)
            var user = Meshtastic.Writer(); user.bytes(field: 2, Data("Porch radio".utf8)); user.varint(field: 6, licensed ? 1 : 0)
            var info = Meshtastic.Writer(); info.varint(field: 1, UInt64(node)); info.bytes(field: 2, user.data)
            var g = Meshtastic.Writer(); g.bytes(field: 4, info.data); onFrame?(g.data)
            var done = Meshtastic.Writer(); done.varint(field: 7, id); onFrame?(done.data)
        } else if let packet = fields.bytes(1) {
            var p = Meshtastic.Reader.fields(packet) ?? []
            p.insert(Meshtastic.Field(number: 1, value: .fixed32(node)), at: 0)  // the firmware fills in "from"
            var rebuilt = Meshtastic.Writer()
            for f in p {
                switch f.value {
                case .fixed32(let v): rebuilt.fixed32(field: f.number, v)
                case .varint(let v): rebuilt.varint(field: f.number, v)
                case .bytes(let v): rebuilt.bytes(field: f.number, v)
                case .fixed64: break
                }
            }
            var out = Meshtastic.Writer(); out.bytes(field: 2, rebuilt.data)
            for other in air where other !== self { other.onFrame?(out.data) }
        }
    }
}

@MainActor
final class MeshtasticModelTests: XCTestCase {
    private var cleanup: [() -> Void] = []
    override func tearDown() { cleanup.forEach { $0() }; cleanup = [] }

    private func defaults() -> UserDefaults {
        let suite = "dlchat.mesh.tests.\(UUID().uuidString)"
        cleanup.append { UserDefaults().removePersistentDomain(forName: suite) }
        return UserDefaults(suiteName: suite)!
    }

    private struct Phone { let groups: GroupModel; let online: OnlineModel; let mesh: MeshtasticModel; let radio: FakeRadio }

    private func phone(_ phrase: Phrase, node: UInt32, licensed: Bool = false) throws -> Phone {
        let dir = FileManager.default.temporaryDirectory.appending(path: "dlchat-mesh-\(UUID().uuidString)", directoryHint: .isDirectory)
        let vault = Vault(service: "app.dlchat.tests.\(UUID().uuidString)", directory: dir)
        cleanup.append { try? vault.wipe() }
        _ = try GroupBook(vault: vault).add(name: "Porch", prepared: PreparedGroup(phrase: phrase))
        let groups = GroupModel(vault: vault)
        let d = defaults()
        d.set(false, forKey: OnlineModel.torKey)
        let online = OnlineModel(groups: groups, defaults: d)
        let radio = FakeRadio(node: node)
        radio.licensed = licensed
        let mesh = MeshtasticModel(defaults: d) { radio }
        mesh.onWire = { online.store(wire: $0) }
        return Phone(groups: groups, online: online, mesh: mesh, radio: radio)
    }

    private func wire(_ text: String, _ p: Phone) throws -> Data {
        let keys = p.groups.keySets().first { $0.room == "" }!.keys
        return NearbyWire.wire(frame: try Composer.composeNearby(text: text, keys: keys), ttl: 0)
    }

    func testOffByDefaultAndTouchesNoBluetooth() {
        var made = false
        let mesh = MeshtasticModel(defaults: defaults()) { made = true; return FakeRadio(node: 1) }
        XCTAssertFalse(mesh.isOn)
        XCTAssertEqual(mesh.status, .off)
        XCTAssertFalse(made, "no Bluetooth (and no permission prompt) until the person turns it on")
        XCTAssertFalse(mesh.send(Data([1, 2, 3])))
    }

    func testPairsAndBecomesReadyAfterTheHandshake() throws {
        let p = try phone(try Phrase.generate(words: 10), node: 0xA1)
        p.mesh.setOn(true)
        XCTAssertTrue(p.radio.scanning)
        XCTAssertEqual(p.mesh.radios.map(\.name), ["Heltec 1234"])
        p.mesh.choose(p.mesh.radios[0])
        XCTAssertEqual(p.mesh.status, .ready)
        XCTAssertEqual(p.mesh.radioName, "Porch radio")
        XCTAssertTrue(p.mesh.isReady)
        XCTAssertNotNil(p.mesh.savedRadio, "remembered for next launch")
    }

    func testMessageTravelsBetweenTwoPhonesByRadio() throws {
        let phrase = try Phrase.generate(words: 10)
        let a = try phone(phrase, node: 0xA1), b = try phone(phrase, node: 0xB2)
        a.radio.air = [a.radio, b.radio]; b.radio.air = a.radio.air
        for p in [a, b] { p.mesh.setOn(true); p.mesh.choose(p.mesh.radios[0]) }
        XCTAssertTrue(a.mesh.send(try wire("need water at north gate", a)))
        let got = b.groups.chatMessages(groupID: b.groups.groups[0].id)
        XCTAssertEqual(got.map(\.text), ["need water at north gate"])
        XCTAssertFalse(got[0].isOutgoing)
    }

    func testAnotherGroupsMessageIsIgnored() throws {
        let a = try phone(try Phrase.generate(words: 10), node: 0xA1), b = try phone(try Phrase.generate(words: 10), node: 0xB2)
        a.radio.air = [a.radio, b.radio]; b.radio.air = a.radio.air
        for p in [a, b] { p.mesh.setOn(true); p.mesh.choose(p.mesh.radios[0]) }
        XCTAssertTrue(a.mesh.send(try wire("not for you", a)))
        XCTAssertTrue(b.groups.chatMessages(groupID: b.groups.groups[0].id).isEmpty)
    }

    func testLicensedRadioNeverSends() throws {
        let p = try phone(try Phrase.generate(words: 10), node: 0xA1, licensed: true)
        p.mesh.setOn(true); p.mesh.choose(p.mesh.radios[0])
        XCTAssertTrue(p.mesh.licensed)
        XCTAssertFalse(p.mesh.isReady)
        let before = p.radio.written.count
        XCTAssertFalse(p.mesh.send(try wire("hello", p)))
        XCTAssertEqual(p.radio.written.count, before, "nothing written to a ham-mode radio")
        XCTAssertNotNil(p.mesh.problem)
    }

    func testTooLongForOnePacketIsRefused() throws {
        let p = try phone(try Phrase.generate(words: 10), node: 0xA1)
        p.mesh.setOn(true); p.mesh.choose(p.mesh.radios[0])
        XCTAssertFalse(p.mesh.send(Data(count: Meshtastic.maxPayload + 1)))
        XCTAssertEqual(p.mesh.problem, "Too long for the radio. Shorten the message to send it by radio.")
    }

    func testSentByRadioIsRecordedThatWayWhenOffline() async throws {
        let p = try phone(try Phrase.generate(words: 10), node: 0xA1)
        p.mesh.setOn(true); p.mesh.choose(p.mesh.radios[0])
        let w = try wire("by radio", p)
        XCTAssertTrue(p.mesh.send(w))
        _ = await p.online.send(wire: w, keySet: p.groups.keySets().first { $0.room == "" }!, sentBy: "radio")
        XCTAssertEqual(p.groups.chatMessages(groupID: p.groups.groups[0].id).first?.via, "radio", "not 'waiting for a connection'")
    }

    func testWipeForgetsTheRadio() throws {
        let p = try phone(try Phrase.generate(words: 10), node: 0xA1)
        p.mesh.setOn(true); p.mesh.choose(p.mesh.radios[0])
        p.mesh.wipe()
        XCTAssertFalse(p.mesh.isOn)
        XCTAssertNil(p.mesh.savedRadio)
        XCTAssertEqual(p.mesh.status, .off)
    }
}
