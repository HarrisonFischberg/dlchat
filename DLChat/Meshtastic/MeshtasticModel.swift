import DLCore
import Foundation
import Observation

/// A Meshtastic LoRa radio as one more way to carry DLChat's sealed messages, off by default. When
/// on and paired, Chat sends each message to the radio as a private-app broadcast on its primary
/// channel, and anything the radio hears that opens with one of this phone's groups is stored like
/// any other message. Never sends while the radio is in licensed (ham) mode, where encryption is not allowed.
///
/// Setup on pairing, so the Meshtastic app is not needed: a radio with no region gets one from the phone's
/// country, after the person confirms (a wrong region is illegal to transmit on); location sharing is turned
/// off on its own (GPS off, no fixed position, primary channel shares no position).
@MainActor
@Observable
final class MeshtasticModel {
    enum Status: Equatable {
        case off, bluetoothOff, unauthorized, searching, connecting, ready, disconnected
        /// Another app on this iPhone (usually the Meshtastic app) holds the radio; DLChat waits for it.
        case busy
        /// DLChat let go of the radio so another app can use it: on request, or while DLChat is in the background.
        case released
    }

    private(set) var isOn: Bool
    private(set) var status: Status = .off
    private(set) var radios: [RadioLinkRadio] = []
    /// The paired radio's name, once it has said it.
    private(set) var radioName: String?
    /// The radio is set to licensed (ham) mode: DLChat will not send through it.
    private(set) var licensed = false
    private(set) var problem: String?
    /// The radio said it has no LoRa region, so it cannot transmit yet. False until its settings arrive.
    private(set) var regionUnset = false
    /// What DLChat did about the radio's location sharing, to show in Settings.
    private(set) var locationNote: String?
    /// A setting change was sent and the radio is applying it (it may restart).
    private(set) var applying = false
    /// Other radios this radio has heard, for the Mesh Map. Memory only; cleared on forget and wipe.
    private(set) var nodes: [UInt32: MeshNode] = [:]
    static let maxNodes = 1000

    /// Every private-app payload the radio hears; RootView hands it to `OnlineModel.store(wire:)`.
    @ObservationIgnored var onWire: ((Data) -> Void)?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let makeLink: () -> RadioLink
    @ObservationIgnored private var link: RadioLink?
    @ObservationIgnored private var myNode: UInt32?
    @ObservationIgnored private var configID: UInt32 = 0
    @ObservationIgnored private var seen: Set<Data> = []
    @ObservationIgnored private var loraRaw: Data?
    @ObservationIgnored private var positionRaw: Data?
    @ObservationIgnored private var positionShares = false
    @ObservationIgnored private var primaryChannel: (raw: Data, precision: UInt64)?
    /// Location fix tried once per connection run, so a radio that refuses it is reported, not looped on.
    @ObservationIgnored private var locationTried = false
    @ObservationIgnored private let country: () -> String?

    /// The person tapped "Let go of radio": stays let go until they tap "Use radio here" or pick a radio.
    private(set) var letGoByHand = false
    /// Let go of the radio while DLChat is in the background, so the Meshtastic app can use it.
    private(set) var letsGoInBackground: Bool
    /// Let go because DLChat went to the background; taken back when it returns.
    @ObservationIgnored private var letGoForBackground = false

    static let onKey = "mesh.on", radioKey = "mesh.radio", backgroundKey = "mesh.letGoInBackground"

    init(defaults: UserDefaults = .standard, country: @escaping () -> String? = { Locale.current.region?.identifier },
         makeLink: (() -> RadioLink)? = nil) {
        self.defaults = defaults
        self.country = country
        self.makeLink = makeLink ?? { MeshtasticLink() }
        letsGoInBackground = defaults.object(forKey: Self.backgroundKey) as? Bool ?? true
        // On by default (owner decision 2026-11-08): once a radio is chosen, DLChat keeps reconnecting to it.
        let chosen = defaults.object(forKey: Self.onKey) != nil
        isOn = chosen ? defaults.bool(forKey: Self.onKey) : Self.onByDefault
        // A default (never-touched) setting waits for `startIfWanted()`, so iOS asks for Bluetooth after setup, not at first launch.
        if isOn && chosen { start() }
    }

    var savedRadio: UUID? { defaults.string(forKey: Self.radioKey).flatMap(UUID.init(uuidString:)) }
    var isReady: Bool { status == .ready && !licensed && !regionUnset }

    /// The region DLChat would set from the phone's country, or nil when it will not guess.
    var suggestedRegion: (code: UInt64, name: String)? { country().flatMap(Meshtastic.region(forCountry:)) }

