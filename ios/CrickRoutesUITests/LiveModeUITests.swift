import XCTest

/// Live mode (beta): with `-liveDemo` the screen opens without a camera, calibrated, recording,
/// and three balls arrive as the pipeline would send them. The card shows the latest ball as a
/// range with Beta, a ball with no speed says why, and the median and fastest appear.
final class LiveModeUITests: SandboxedUITestCase {
    @MainActor
    func testSeededLiveStreamShowsTheHUDCard() throws {
        let app = launch(["-tab", "analyse", "-liveDemo"])
        let card = app.element("liveHUD.card")
        XCTAssertTrue(card.waitForExistence(timeout: 15), "the live card")
        XCTAssertTrue(app.element("liveMode.calibration").exists, "the calibration chip")
        // Ball 2 has no speed: its card says why and how to fix it.
        let noSpeed = app.element(labelContaining: "Ball 2: speed not measurable")
        XCTAssertTrue(noSpeed.waitForExistence(timeout: 10), "a ball with no speed says why")
        XCTAssertTrue(noSpeed.label.contains("raise the phone"), noSpeed.label)
        // Ball 3: the estimate with its range and Beta, never a bare number.
        let ball3 = app.element(labelContaining: "Ball 3: About 112 kilometres per hour")
        XCTAssertTrue(ball3.waitForExistence(timeout: 10), "the latest ball")
        XCTAssertTrue(ball3.label.contains("likely between 104 and 120") && ball3.label.contains("Beta"), ball3.label)
        XCTAssertTrue(app.element("liveHUD.median").exists, "the running median")
        XCTAssertTrue(app.element("liveHUD.fastest").label.contains("likely between"))
    }
}
