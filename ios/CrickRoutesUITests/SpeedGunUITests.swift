import XCTest

/// Speed gun (beta): from Analyse, the setup card (voice on by default here), then live mode on the
/// seeded stream (`-speedGunDemo`, live mode's three balls). The bowler's HUD shows the latest ball
/// as a ranged speed with Beta, never a bare number, with the over count under it.
final class SpeedGunUITests: SandboxedUITestCase {
    @MainActor
    func testSpeedGunHUDShowsARangedSpeedWithBeta() throws {
        let app = launch(["-tab", "analyse", "-speedGunDemo"])
        let entry = app.element("analyse.speedGun")
        XCTAssertTrue(entry.waitForExistence(timeout: 15), "Speed gun on Analyse")
        entry.tap()
        let voice = app.switches["speedGun.voice"]
        XCTAssertTrue(voice.waitForExistence(timeout: 10), "the setup card")
        XCTAssertEqual(voice.value as? String, "1", "the voice is on by default in speed gun mode")
        let start = app.buttons["speedGun.start"]
        start.scrollIntoView(in: app.scrollViews.firstMatch)
        start.tap()
        // Ball 3 of the seeded stream: ≈ 112 with its range and Beta.
        let hud = app.element(labelContaining: "Ball 3: About 112 kilometres per hour")
        XCTAssertTrue(hud.waitForExistence(timeout: 15), "the speed gun HUD")
        XCTAssertTrue(hud.label.contains("likely between 104 and 120") && hud.label.contains("Beta"), hud.label)
        XCTAssertEqual(app.element("speedGun.hud").label, hud.label, "the big block is one element")
        XCTAssertTrue(app.element("speedGun.over").label.hasPrefix("Over 1 · ball 3"))
        XCTAssertTrue(app.element("speedGun.median").label.contains("likely between"))
    }
}
