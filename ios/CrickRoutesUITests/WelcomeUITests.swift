import XCTest

/// The first-launch welcome pages (concept C): Next from "what it does" to the promise, Skip to
/// the hand-off, then into the app as a guest.
final class WelcomeUITests: XCTestCase {
    @MainActor
    func testWelcomePagesLeadIntoOnboarding() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]   // a fresh sandbox is a first launch; no -skipWelcome
        app.launch()

        let next = app.buttons["welcome.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 15), "a first launch opens on the welcome pages")
        XCTAssertTrue(app.element(labelContaining: "Ball-by-ball scoring").exists, "page 1 says what the app does")
        XCTAssertTrue(app.buttons["welcome.skip"].exists, "Skip on every page")
        next.tap()

        // Wait for the page's title, not the "Read our promise" link: on smaller or slower CI
        // simulators the link sits low in the sheet and the page transition takes longer.
        XCTAssertTrue(app.element(labelContaining: "Our promise").waitForExistence(timeout: 15), "page 2 is the promise")
        XCTAssertTrue(app.element(labelContaining: "No ads. Ever.").waitForExistence(timeout: 5))
        app.buttons["welcome.skip"].tap()

        let guest = app.buttons["onboarding.guest"]
        XCTAssertTrue(guest.waitForExistence(timeout: 5), "Skip goes to the hand-off")
        XCTAssertTrue(app.buttons["onboarding.createProfile"].exists)
        XCTAssertFalse(app.buttons["welcome.next"].exists)
        // UI tests never use the cloud: no Google or phone buttons, and no "not set up" row either.
        XCTAssertFalse(app.buttons["cloud.google"].exists, "cloud buttons hide without cloud sign-in")
        XCTAssertFalse(app.buttons["cloud.phone"].exists)
        XCTAssertFalse(app.element("cloud.notSetUp").exists)
        guest.tap()
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 10), "into the app as a guest")
    }
}

/// Replaying the welcome pages from Settings, for someone already set up.
final class WelcomeReplayUITests: SandboxedUITestCase {
    /// Me › Settings › Help › Show the welcome pages: the two intro pages again, then back to
    /// Settings with nothing changed (no hand-off, still signed in as before).
    @MainActor
    func testWelcomePagesReplayFromSettings() throws {
        continueAfterFailure = false
        let app = launch(["-tab", "me"])

        let settings = app.buttons["me.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        let replay = app.element("settings.showWelcome")
        replay.scrollIntoView(in: app.collectionViews.firstMatch)
        XCTAssertTrue(replay.exists, "Help › Show the welcome pages")
        replay.tap()

        XCTAssertTrue(app.buttons["welcome.next"].waitForExistence(timeout: 10), "page 1 opens")
        XCTAssertTrue(app.element(labelContaining: "Ball-by-ball scoring").exists)
        app.buttons["welcome.next"].tap()
        XCTAssertTrue(app.element(labelContaining: "Our promise").waitForExistence(timeout: 15), "page 2 is the promise")
        let done = app.buttons["welcome.next"]
        XCTAssertEqual(done.label, "Done", "the last replay page ends with Done")
        XCTAssertFalse(app.buttons["onboarding.guest"].exists, "no hand-off in a replay")
        done.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "back in Settings")
    }
}