    /// Sets the suggested region on a radio that has none. The radio restarts to apply it.
    func setSuggestedRegion() {
        guard regionUnset, let node = myNode, let raw = loraRaw, let region = suggestedRegion else { return }
        applying = true
        link?.write(Meshtastic.adminPacket(Meshtastic.setRegion(region.code, currentLoRa: raw), to: node, id: Self.packetID()))
        askForConfig()
    }

    /// shortcut: the demo vault (UI tests, screenshots) keeps the radio off so no Bluetooth prompt covers the screens.
    static var onByDefault: Bool { !ProcessInfo.processInfo.arguments.contains("-seed-demo") }

    /// Starts the radio if it is on and not running yet. RootView calls it once a group exists.
    func startIfWanted() { if isOn { start() } }

    func setOn(_ on: Bool) {
        isOn = on
        defaults.set(on, forKey: Self.onKey)
        if on { start() } else { stop() }
    }

    func setLetsGoInBackground(_ on: Bool) {
        letsGoInBackground = on
        defaults.set(on, forKey: Self.backgroundKey)
    }

    // MARK: Sharing the radio with other apps

    /// A radio serves one app at a time. Lets go cleanly (the radio is told first) so the Meshtastic
    /// app, or anything else, can connect, and stays let go until `useHere()`.
    func letGo() {
        guard isOn, savedRadio != nil else { return }
        letGoByHand = true
        release()
    }

    /// Takes the radio back after `letGo()`, or while it is busy. `evenIfBusy` connects although another
    /// app on this iPhone holds it; both then share it, and each may miss some messages.
    func useHere(evenIfBusy: Bool = false) {
        guard isOn, let saved = savedRadio else { return }
        letGoByHand = false
        letGoForBackground = false
        status = .connecting
        link?.connect(saved, evenIfBusy: evenIfBusy)
    }

    /// RootView reports when DLChat enters or leaves the background.
    func setForeground(_ active: Bool) {
        if active {
            guard letGoForBackground else { return }
            letGoForBackground = false
            if !letGoByHand { useHere() }
        } else {
            guard letsGoInBackground, isOn, savedRadio != nil, !letGoByHand, status != .released else { return }
            letGoForBackground = true
            release()
        }
    }

    private func release() {
        link?.disconnect()
        status = .released
        problem = nil
        resetSettings()  // read fresh when taken back; another app may have changed them
    }

    func choose(_ radio: RadioLinkRadio) {
        letGoByHand = false
        letGoForBackground = false
        if status == .released { status = .connecting }
        defaults.set(radio.id.uuidString, forKey: Self.radioKey)
        radioName = radio.name
        link?.connect(radio.id)
    }

    func forget() {
        letGoByHand = false
        letGoForBackground = false
        if status == .released { status = .searching }
        defaults.removeObject(forKey: Self.radioKey)
        link?.disconnect()
        radioName = nil
        licensed = false
        myNode = nil
        resetSettings()
        nodes = [:]
        radios = []
        link?.scan()
    }

    // MARK: Send

    /// Hands a sealed Nearby wire message to the radio. False (with `problem` set) if it cannot go.
    @discardableResult
    func send(_ wire: Data) -> Bool {
        guard isOn, status == .ready else { return false }
        guard !licensed else { problem = "The radio is in licensed (ham) mode, where encrypted messages are not allowed. Nothing was sent by radio."; return false }
        guard !regionUnset else { problem = "Set the radio's region in Settings first. Nothing was sent by radio."; return false }
        guard wire.count <= Meshtastic.maxPayload else { problem = "Too long for the radio. Shorten the message to send it by radio."; return false }
        guard let packet = try? Meshtastic.broadcastPacket(payload: wire, id: Self.packetID(),
                                                           hops: Meshtastic.hopLimit(currentLoRa: loraRaw)) else { return false }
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
        letGoByHand = false
        letGoForBackground = false
        link?.disconnect()
        link = nil
        status = .off
        radios = []
        problem = nil
    }

    private func linkState(_ state: RadioLinkState) {
        // Let go on purpose: late reports from the old link do not change that.
        guard status != .released else { return }
        switch state {
        case .bluetoothOff: status = .bluetoothOff
        case .unauthorized: status = .unauthorized
        case .idle, .scanning: status = savedRadio == nil ? .searching : .connecting
        case .connecting: status = .connecting
        case .busy: status = .busy
        case .disconnected: status = .disconnected
        case .ready:
            askForConfig()
        }
    }

