import XCTest

/// exp_got_it_reply: after a message opens on Receive, one tap puts "Got it: ..." in Send.
final class GotItReplyUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// Reads the seeded draft's words off the read-out, then types them all on Receive.
    private func openSeededMessage(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-seed-demo", "-reset-demo"] + arguments
        app.launch()
        let show = app.buttons["Show the words"]
        XCTAssertTrue(show.waitForExistence(timeout: 20))
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: show)
        waitForExpectations(timeout: 10)
        show.tap()
        var spoken: [String] = []
        let words = app.otherElements["readout-words"]
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        while true {
            spoken += words.label.split(separator: " ").map(String.init)
            let next = app.buttons["Next"]
            if !next.exists { break }
            next.tap()
            let settled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 1"),
                                                    object: app.otherElements.matching(identifier: "readout-words"))
            XCTAssertEqual(XCTWaiter().wait(for: [settled], timeout: 5), .completed)
        }
        app.buttons["Close"].tap()
        app.buttons["Receive"].tap()
        let field = app.textFields["word-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        for word in spoken { field.typeText(word + "\n") }
        XCTAssertTrue(app.staticTexts["decoded-text"].waitForExistence(timeout: 10))
        return app
    }

    func testReplyGotItFillsSend() throws {
        let app = openSeededMessage(["-evolve_all", "YES"])
        // The seeded draft is still in Send: the reply waits rather than merge into it.
        XCTAssertTrue(app.staticTexts["reply-draft-note"].exists)
        XCTAssertFalse(app.buttons["reply-got-it"].exists)
        for _ in 0..<3 where !app.buttons["Send"].exists { app.scrollViews.firstMatch.swipeDown() }
        app.buttons["Send"].tap()
        let draft = app.textFields["compose-field"]
        XCTAssertTrue(draft.waitForExistence(timeout: 10))
        // Tap at the end of the text so every delete removes a character.
        draft.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        draft.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: (draft.value as? String ?? "").count + 10))
        XCTAssertEqual(draft.value as? String ?? "", "Type your message", "draft cleared (placeholder shows)")
        // Put the keyboard away so the Send / Receive switch shows again.
        for _ in 0..<3 where !app.buttons["Receive"].exists { app.scrollViews.firstMatch.swipeDown() }
        app.buttons["Receive"].tap()
        let reply = app.buttons["reply-got-it"]
        XCTAssertTrue(reply.waitForExistence(timeout: 10))
        for _ in 0..<3 where !reply.isHittable { app.swipeUp() }
        shot(app, "got-it-reply-on")
        reply.tap()
        let compose = app.textFields["compose-field"]
        XCTAssertTrue(compose.waitForExistence(timeout: 10))
        XCTAssertEqual(compose.value as? String, "Got it: need water at...")
    }

    func testNoReplyButtonWithFlagOff() throws {
        let app = openSeededMessage([])
        XCTAssertFalse(app.buttons["reply-got-it"].exists)
        shot(app, "got-it-reply-off")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }
}
