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
        guest.tap()
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 10), "into the app as a guest")
    }
}
