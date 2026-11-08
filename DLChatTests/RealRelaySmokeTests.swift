import DLCore
import TorKit
import XCTest
@testable import DLChat

/// Posts to the real default relays. Skipped unless DLCHAT_REAL_RELAYS=1 (owner approval each time:
/// it sends sealed synthetic messages to third-party servers). Run with
/// TEST_RUNNER_DLCHAT_REAL_RELAYS=1 xcodebuild test ... -only-testing:DLChatTests/RealRelaySmokeTests
@MainActor
final class RealRelaySmokeTests: XCTestCase {
    func testDefaultRelaysAcceptAndDeliver() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["DLCHAT_REAL_RELAYS"] == "1", "real relays need the owner's OK")
        try await roundTrip(via: nil)
    }

    /// The same round trip with every relay socket through real Tor. Needs both DLCHAT_REAL_RELAYS=1
    /// and DLCHAT_REAL_TOR=1.
    func testDefaultRelaysOverTor() async throws {
        let env = ProcessInfo.processInfo.environment
        try XCTSkipUnless(env["DLCHAT_REAL_RELAYS"] == "1" && env["DLCHAT_REAL_TOR"] == "1", "real relays over Tor need the owner's OK")
        let port = try await Tor.shared.start(dataDirectory: OnlineModel.torDirectory) { print("TOR \($0)%") }
        try await roundTrip(via: port)
        await Tor.shared.pause()
    }

    private func roundTrip(via socksPort: UInt16?) async throws {
        let keys = Keys(phrase: try Phrase.generate(words: 10))  // throwaway group nobody else has
        for relay in (ProcessInfo.processInfo.environment["DLCHAT_RELAYS"]?.split(separator: ",").map(String.init) ?? OnlineModel.defaultRelays) {
            let url = try XCTUnwrap(URL(string: relay))
            let sender = RelayPool(), receiver = RelayPool()
            var got: [Online.Event] = []
            receiver.onEvent = { got.append($0) }
            receiver.authEvents = { challenge, url in (try? Online.authEvents(challenge: challenge, relay: url, keys: [keys])) ?? [] }
            receiver.connect([url], via: socksPort)
            receiver.subscribe(Online.filter(mailboxes: Online.mailboxes(for: keys, now: Date()), since: Date().addingTimeInterval(-3 * 86_400)))
            sender.connect([url], via: socksPort)
            let wire = NearbyWire.wire(frame: try Composer.composeNearby(text: "dlchat relay test", keys: keys), ttl: 0)
            let event = try Online.event(wire: wire, keys: keys)
            let accepted = await sender.publish(event, timeout: .seconds(socksPort == nil ? 10 : 30))
            for _ in 0..<(socksPort == nil ? 100 : 300) where !got.contains(where: { $0.id == event.id }) { try await Task.sleep(for: .milliseconds(100)) }
            let back = got.first { $0.id == event.id }
            let text = back.flatMap { Online.wire(from: $0, trying: [keys]) }.flatMap { Receiver.readNearby(wire: $0.wire, trying: [keys])?.text }
            print("SMOKE \(relay) tor=\(socksPort != nil): accepted=\(accepted) deliveredBack=\(back != nil) opened=\(text ?? "nil")")
            XCTAssertEqual(accepted, 1, "\(relay) did not accept")
            XCTAssertEqual(text, "dlchat relay test", "\(relay) did not deliver it back")
            sender.disconnect(); receiver.disconnect()
        }
    }

    /// The app's own proxy setup, through real Tor, to the Tor Project's checker. Tor runs with
    /// SafeSocks, so this also fails if the name was looked up outside Tor. Run with
    /// TEST_RUNNER_DLCHAT_REAL_TOR=1 xcodebuild test ... -only-testing:DLChatTests/RealRelaySmokeTests
    func testRelaySocketsGoThroughTor() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["DLCHAT_REAL_TOR"] == "1", "set DLCHAT_REAL_TOR=1")
        let port = try await Tor.shared.start(dataDirectory: OnlineModel.torDirectory) { print("TOR \($0)%") }
        let (data, _) = try await RelayPool.session(socksPort: port, isolation: "smoke-test").data(from: URL(string: "https://check.torproject.org/api/ip")!)
        let text = String(decoding: data, as: UTF8.self)
        print("TOR check:", text)
        XCTAssertTrue(text.contains("\"IsTor\":true"))
        await Tor.shared.pause()
    }
}
