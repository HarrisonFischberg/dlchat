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
    enum Status: Equatable { case off, bluetoothOff, unauthorized, searching, connecting, ready, disconnected }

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

    // MARK: Meshtastic chats (plain Meshtastic text, not sealed with a DLChat phrase)

    /// The radio's channels in use (primary first), for the Meshtastic section under the group pill.
    private(set) var channels: [Meshtastic.ChannelInfo] = []
    /// The modem preset's name ("LongFast"), which Meshtastic apps use as a default primary channel's name.
    private(set) var presetName: String?
    /// Text messages by conversation. Memory only: gone when the app closes, on forget and on wipe.
    private(set) var texts: [MeshConversation: [MeshText]] = [:]
    private(set) var unread: [MeshConversation: Int] = [:]
    /// The Meshtastic conversation Chat shows instead of the active group's chat; nil for the group.
    var open: MeshConversation?
    /// Chat is on screen showing `open`, so messages there count as read.
    var viewing = false
    static let maxTexts = 500

    /// Every private-app payload the radio hears; RootView hands it to `OnlineModel.store(wire:)`.
    @ObservationIgnored var onWire: ((Data) -> Void)?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let makeLink: () -> RadioLink
    @ObservationIgnored private var link: RadioLink?
    @ObservationIgnored private var myNode: UInt32?
    @ObservationIgnored private var configID: UInt32 = 0
    @ObservationIgnored private var seen: Set<Data> = []
    /// (from, packet id) of text messages already shown: the mesh repeats packets.
    @ObservationIgnored private var seenTexts: Set<UInt64> = []
    @ObservationIgnored private var loraRaw: Data?
    @ObservationIgnored private var positionRaw: Data?
    @ObservationIgnored private var positionShares = false
    @ObservationIgnored private var primaryChannel: (raw: Data, precision: UInt64)?
    /// Location fix tried once per connection run, so a radio that refuses it is reported, not looped on.
    @ObservationIgnored private var locationTried = false
    @ObservationIgnored private let country: () -> String?

    static let onKey = "mesh.on", radioKey = "mesh.radio"

    init(defaults: UserDefaults = .standard, country: @escaping () -> String? = { Locale.current.region?.identifier },
         makeLink: (() -> RadioLink)? = nil) {
        self.defaults = defaults
        self.country = country
        self.makeLink = makeLink ?? { MeshtasticLink() }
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
        resetSettings()
        nodes = [:]
        clearTexts()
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
        channels = []
        presetName = nil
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
            presetName = Meshtastic.presetName(currentLoRa: raw)
        case .positionConfig(let raw, let shares):
            positionRaw = raw
            positionShares = shares
        case .channel(let raw, let index, let precision):
            if index == 0 { primaryChannel = (raw, precision) }
            noteChannel(raw, index: UInt32(truncatingIfNeeded: index))
        case .configComplete(let id) where id == configID:
            status = .ready
            applying = false
            turnOffLocationIfNeeded()
        case .rebooted:
            status = .connecting
            if let saved = savedRadio { link?.connect(saved) }
        case .packet(_, Meshtastic.privateAppPort, let payload):
            receive(payload)
        case .packet(_, Meshtastic.textPort, _):
            if let packet = Meshtastic.packet(fromRadio: data) { receiveText(packet) }
        case .packet(_, Meshtastic.routingPort, _):
            if let packet = Meshtastic.packet(fromRadio: data) { receiveRouting(packet) }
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
                            latitude: node.latitude, longitude: node.longitude, lastHeard: Date(), hops: node.hops,
                            publicKey: user.lastBytes(8) ?? node.publicKey, source: .radio)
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
        clearTexts()
        seen = []
    }
}

// MARK: Meshtastic chats

extension MeshtasticModel {
    /// The radios this phone can direct-message: heard by its own radio, ones with a conversation first, then most recently heard.
    var directNodes: [MeshNode] {
        nodes.values.filter { $0.source == .radio }.sorted { a, b in
            let ca = texts[.direct(a.num)]?.last?.at, cb = texts[.direct(b.num)]?.last?.at
            if (ca != nil) != (cb != nil) { return ca != nil }
            if let ca, let cb, ca != cb { return ca > cb }
            return (a.lastHeard ?? .distantPast) > (b.lastHeard ?? .distantPast)
        }
    }

    func title(of conversation: MeshConversation) -> String {
        switch conversation {
        case .channel(let index):
            return channels.first { $0.index == index }?.title(preset: presetName) ?? "Channel \(index)"
        case .direct(let num):
            return nodes[num]?.displayName ?? MeshNode(num: num, source: .radio).displayName
        }
    }

