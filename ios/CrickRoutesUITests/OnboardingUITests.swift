import XCTest

final class OnboardingUITests: SandboxedUITestCase {
    /// Welcome → "Create your profile" → name → finish, and Me shows the new profile.
    @MainActor
    func testCreatingAProfileShowsItOnMe() throws {
        let app = launch(atOnboarding: true)
        app.buttons["onboarding.createProfile"].tap()

        let name = app.textFields["onboarding.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        let create = app.buttons["onboarding.create"]
        XCTAssertFalse(create.isEnabled, "a name is needed")
        name.tap()
        name.typeText("Sam Carter")
        XCTAssertTrue(create.wait(for: \.isEnabled, toEqual: true, timeout: 3))
        create.tap()

        // The sandbox has no players to link, so onboarding ends here and the app shows.
        for tab in ["Home", "Matches", "Analyse", "Teams", "Me"] {
            XCTAssertTrue(app.tabBars.buttons[tab].waitForExistence(timeout: 10), "\(tab) tab")
        }
        app.tabBars.buttons["Me"].tap()
        XCTAssertTrue(app.staticTexts["Sam Carter"].waitForExistence(timeout: 10), "Me shows the profile's name")
        XCTAssertTrue(app.buttons["Edit profile"].exists, "a profile card, not the first-run card")
    }
}
