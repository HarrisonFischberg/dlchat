import XCTest

/// Sends a message, reads the spoken words off the read-out screen, types them on Receive and
/// checks the English comes back. Uses the throwaway `-seed-demo` vault (one group, one draft).
final class SendThenDecodeUITests: XCTestCase {
    private let message = "need water at north gate"

    override func setUp() {
        continueAfterFailure = false
    }

    func testSendThenDecodeEndToEnd() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-seed-demo", "-reset-demo"]
        app.launch()

        let show = app.buttons["Show the words"]
        XCTAssertTrue(show.waitForExistence(timeout: 20))
        // The button enables once the seeded draft has loaded.
        let enabled = NSPredicate(format: "isEnabled == true")
        expectation(for: enabled, evaluatedWith: show)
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
            // The old group slides out while the new one slides in; read once only one is left.
            let one = NSPredicate(format: "count == 1")
            let settled = XCTNSPredicateExpectation(
                predicate: one, object: app.otherElements.matching(identifier: "readout-words"))
            XCTAssertEqual(XCTWaiter().wait(for: [settled], timeout: 5), .completed)
        }
        XCTAssertGreaterThanOrEqual(spoken.count, 11)
        app.buttons["Close"].tap()

        app.buttons["Receive"].tap()
        let field = app.textFields["word-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        for word in spoken {
            field.typeText(word + "\n")
        }

        let decoded = app.staticTexts["decoded-text"]
        XCTAssertTrue(
            decoded.waitForExistence(timeout: 10),
            "spoken: \(spoken.count) words; on screen: \(app.staticTexts.allElementsBoundByIndex.map(\.label).prefix(40))")
        XCTAssertEqual(decoded.label, message)
    }
}
