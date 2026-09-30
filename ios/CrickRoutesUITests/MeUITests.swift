import XCTest

final class MeUITests: SandboxedUITestCase {
    /// Settings opens on the simulated engine, and My videos is empty in the sandbox, whatever the simulator holds.
    @MainActor
    func testSettingsAndAnEmptyMyVideos() throws {
        let app = launch(["-tab", "me"])
        let settings = app.buttons["me.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))

        // UI tests always run on the simulated engine: it's the default, and every launch is fresh.
        let engine = app.element("settings.engine")
        XCTAssertTrue(engine.waitForExistence(timeout: 5))
        XCTAssertTrue("\(engine.label) \(engine.value as? String ?? "")".contains("Simulated"), "engine picker: \(engine.label)")

        let videos = app.element("settings.myVideos")
        XCTAssertTrue(videos.waitForExistence(timeout: 5))
        videos.tap()
        XCTAssertTrue(app.navigationBars["My videos"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No videos of yours"].waitForExistence(timeout: 5), "the sandbox has no videos")
    }
}
