import XCTest

/// The relay (and radio) lines at the top of Chat fold into one short line a moment after they show,
/// and tapping it opens the full detail again. Relays point at a dead local address and Tor is off,
/// so the relay stays "connecting" and nothing reaches the internet.
final class ChatStatusUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func openChat() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-seed-demo", "-reset-demo", "-online-relays", "ws://127.0.0.1:1", "-no-tor"]
        app.launch()
        let chat = app.buttons["Chat"]
        XCTAssertTrue(chat.waitForExistence(timeout: 20))
        chat.tap()
        app.openDemoGroupFromDrawer()
        return app
    }

    func testStatusFoldsIntoOneLineAndTapOpensTheDetail() throws {
        let app = openChat()
        app.buttons["online-on"].tap()
        let full = app.descendants(matching: .any)["online-status"].firstMatch
        let summary = app.buttons["chat-status-summary"]
        // First the full line shows, then it folds by itself.
        XCTAssertTrue(full.waitForExistence(timeout: 10))
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertEqual(summary.label, "Relay connecting")
        XCTAssertFalse(full.exists)
        shot(app, "chat-status-folded")

        // Tap: the full detail comes back and stays open.
        summary.tap()
        XCTAssertTrue(full.waitForExistence(timeout: 5))
        XCTAssertTrue(full.label.contains("Relays · none reached yet"), full.label)
        XCTAssertFalse(summary.exists)
        sleep(4)
        XCTAssertTrue(full.exists, "Opened by hand, it stays open")
        shot(app, "chat-status-open")

        // Fold it again by hand.
        app.buttons["chat-status-fold"].tap()
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertFalse(full.exists)
    }

    /// Online chat off folds to its own line and keeps the Turn on button reachable.
    func testFoldedLineKeepsTurnOnWhenOnlineIsOff() throws {
        let app = openChat()
        app.buttons["online-not-now"].tap()
        let summary = app.buttons["chat-status-summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertEqual(summary.label, "Online chat is off")
        let turnOn = app.buttons["online-turn-on"]
        XCTAssertTrue(turnOn.isHittable)
        turnOn.tap()
        // Turning it on changes the state, so the detail opens again before folding to the new state.
        let full = app.descendants(matching: .any)["online-status"].firstMatch
        XCTAssertTrue(full.waitForExistence(timeout: 5))
        let connecting = NSPredicate(format: "label == 'Relay connecting'")
        expectation(for: connecting, evaluatedWith: summary)
        waitForExpectations(timeout: 10)
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }
}
