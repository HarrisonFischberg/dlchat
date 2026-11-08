import DLCore
import Foundation
import MultipeerConnectivity

/// Short-range phone-to-phone link. Sends and receives only `NearbyWire` bytes, which are sealed
/// frames this phone cannot read for other groups. The display name is random for each session and
/// carries nothing about the person. Sessions require encryption. Foreground use only: the owner
/// of this object stops it when the app is not active.
final class NearbyLink: NSObject {
    static let serviceType = "dlchat"

    /// Called on the main queue with the bytes of every well-formed wire message that arrives.
    var onWire: ((Data) -> Void)?
    /// Called on the main queue when the number of connected phones changes.
    var onPeers: ((Int) -> Void)?
    /// The wire messages to offer a phone that has just connected.
    var outgoing: (() -> [Data])?

    private let me: MCPeerID
    private let session: MCSession
    private let advertiser: MCNearbyServiceAdvertiser
    private let browser: MCNearbyServiceBrowser

    override init() {
        me = MCPeerID(displayName: Self.randomName())
        session = MCSession(peer: me, securityIdentity: nil, encryptionPreference: .required)
        advertiser = MCNearbyServiceAdvertiser(peer: me, discoveryInfo: nil, serviceType: Self.serviceType)
        browser = MCNearbyServiceBrowser(peer: me, serviceType: Self.serviceType)
        super.init()
        session.delegate = self
        advertiser.delegate = self
        browser.delegate = self
    }

    /// Eight random hex characters. Not derived from the device name, the group or anything stored.
    static func randomName() -> String {
        var generator = SystemRandomNumberGenerator()
        return String(format: "%08x", UInt32.random(in: .min ... .max, using: &generator))
    }

    func start() {
        advertiser.startAdvertisingPeer()
        browser.startBrowsingForPeers()
    }

    func stop() {
        // Blocks already queued on main read these when they run: cleared, they deliver nothing,
        // so a frame that lands during a wipe cannot write the relay store back.
        onWire = nil
        onPeers = nil
        outgoing = nil
        advertiser.stopAdvertisingPeer()
        browser.stopBrowsingForPeers()
        session.disconnect()
        report()
    }

    /// Sends one wire message to every connected phone.
    func send(_ wire: Data) {
        guard !session.connectedPeers.isEmpty, wire.count <= NearbyWire.maxBytes else { return }
        try? session.send(wire, toPeers: session.connectedPeers, with: .reliable)
    }

    private func report() {
        let count = session.connectedPeers.count
        DispatchQueue.main.async { [weak self] in self?.onPeers?(count) }
    }
}

extension NearbyLink: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        report()
        guard state == .connected else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let wires = outgoing?() else { return }
            for wire in wires { try? session.send(wire, toPeers: [peerID], with: .reliable) }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard NearbyWire.parse(data) != nil else { return }
        DispatchQueue.main.async { [weak self] in self?.onWire?(data) }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {
        stream.close()
    }

    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {
        progress.cancel()
    }

    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {
        if let localURL { try? FileManager.default.removeItem(at: localURL) }
    }
}

extension NearbyLink: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        invitationHandler(true, session)
    }
}

extension NearbyLink: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        // Only the lower name invites, so two phones do not invite each other at once.
        guard me.displayName < peerID.displayName, !session.connectedPeers.contains(peerID) else { return }
        browser.invitePeer(peerID, to: session, withContext: nil, timeout: 20)
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
}
