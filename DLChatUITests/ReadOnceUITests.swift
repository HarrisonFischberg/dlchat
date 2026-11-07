import XCTest

/// The Send screen offers "Read once".
final class ReadOnceUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-seed-demo", "-reset-demo"] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["Show the words"].waitForExistence(timeout: 20))
        return app
    }

    func testReadOnceSwitchWithFlagOn() throws {
        let app = launch([])
        let toggle = app.switches["read-once"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        toggle.switches.firstMatch.tap()
        XCTAssertEqual(toggle.value as? String, "1")
        shot(app, "read-once-on")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }
}
