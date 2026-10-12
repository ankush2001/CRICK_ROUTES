import XCTest

/// Camera Link phase 1: Home import card → seeded Osmo Nano clip → slow-motion question → goal
/// picker. `-seedCameraClip` swaps in a fake photo library holding one DJI-named silent 30 fps
/// clip; the real Photos library is never touched.
final class CameraLinkUITests: SandboxedUITestCase {
    @MainActor
    func testImportCardAsksAboutSlowMotionThenShowsTheGoalPicker() throws {
        let app = launch(["-seedCameraClip"])

        let analyse = app.buttons["cameraCard.analyse"]
        XCTAssertTrue(analyse.waitForExistence(timeout: 10), "the import card shows the new clip")
        XCTAssertTrue(app.element(labelContaining: "New Osmo Nano clip").exists)
        analyse.tap()

        let eight = app.buttons["slowmo.8x"]
        XCTAssertTrue(eight.waitForExistence(timeout: 20), "a silent 30 fps DJI clip asks about slow motion")
        XCTAssertTrue(app.element(labelContaining: "Was this filmed in slow motion?").exists)
        eight.tap()

        let pitchMap = app.buttons["goal.pitchMap"]
        XCTAssertTrue(pitchMap.waitForExistence(timeout: 10), "then the session setup with the goal picker")
        XCTAssertTrue(pitchMap.isSelected, "a camera clip defaults to the pitch map (behind the bowler)")

        let next = app.buttons["setup.continue"]
        next.scrollIntoView(in: app.scrollViews.firstMatch)
        next.tap()
        let summary = app.element("camera.summary")
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertTrue(summary.label.contains("Slow motion 8× → 240 fps"), summary.label)
    }
}
