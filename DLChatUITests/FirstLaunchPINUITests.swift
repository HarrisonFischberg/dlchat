import XCTest

/// The PIN is required. With no PIN yet (first launch, or an install from before it was required) the app
/// asks for one before anything else, it cannot be skipped, and from then on every open asks for it.
/// `-fresh-lock` keeps the demo PIN out of the throwaway `-seed-demo` vault.
final class FirstLaunchPINUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func type(_ app: XCUIApplication, _ digits: String) {
        for digit in digits { app.buttons[String(digit)].tap() }
    }

    func testNoPINMeansCreateOneFirstAndThenEveryOpenAsks() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-seed-demo", "-reset-demo", "-fresh-lock"]
        app.launch()

        let create = app.buttons["lock-create"]
        XCTAssertTrue(create.waitForExistence(timeout: 20))
        XCTAssertTrue(create.isHittable)
        XCTAssertFalse(app.buttons["Show the words"].isHittable, "nothing behind it can be used")

        // Leaving and coming back does not skip it.
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(create.waitForExistence(timeout: 10))

        // Too short: Next stays off.
        type(app, "1234")
        XCTAssertFalse(create.isEnabled)
        type(app, "56")
        create.tap()
        // A different second entry starts again.
        type(app, "123457")
        create.tap()
        XCTAssertTrue(app.staticTexts["Those did not match. Start again."].waitForExistence(timeout: 5))

        type(app, "123456")
        create.tap()
        type(app, "123456")
        create.tap()
        XCTAssertTrue(app.buttons["Show the words"].waitForExistence(timeout: 10))
        XCTAssertFalse(create.exists)

        // Every return from the background asks for it.
        XCUIDevice.shared.press(.home)
        app.activate()
        let unlock = app.buttons["lock-unlock"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 10))
        type(app, "123456")
        unlock.tap()
        XCTAssertTrue(app.buttons["Show the words"].waitForExistence(timeout: 10))

        // And so does a cold start (same vault, no reset).
        app.terminate()
        app.launchArguments = ["-seed-demo", "-fresh-lock"]
        app.launch()
        XCTAssertTrue(app.buttons["lock-unlock"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["lock-create"].exists)
    }
}
