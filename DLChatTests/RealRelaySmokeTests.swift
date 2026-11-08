import DLCore
import XCTest
@testable import DLChat

/// Posts to the real default relays. Skipped unless DLCHAT_REAL_RELAYS=1 (owner approval each time:
/// it sends sealed synthetic messages to third-party servers). Run with
/// TEST_RUNNER_DLCHAT_REAL_RELAYS=1 xcodebuild test ... -only-testing:DLChatTests/RealRelaySmokeTests
@MainActor
final class RealRelaySmokeTests: XCTestCase {
    func testDefaultRelaysAcceptAndDeliver() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["DLCHAT_REAL_RELAYS"] == "1", "real relays need the owner's OK")
        let keys = Keys(phrase: try Phrase.generate(words: 10))  // throwaway group nobody else has
        for relay in (ProcessInfo.processInfo.environment["DLCHAT_RELAYS"]?.split(separator: ",").map(String.init) ?? OnlineModel.defaultRelays) {
            let url = try XCTUnwrap(URL(string: relay))
            let sender = RelayPool(), receiver = RelayPool()
            var got: [Online.Event] = []
            receiver.onEvent = { got.append($0) }
            receiver.authEvents = { challenge, url in (try? Online.authEvents(challenge: challenge, relay: url, keys: [keys])) ?? [] }
            receiver.connect([url])
            receiver.subscribe(Online.filter(mailboxes: Online.mailboxes(for: keys, now: Date()), since: Date().addingTimeInterval(-3 * 86_400)))
            sender.connect([url])
            let wire = NearbyWire.wire(frame: try Composer.composeNearby(text: "dlchat relay test", keys: keys), ttl: 0)
            let event = try Online.event(wire: wire, keys: keys)
            let accepted = await sender.publish(event, timeout: .seconds(10))
            for _ in 0..<100 where !got.contains(where: { $0.id == event.id }) { try await Task.sleep(for: .milliseconds(100)) }
            let back = got.first { $0.id == event.id }
            let text = back.flatMap { Online.wire(from: $0, trying: [keys]) }.flatMap { Receiver.readNearby(wire: $0.wire, trying: [keys])?.text }
            print("SMOKE \(relay): accepted=\(accepted) deliveredBack=\(back != nil) opened=\(text ?? "nil")")
            XCTAssertEqual(accepted, 1, "\(relay) did not accept")
            XCTAssertEqual(text, "dlchat relay test", "\(relay) did not deliver it back")
            sender.disconnect(); receiver.disconnect()
        }
    }
}
