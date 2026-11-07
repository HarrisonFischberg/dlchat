import XCTest

/// exp_undo_delete: deleting in History shows Undo; Undo restores, otherwise it is erased after a few seconds.
final class UndoDeleteUITests: XCTestCase {
    private let message = "need water at north gate"
    override func setUp() { continueAfterFailure = false }

    /// Opens the seeded draft on Receive (so it is recorded), then opens History.
    private func openHistory(_ arguments: [String]) -> XCUIApplication {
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
        // Drag down to put the keyboard away, so the buttons under the field come back.
        let history = app.buttons["history-button"]
        for _ in 0..<3 where !history.exists { app.scrollViews.firstMatch.swipeDown() }
        for _ in 0..<3 where !history.isHittable { app.swipeUp() }
        history.tap()
        XCTAssertTrue(app.collectionViews.staticTexts[message].waitForExistence(timeout: 10))
        return app
    }

    func testUndoRestoresAndTimeoutErases() throws {
        let app = openHistory(["-evolve_all", "YES"])
        fullSwipe(app)
        let undo = app.buttons["undo-delete"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        shot(app, "undo-delete-on")
        undo.tap()
        XCTAssertTrue(app.collectionViews.staticTexts[message].waitForExistence(timeout: 5))

        fullSwipe(app)
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: undo)
        wait(for: [gone], timeout: 12)
        XCTAssertFalse(app.collectionViews.staticTexts[message].exists)
        // Closing and reopening History shows it really was erased.
        app.buttons["Done"].tap()
        app.buttons["history-button"].tap()
        XCTAssertTrue(app.staticTexts["Nothing received yet. Messages you read on the Receive tab appear here."].waitForExistence(timeout: 10))
    }

    func testFlagOffDeletesAtOnce() throws {
        let app = openHistory([])
        fullSwipe(app)
        XCTAssertFalse(app.buttons["undo-delete"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.collectionViews.staticTexts[message].exists)
        shot(app, "undo-delete-off")
    }

    /// A full trailing swipe across the message row (the delete action fires without a second tap).
    private func fullSwipe(_ app: XCUIApplication) {
        let cell = app.collectionViews.cells.containing(.staticText, identifier: message).firstMatch
        let start = cell.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
        let end = cell.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0.05)
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }
}
