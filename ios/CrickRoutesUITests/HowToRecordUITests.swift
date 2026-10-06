import XCTest

final class HowToRecordUITests: SandboxedUITestCase {
    /// New analysis › Pitch map goal › the behind-the-bowler setup card › How to record, then
    /// Me › Settings › Our promise. One launch for both, to keep CI minutes down.
    @MainActor
    func testPitchMapGoalSetupCardGuideAndOurPromise() throws {
        let app = launch(["-tab", "analyse"])

        let pitchMap = app.element("goal.pitchMap")
        XCTAssertTrue(pitchMap.waitForExistence(timeout: 10), "the goal picker")
        XCTAssertTrue(app.element("goal.speed").isEnabled, "speed can be picked (beta)")
        pitchMap.tap()

        let diagram = app.element("setupDiagram")
        XCTAssertTrue(diagram.waitForExistence(timeout: 5), "the setup card")
        XCTAssertTrue(diagram.label.contains("behind the bowler"), diagram.label)
        XCTAssertTrue(app.element(labelContaining: "3–4 m behind the bowler's stumps").exists, "the distance")
        XCTAssertTrue(app.element("setupCard.calibrationNext").exists, "the calibration step after recording")

        let howTo = app.buttons["setupCard.howToRecord"]
        howTo.scrollIntoView(in: app.scrollViews.firstMatch)
        howTo.tap()
        XCTAssertTrue(app.navigationBars["How to record"].waitForExistence(timeout: 5), "the guide opens")
        app.buttons["howToRecord.done"].tap()
        XCTAssertTrue(app.navigationBars["How to record"].waitForNonExistence(timeout: 5))

        app.tabBars.buttons["Me"].tap()
        let settings = app.buttons["me.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        // Settings is a lazy list: Help is built once it scrolls into view.
        let promise = app.element("settings.ourPromise")
        promise.scrollIntoView(in: app.collectionViews.firstMatch)
        XCTAssertTrue(promise.exists, "Help › Our promise in Settings")
        XCTAssertTrue(app.element("settings.howToRecord").exists, "Help › How to record in Settings")
        promise.tap()
        XCTAssertTrue(app.navigationBars["Our promise"].waitForExistence(timeout: 5), "Our promise opens")
        XCTAssertTrue(app.element(labelContaining: "No ads. Ever.").exists, "the first point")
    }
}
