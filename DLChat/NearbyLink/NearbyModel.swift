import DLCore
import Foundation
import Observation

/// Nearby on or off, and what arrives. Off by default: advertising tells scanners nearby that a
/// DLChat phone is here. The link runs only while this is on and the app is in the foreground.
/// Frames from any group are held and passed on without being opened; only those that open with
/// one of this phone's groups are offered to the person.
@MainActor
@Observable
final class NearbyModel {
    static let defaultsKey = "relayOn"

    private(set) var isOn: Bool
    private(set) var peers = 0
    /// How many frames this phone is holding to pass on.
    private(set) var held = 0
    /// A message that arrived and opens with one of this phone's groups. Kept in memory only.
    private(set) var arrived: Data?

    @ObservationIgnored private let groups: GroupModel
    @ObservationIgnored private let decode: DecodeModel
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var link: NearbyLink?
    @ObservationIgnored private var active = true

    init(groups: GroupModel, decode: DecodeModel, defaults: UserDefaults = .standard) {
        self.groups = groups
        self.decode = decode
        self.defaults = defaults
        isOn = defaults.bool(forKey: Self.defaultsKey)
    }

    func setOn(_ on: Bool) {
        isOn = on
        defaults.set(on, forKey: Self.defaultsKey)
        refreshLink()
    }

    /// Call when the app becomes active or inactive. The link never runs in the background.
    func setActive(_ value: Bool) {
        active = value
        refreshLink()
    }

    /// Call at launch and on return to the app: drops frames older than 24 hours and counts the rest.
    func refresh() {
        var store = groups.relayStore()
        store.prune()
        groups.saveRelay(store)
        held = store.entries.count
    }

    /// A wire message came in. It is held for passing on (once) and, if it is for one of this
    /// phone's groups, offered to the person. Returns what happened.
    @discardableResult
    func receive(_ wire: Data, now: Date = Date()) -> OfferResult {
        guard let parsed = NearbyWire.parse(wire) else { return .duplicate }
        var store = groups.relayStore()
        let result = store.offer(frame: parsed.frame, ttl: parsed.ttl, now: now)
        guard result == .stored else { return result }
        groups.saveRelay(store)
        held = store.entries.count
        if decode.canRead(nearby: wire) { arrived = wire }
        if parsed.ttl > 0 {
            link?.send(NearbyWire.wire(frame: parsed.frame, ttl: parsed.ttl - 1))
        }
        return result
    }

    /// Sends a message made on this phone to the phones nearby and keeps it to hand on later.
    func send(_ wire: Data, now: Date = Date()) {
        guard let parsed = NearbyWire.parse(wire) else { return }
        var store = groups.relayStore()
        store.originate(frame: parsed.frame, now: now)
        groups.saveRelay(store)
        held = store.entries.count
        link?.send(NearbyWire.wire(frame: parsed.frame, ttl: RelayStore.startTTL - 1))
    }

    /// Opens the message that arrived, in the Receive screen.
    @discardableResult
    func openArrived() -> Bool {
        guard let wire = arrived else { return false }
        arrived = nil
        return decode.readNearby(wire)
    }

    /// Panic wipe: stop, forget the setting and anything in memory. The held frames are erased with the store.
    func wipe() {
        stopLink()
        isOn = false
        defaults.removeObject(forKey: Self.defaultsKey)
        arrived = nil
        held = 0
        peers = 0
    }

    // MARK: Private

    private func refreshLink() {
        if isOn && active { startLink() } else { stopLink() }
    }

    private func startLink() {
        guard link == nil else { return }
        let new = NearbyLink()
        new.onWire = { [weak self] wire in MainActor.assumeIsolated { _ = self?.receive(wire) } }
        new.onPeers = { [weak self] count in MainActor.assumeIsolated { self?.peers = count } }
        new.outgoing = { [weak self] in MainActor.assumeIsolated { self?.groups.relayStore().outgoing() ?? [] } }
        link = new
        new.start()
    }

    private func stopLink() {
        link?.stop()
        link = nil
        peers = 0
    }
}
