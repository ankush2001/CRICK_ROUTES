import XCTest

/// Proves the UI-test target is wired up: launches the real app and reaches the tab bar.
final class LaunchSmokeTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAppLaunchesToTheTabBar() throws {
        let app = XCUIApplication()
        app.launch()
        // A signed-out first launch shows onboarding; continue as a guest.
        let guest = app.buttons["Continue as a guest"]
        if guest.waitForExistence(timeout: 8) { guest.tap() }
        XCTAssertTrue(app.tabBars.buttons["Matches"].waitForExistence(timeout: 10))
    }
}
