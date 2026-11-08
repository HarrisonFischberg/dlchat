import DLCore
import Foundation
import Observation

/// A Meshtastic LoRa radio as one more way to carry DLChat's sealed messages, off by default. When
/// on and paired, Chat sends each message to the radio as a private-app broadcast on its primary
/// channel, and anything the radio hears that opens with one of this phone's groups is stored like
/// any other message. Never sends while the radio is in licensed (ham) mode, where encryption is not allowed.
@MainActor
@Observable
final class MeshtasticModel {
    enum Status: Equatable { case off, bluetoothOff, unauthorized, searching, connecting, ready, disconnected }

    private(set) var isOn: Bool
    private(set) var status: Status = .off
    private(set) var radios: [RadioLinkRadio] = []
    /// The paired radio's name, once it has said it.
    private(set) var radioName: String?
    /// The radio is set to licensed (ham) mode: DLChat will not send through it.
    private(set) var licensed = false
    private(set) var problem: String?

    /// Every private-app payload the radio hears; RootView hands it to `OnlineModel.store(wire:)`.
    @ObservationIgnored var onWire: ((Data) -> Void)?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let makeLink: () -> RadioLink
    @ObservationIgnored private var link: RadioLink?
    @ObservationIgnored private var myNode: UInt32?
    @ObservationIgnored private var configID: UInt32 = 0
    @ObservationIgnored private var seen: Set<Data> = []

    static let onKey = "mesh.on", radioKey = "mesh.radio"

    init(defaults: UserDefaults = .standard, makeLink: (() -> RadioLink)? = nil) {
        self.defaults = defaults
        self.makeLink = makeLink ?? { MeshtasticLink() }
        isOn = defaults.bool(forKey: Self.onKey)
        if isOn { start() }
    }

    var savedRadio: UUID? { defaults.string(forKey: Self.radioKey).flatMap(UUID.init(uuidString:)) }
    var isReady: Bool { status == .ready && !licensed }

    func setOn(_ on: Bool) {
        isOn = on
        defaults.set(on, forKey: Self.onKey)
        if on { start() } else { stop() }
    }

    func choose(_ radio: RadioLinkRadio) {
        defaults.set(radio.id.uuidString, forKey: Self.radioKey)
        radioName = radio.name
        link?.connect(radio.id)
    }

    func forget() {
        defaults.removeObject(forKey: Self.radioKey)
        link?.disconnect()
        radioName = nil
        licensed = false
        myNode = nil
        radios = []
        link?.scan()
    }

    // MARK: Send

    /// Hands a sealed Nearby wire message to the radio. False (with `problem` set) if it cannot go.
    @discardableResult
    func send(_ wire: Data) -> Bool {
        guard isOn, status == .ready else { return false }
        guard !licensed else { problem = "The radio is in licensed (ham) mode, where encrypted messages are not allowed. Nothing was sent by radio."; return false }
        guard wire.count <= Meshtastic.maxPayload else { problem = "Too long for the radio. Shorten the message to send it by radio."; return false }
        guard let packet = try? Meshtastic.broadcastPacket(payload: wire, id: UInt32.random(in: 1...UInt32.max)) else { return false }
        seen.insert(wire)
        problem = nil
        link?.write(packet)
        return true
    }

    // MARK: Link

    private func start() {
        guard link == nil else { return }
        let link = makeLink()
        self.link = link
        link.onFound = { [weak self] radio in
            guard let self, !self.radios.contains(where: { $0.id == radio.id }) else { return }
            self.radios.append(radio)
        }
        link.onState = { [weak self] in self?.linkState($0) }
        link.onFrame = { [weak self] in self?.frame($0) }
        if let saved = savedRadio { link.connect(saved) } else { link.scan() }
    }

    private func stop() {
        link?.disconnect()
        link = nil
        status = .off
        radios = []
        problem = nil
    }

    private func linkState(_ state: RadioLinkState) {
        switch state {
        case .bluetoothOff: status = .bluetoothOff
        case .unauthorized: status = .unauthorized
        case .idle, .scanning: status = savedRadio == nil ? .searching : .connecting
        case .connecting: status = .connecting
        case .disconnected: status = .disconnected
        case .ready:
            // Ask for the radio's state; it answers with who it is, then config_complete_id.
            configID = UInt32.random(in: 1...UInt32.max)
            link?.write(Meshtastic.wantConfig(id: configID))
        }
    }

    private func frame(_ data: Data) {
        switch Meshtastic.parse(data) {
        case .myInfo(let num):
            myNode = num
        case .nodeInfo(let num, let longName, _, let isLicensed) where num == myNode:
            if !longName.isEmpty { radioName = longName }
            licensed = isLicensed
        case .configComplete(let id) where id == configID:
            status = .ready
        case .rebooted:
            status = .connecting
            if let saved = savedRadio { link?.connect(saved) }
        case .packet(_, Meshtastic.privateAppPort, let payload):
            receive(payload)
        default:
            break
        }
    }

    private func receive(_ wire: Data) {
        guard seen.insert(wire).inserted else { return }  // our own echo, or a repeat from another hop
        onWire?(wire)
    }

    /// Panic wipe and duress: disconnect and forget the radio and the setting.
    func wipe() {
        stop()
        [Self.onKey, Self.radioKey].forEach(defaults.removeObject(forKey:))
        isOn = false
        radioName = nil
        licensed = false
        myNode = nil
        seen = []
    }
}
