import XCTest

/// Stream M, part 2 (Leo): cloud sync and live following, without Firebase. With `-fakeCloud`
/// (DEBUG: sync to an in-memory cloud on the phone), the scorer turns a live link on and the
/// same link can be followed from Matches › Follow, live. (Without the cloud, the honest "not set
/// up" states are unit-tested in `SyncTests`, to keep this suite short.)
final class LiveFollowUITests: SandboxedUITestCase {
    @MainActor
    func testScorerSharesALiveLinkAndItCanBeFollowed() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fakeCloud", "-seedAccounts", "-tab", "matches", "-demoLiveMatch", "-openScoring"]
        app.launch()
        XCTAssertTrue(app.element("scoring.score").waitForExistence(timeout: 15))

        app.buttons["More"].tap()
        app.buttons["Share live link"].tap()
        let start = app.buttons["liveLink.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.element("liveLink.on").waitForExistence(timeout: 10), "the link is on")
        let link = app.element(labelContaining: "web.app/?m=")
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        let url = link.label
        app.buttons["Done"].tap()

        // Follow it from Matches › Follow, like someone the scorer shared it with.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let follow = app.buttons["matches.follow"]
        XCTAssertTrue(follow.waitForExistence(timeout: 5))
        follow.tap()
        let field = app.textFields["follow.link"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(url)
        app.buttons["follow.add"].tap()
        let live = app.element("follow.live")
        XCTAssertTrue(live.waitForExistence(timeout: 10), "the live score shows")
        XCTAssertTrue(app.element(labelContaining: "Players are shown by their initials").exists)
    }
}
