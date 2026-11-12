import XCTest

extension XCUIApplication {
    /// The Chat tab opens on the drawer of all chats: pick the seeded demo group's chat.
    func openDemoGroupFromDrawer() {
        let row = buttons["drawer-group-Demo group"]
        // The drawer is a lazy List: at the largest text sizes the row exists only once scrolled on screen.
        for _ in 0..<4 where !row.waitForExistence(timeout: 10) { swipeUp() }
        XCTAssertTrue(row.exists, "the Chat drawer lists the demo group")
        row.tap()
    }
}

/// Chat opens on a drawer with four sections; Internet Messages can be set up from there and in Settings.
/// Nothing here reaches the internet: no relay is set, and Tor is off.
final class ChatDrawerUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-seed-demo", "-reset-demo", "-online-relays", "ws://127.0.0.1:1", "-no-tor"]
        app.launch()
        XCTAssertTrue(app.buttons["Chat"].waitForExistence(timeout: 20))
        return app
    }

    func testChatOpensOnTheDrawerWithFourSections() throws {
        let app = launch()
        app.buttons["Chat"].tap()
        XCTAssertTrue(app.buttons["drawer-add-contact"].waitForExistence(timeout: 5))
        // The drawer is a lazy List: lower section headers exist only once scrolled on screen.
        for key in ["groups", "direct", "public", "nodes"] {
            let header = app.buttons["drawer-section-\(key)"]
            for _ in 0..<4 where !header.waitForExistence(timeout: 2) { app.swipeUp() }
            XCTAssertTrue(header.exists, "section \(key)")
        }
        for _ in 0..<4 where !app.buttons["drawer-group-Demo group"].isHittable { app.swipeDown() }
        // A group opens its chat; Chats goes back; Chat remembers the open chat across tabs.
        app.openDemoGroupFromDrawer()
        XCTAssertTrue(app.buttons["chat-back"].waitForExistence(timeout: 5))
        app.buttons["Send"].tap()
        app.buttons["Chat"].tap()
        XCTAssertTrue(app.buttons["chat-back"].waitForExistence(timeout: 5))
        app.buttons["chat-back"].tap()
        XCTAssertTrue(app.buttons["drawer-section-direct"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["chat-drawer"].exists)
    }

    func testSectionsCollapse() throws {
        let app = launch()
        app.buttons["Chat"].tap()
        let header = app.buttons["drawer-section-groups"]
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["drawer-group-Demo group"].exists)
        header.tap()
        XCTAssertFalse(app.buttons["drawer-group-Demo group"].waitForExistence(timeout: 2))
        header.tap()
        XCTAssertTrue(app.buttons["drawer-group-Demo group"].waitForExistence(timeout: 5))
    }

    /// Manage sits in the DL Group Chats header: it opens the group list, never folds the section, and is
    /// still there when the section is folded.
    func testManageInTheGroupsHeaderOpensTheGroupList() throws {
        let app = launch()
        app.buttons["Chat"].tap()
        let manage = app.buttons["drawer-manage-groups"], header = app.buttons["drawer-section-groups"]
        XCTAssertTrue(manage.waitForExistence(timeout: 5))
        XCTAssertEqual(manage.label, "Manage groups")
        XCTAssertGreaterThanOrEqual(manage.frame.height, 44)
        manage.tap()
        XCTAssertTrue(app.buttons["choose-Demo group"].waitForExistence(timeout: 10), "the group list opened")
        app.buttons["groups-done"].tap()
        XCTAssertTrue(app.buttons["drawer-group-Demo group"].waitForExistence(timeout: 5), "the section did not fold")

        header.tap()
        XCTAssertFalse(app.buttons["drawer-group-Demo group"].waitForExistence(timeout: 2))
        XCTAssertTrue(manage.isHittable, "Manage stays when the section is folded")
        manage.tap()
        XCTAssertTrue(app.buttons["choose-Demo group"].waitForExistence(timeout: 10))
        // The fold is remembered between launches: open the section again for the tests that follow.
        app.buttons["groups-done"].tap()
        header.tap()
        XCTAssertTrue(app.buttons["drawer-group-Demo group"].waitForExistence(timeout: 5))
    }

    /// A swipe right from the left edge of an open chat goes back to the Chats list; the same swipe from
    /// the middle of the screen does not (that is swipe to reply), and a short edge drag settles back.
    func testSwipeFromTheLeftEdgeGoesBackToChats() throws {
        let app = launch()
        app.buttons["Chat"].tap()
        app.openDemoGroupFromDrawer()
        let back = app.buttons["chat-back"]
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        let y = 0.55

        // From the middle: still in the chat.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: y))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: y)))
        XCTAssertTrue(back.waitForExistence(timeout: 3), "a swipe from the middle does not go back")

        // A short drag from the edge settles back.
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: y)).withOffset(CGVector(dx: 6, dy: 0))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: y)),
                   withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(back.waitForExistence(timeout: 3), "a short drag settles back")
        XCTAssertTrue(back.isHittable)

        // A full drag from the edge goes back.
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: y)))
        XCTAssertTrue(app.buttons["drawer-group-Demo group"].waitForExistence(timeout: 5), "back on the Chats list")
        XCTAssertFalse(back.exists)
    }

    func testAddContactShowsTheSteps() throws {
        let app = launch()
        app.buttons["Chat"].tap()
        app.buttons["drawer-add-contact"].tap()
        XCTAssertTrue(app.buttons["contact-make-invite"].waitForExistence(timeout: 5))
        app.buttons["Use their invite"].tap()
        let paste = app.textViews["contact-paste"].exists ? app.textViews["contact-paste"] : app.textFields["contact-paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()
        paste.typeText("not an invite")
        app.buttons["contact-accept"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["add-contact-problem"].waitForExistence(timeout: 5))
        app.buttons["add-contact-close"].tap()
        XCTAssertTrue(app.buttons["drawer-add-contact"].waitForExistence(timeout: 5))
    }

    func testSettingsOffersPrivatePublicOrBoth() throws {
        let app = launch()
        app.buttons["settings-button"].tap()
        let row = app.buttons["settings-internet-messaging"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        for id in ["im-route-privateRelays", "im-route-publicRelays", "im-route-both"] {
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5), id)
        }
        // Public relays are the default until DLChat has a private relay running.
        XCTAssertTrue(app.buttons["im-route-publicRelays"].isSelected)
        XCTAssertFalse(app.descendants(matching: .any)["im-private-unavailable"].exists)
        // Picking private relays with none set up says that messages come by public relays meanwhile.
        app.buttons["im-route-privateRelays"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["im-private-unavailable"].waitForExistence(timeout: 5))
        app.buttons["im-route-both"].tap()
        XCTAssertTrue(app.buttons["im-route-both"].isSelected)
    }
}
