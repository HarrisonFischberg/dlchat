import XCTest

/// The Chat tab asks once before going online, then shows sent messages with their state.
/// Relays point at a dead local address, so nothing reaches the internet.
final class ChatUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func openChat(tor: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-seed-demo", "-reset-demo", "-online-relays", "ws://127.0.0.1:1"] + (tor ? [] : ["-no-tor"])
        app.launch()
        let chat = app.buttons["Chat"]
        XCTAssertTrue(chat.waitForExistence(timeout: 20))
        chat.tap()
        return app
    }

    func testAskOnceThenSendQueuesWithoutARelay() throws {
        let app = openChat()
        let on = app.buttons["online-on"]
        XCTAssertTrue(on.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Chat online?"].exists)
        shot(app, "chat-ask")
        on.tap()
        let field = app.textFields["chat-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // The seeded draft is the same text box; replace it.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()  // cursor at the end
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (field.value as? String ?? "").count + 5))
        field.typeText("hello porch")
        app.buttons["chat-send"].tap()
        let bubble = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'You: hello porch.'")).firstMatch
        XCTAssertTrue(bubble.waitForExistence(timeout: 10))
        let waiting = NSPredicate(format: "label CONTAINS 'waiting for a connection'")
        expectation(for: waiting, evaluatedWith: bubble)
        waitForExpectations(timeout: 15)
        shot(app, "chat-sent")
    }

    /// The ^ menu says what is connected and lets the person choose; with nothing chosen, nothing is sent.
    func testSendByMenuShowsWhatIsConnectedAndCanTurnRelaysOff() throws {
        let app = openChat()
        app.buttons["online-on"].tap()
        let route = app.buttons["chat-route"]
        XCTAssertTrue(route.waitForExistence(timeout: 10))
        route.tap()
        let summary = app.staticTexts["route-summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.contains("No relays connected yet"), summary.label)
        XCTAssertTrue(summary.label.contains("the radio is off"), summary.label)
        try app.performAccessibilityAudit { $0.auditType == .dynamicType && $0.element?.elementType == .staticText }
        let relays = app.switches["route-relays"]
        relays.switches.firstMatch.tap()
        XCTAssertEqual(relays.value as? String, "0")
        app.buttons["Done"].tap()
        let field = app.textFields["chat-field"]
        field.tap()
        field.typeText(" test")
        app.buttons["chat-send"].tap()
        let problem = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Nothing is chosen'")).firstMatch
        XCTAssertTrue(problem.waitForExistence(timeout: 5))
    }

    func testNotNowKeepsItOffAndSettingsCanTurnItOn() throws {
        let app = openChat()
        app.buttons["online-not-now"].tap()
        let status = app.descendants(matching: .any)["online-status"].firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertTrue(status.label.contains("Online chat is off"), status.label)
        app.buttons["settings-button"].tap()
        let toggle = app.switches["settings-online"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        XCTAssertEqual(toggle.value as? String, "0")
        toggle.switches.firstMatch.tap()
        XCTAssertEqual(toggle.value as? String, "1")
        XCTAssertTrue(app.staticTexts["ws://127.0.0.1:1"].waitForExistence(timeout: 5))
        shot(app, "settings-online")
    }

    /// Tor is on by default and shows its state; turning it off hides the status. The relay is a dead
    /// local address, so whether Tor connects, is still connecting, or fails offline, no message goes anywhere.
    func testTorIsOnByDefaultAndCanBeTurnedOff() throws {
        let app = openChat(tor: true)
        app.buttons["online-on"].tap()
        app.buttons["settings-button"].tap()
        let tor = app.switches["settings-tor"]
        XCTAssertTrue(tor.waitForExistence(timeout: 10))
        XCTAssertEqual(tor.value as? String, "1", "Tor is on by default")
        let status = app.staticTexts["settings-tor-status"]
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertTrue(status.label.contains("Tor"), status.label)
        shot(app, "settings-tor")
        tor.switches.firstMatch.tap()
        XCTAssertEqual(tor.value as? String, "0")
        XCTAssertFalse(status.exists)
    }

    /// The Meshtastic radio is off until chosen; turning it on is left to device testing, since it
    /// brings up the Bluetooth permission prompt.
    func testRadioIsOffByDefault() throws {
        let app = openChat()
        app.buttons["online-not-now"].tap()
        app.buttons["settings-button"].tap()
        let radio = app.switches["settings-radio"]
        for _ in 0..<6 where !radio.isHittable { app.swipeUp() }
        XCTAssertTrue(radio.waitForExistence(timeout: 10))
        XCTAssertEqual(radio.value as? String, "0")
        XCTAssertFalse(app.descendants(matching: .any)["radio-status"].exists)
        shot(app, "settings-radio")
    }

    /// Swipe a bubble to the right to reply: a "Replying to" bar shows above the box, the sent reply
    /// quotes the original, and the bar can be cancelled.
    func testSwipeToReplyQuotesTheOriginal() throws {
        let app = openChat()
        app.buttons["online-on"].tap()
        let field = app.textFields["chat-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (field.value as? String ?? "").count + 5))
        field.typeText("bring water")
        app.buttons["chat-send"].tap()
        let original = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'You: bring water.'")).firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 10))

        // Swipe, then cancel: nothing changes.
        original.swipeRight()
        let replying = app.descendants(matching: .any)["chat-replying"]
        XCTAssertTrue(replying.waitForExistence(timeout: 5))
        app.buttons["chat-reply-cancel"].tap()
        XCTAssertFalse(replying.waitForExistence(timeout: 2))

        // Swipe again and answer.
        original.swipeRight()
        XCTAssertTrue(replying.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Replying to your message"].exists)
        shot(app, "chat-replying")
        field.tap()
        field.typeText("how much")
        app.buttons["chat-send"].tap()
        let reply = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'You: how much.' AND label CONTAINS 'Reply to you: bring water'")).firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 10))
        XCTAssertFalse(replying.exists, "the reply bar closes once the reply is on its way")
        shot(app, "chat-reply-sent")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }
}