    func channel(_ index: UInt32) -> Meshtastic.ChannelInfo? { channels.first { $0.index == index } }

    var unreadDirect: Int { unread.filter { $0.key.isDirect }.values.reduce(0, +) }

    /// Shows a conversation in Chat and marks it read.
    func openConversation(_ conversation: MeshConversation?) {
        open = conversation
        if let conversation { unread[conversation] = nil }
    }

    func setViewing(_ on: Bool) {
        viewing = on
        if on, let open { unread[open] = nil }
    }

    /// Sends a plain Meshtastic text. Returns a problem to show, or nil once the radio has it.
    func sendText(_ text: String, in conversation: MeshConversation) -> String? {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return nil }
        guard isOn else { return "The radio is off. Turn it on in Settings > Meshtastic radio." }
        guard status == .ready, let me = myNode else { return "The radio is not connected yet. Nothing was sent." }
        guard !regionUnset else { return "Set the radio's region in Settings first. Nothing was sent." }
        let bytes = body.utf8.count
        guard bytes <= Meshtastic.maxTextBytes else {
            return "Too long for Meshtastic: \(bytes) of \(Meshtastic.maxTextBytes) bytes. Shorten it to send."
        }
        let id = Self.packetID()
        let packet: Data?
        switch conversation {
        case .channel(let index):
            guard channel(index) != nil else { return "The radio no longer has this channel." }
            packet = try? Meshtastic.textPacket(body, to: Meshtastic.broadcast, channel: index, id: id, hops: Meshtastic.hopLimit(currentLoRa: loraRaw))
        case .direct(let num):
            guard !licensed else { return "The radio is in licensed (ham) mode, where private messages are not allowed. Nothing was sent." }
            guard num != me else { return "That is your own radio." }
            packet = try? Meshtastic.textPacket(body, to: num, id: id, hops: Meshtastic.hopLimit(currentLoRa: loraRaw),
                                                publicKey: nodes[num]?.publicKey)
        }
        guard let packet else { return "The radio could not take this message." }
        link?.write(packet)
        append(MeshText(packetID: id, from: me, text: body, at: Date(), outgoing: true, isPrivate: conversation.isDirect, hops: nil,
                        state: .sending), to: conversation, unread: false)
        return nil
    }

    func receiveText(_ p: Meshtastic.Packet) {
        guard let me = myNode, p.from != me, p.from != 0 else { return }
        let conversation: MeshConversation
        if p.isBroadcast {
            guard channel(p.channel) != nil else { return }
            conversation = .channel(p.channel)
        } else if p.to == me {
            conversation = .direct(p.from)
        } else {
            return  // addressed to another radio
        }
        guard seenTexts.insert(UInt64(p.from) << 32 | UInt64(p.id)).inserted || p.id == 0 else { return }
        let text = Meshtastic.cleanText(p.payload)
        guard !text.isEmpty else { return }
        if nodes[p.from] == nil { remember(MeshNode(num: p.from, lastHeard: Date(), source: .radio)) } else { nodes[p.from]?.lastHeard = Date() }
        let message = MeshText(packetID: p.id, from: p.from, text: text, at: Date(), outgoing: false,
                               isPrivate: p.pkiEncrypted, hops: p.hops, state: .received)
        append(message, to: conversation, unread: !(viewing && open == conversation))
    }

    /// An acknowledgement or delivery error for something this phone sent.
    func receiveRouting(_ p: Meshtastic.Packet) {
        guard p.requestID != 0 else { return }
        for (conversation, list) in texts {
            guard let i = list.lastIndex(where: { $0.outgoing && $0.packetID == p.requestID }) else { continue }
            let error = Meshtastic.routingError(p.payload)
            let state: MeshText.State
            if error != 0 {
                state = .failed(Meshtastic.routingProblem(error))
            } else if case .direct(let num) = conversation {
                state = p.from == num ? .delivered : (list[i].state == .delivered ? .delivered : .relayed)
            } else {
                state = .relayed
            }
            texts[conversation]?[i].state = state
            return
        }
    }

    private func noteChannel(_ raw: Data, index: UInt32) {
        channels.removeAll { $0.index == index }
        if let info = Meshtastic.channelInfo(raw) { channels.append(info) }
        channels.sort { $0.index < $1.index }
    }

    private func append(_ message: MeshText, to conversation: MeshConversation, unread isUnread: Bool) {
        var list = texts[conversation] ?? []
        list.append(message)
        if list.count > Self.maxTexts { list.removeFirst(list.count - Self.maxTexts) }
        texts[conversation] = list
        if isUnread { unread[conversation, default: 0] += 1 }
    }

    private func clearTexts() {
        texts = [:]
        unread = [:]
        open = nil
        seenTexts = []
    }
}