    /// Ask for the radio's state; it answers with who it is and its settings, then config_complete_id.
    private func askForConfig() {
        configID = Self.packetID()
        link?.write(Meshtastic.wantConfig(id: configID))
    }

    private static func packetID() -> UInt32 { UInt32.random(in: 1...UInt32.max) }

    private func resetSettings() {
        regionUnset = false
        loraRaw = nil
        positionRaw = nil
        positionShares = false
        primaryChannel = nil
        locationTried = false
        locationNote = nil
        applying = false
    }

    /// GPS off, no fixed position, and no position on the primary channel, in one saved batch.
    private func turnOffLocationIfNeeded() {
        let channelShares = (primaryChannel?.precision ?? 0) != 0
        guard positionShares || channelShares else {
            if locationTried { locationNote = "Location sharing turned off on this radio." }
            return
        }
        guard !locationTried else {
            locationNote = "DLChat could not turn off location sharing on this radio. Turn it off in the Meshtastic app before using it."
            return
        }
        guard let node = myNode else { return }
        locationTried = true
        applying = true
        locationNote = "Turning off location sharing on this radio…"
        var changes: [Data] = []
        if positionShares, let raw = positionRaw { changes.append(Meshtastic.locationOff(currentPosition: raw)) }
        if channelShares, let raw = primaryChannel?.raw, let admin = Meshtastic.channelWithoutPosition(currentChannel: raw) { changes.append(admin) }
        for admin in [Meshtastic.beginEdit] + changes + [Meshtastic.commitEdit] {
            link?.write(Meshtastic.adminPacket(admin, to: node, id: Self.packetID()))
        }
        askForConfig()  // read the settings back to confirm; a restart asks again on reconnect
    }

    private func frame(_ data: Data) {
        let parsed = Meshtastic.parse(data)
        if case .nodeInfo(let num, _, _, _) = parsed, num != myNode, let node = Meshtastic.meshNode(fromNodeInfo: data) {
            remember(node)
        }
        switch parsed {
        case .myInfo(let num):
            myNode = num
        case .nodeInfo(let num, let longName, _, let isLicensed) where num == myNode:
            if !longName.isEmpty { radioName = longName }
            licensed = isLicensed
        case .loraConfig(let raw, let region):
            loraRaw = raw
            regionUnset = region == 0
        case .positionConfig(let raw, let shares):
            positionRaw = raw
            positionShares = shares
        case .channel(let raw, 0, let precision):
            primaryChannel = (raw, precision)
        case .configComplete(let id) where id == configID && status != .released:
            status = .ready
            applying = false
            turnOffLocationIfNeeded()
        case .rebooted:
            guard status != .released else { break }
            status = .connecting
            if let saved = savedRadio { link?.connect(saved) }
        case .packet(_, Meshtastic.privateAppPort, let payload):
            receive(payload)
        case .packet(let from, Meshtastic.positionPort, let payload) where from != myNode && from != 0:
            // A radio broadcast where it is: update or add it.
            let (lat, lon) = Meshtastic.coordinates(Meshtastic.Reader.fields(payload) ?? [])
            var node = nodes[from] ?? MeshNode(num: from, source: .radio)
            if lat != nil { node.latitude = lat; node.longitude = lon }
            node.lastHeard = Date()
            remember(node)
        case .packet(let from, Meshtastic.nodeInfoPort, let payload) where from != myNode && from != 0:
            let user = Meshtastic.Reader.fields(payload) ?? []
            var node = nodes[from] ?? MeshNode(num: from, source: .radio)
            node = MeshNode(num: from, longName: user.string(2) ?? node.longName, shortName: user.string(3) ?? node.shortName,
                            latitude: node.latitude, longitude: node.longitude, lastHeard: Date(), hops: node.hops, source: .radio)
            remember(node)
        default:
            break
        }
    }

    private func remember(_ node: MeshNode) {
        guard nodes[node.num] != nil || nodes.count < Self.maxNodes else { return }
        nodes[node.num] = node
    }

    private func receive(_ wire: Data) {
        guard seen.insert(wire).inserted else { return }  // our own echo, or a repeat from another hop
        onWire?(wire)
    }

    /// Panic wipe and duress: disconnect and forget the radio and the setting.
    func wipe() {
        stop()
        defaults.removeObject(forKey: Self.radioKey)
        defaults.set(false, forKey: Self.onKey)  // a wipe leaves the radio off, like online chat
        isOn = false
        radioName = nil
        licensed = false
        myNode = nil
        resetSettings()
        nodes = [:]
        seen = []
    }
}
