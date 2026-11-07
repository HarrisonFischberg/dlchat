import XCTest

/// exp_lock_now: with a PIN set, the lock button locks the app at once; the PIN opens it again.
final class LockNowUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-seed-demo", "-reset-demo"] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["Show the words"].waitForExistence(timeout: 20))
        return app
    }

    private func setPIN(_ app: XCUIApplication) {
        app.buttons["safety-button"].tap()
        let pin = app.secureTextFields["safety-New PIN"]
        XCTAssertTrue(pin.waitForExistence(timeout: 10))
        pin.tap()
        pin.typeText("246810")
        app.staticTexts["Safety"].tap()
        app.buttons["Set PIN"].tap()
        app.buttons["Done"].tap()
    }

    func testLockNowLocksAndPINUnlocks() throws {
        let app = launch(["-evolve_all", "YES"])
        XCTAssertFalse(app.buttons["lock-now"].exists, "hidden until a PIN is set")
        setPIN(app)
        let lockNow = app.buttons["lock-now"]
        XCTAssertTrue(lockNow.waitForExistence(timeout: 10))
        shot(app, "lock-now-on")
        lockNow.tap()
        let unlock = app.buttons["lock-unlock"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 10))
        for digit in "246810" { app.buttons[String(digit)].tap() }
        unlock.tap()
        XCTAssertTrue(app.buttons["Show the words"].waitForExistence(timeout: 10))
    }

    func testNoLockButtonWithFlagOff() throws {
        let app = launch([])
        setPIN(app)
        XCTAssertTrue(app.buttons["settings-button"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["lock-now"].exists)
        shot(app, "lock-now-off")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }
}
