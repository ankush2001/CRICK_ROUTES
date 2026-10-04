import XCTest

/// Cycle 2 #1: on an on-device result, the length strip's badge "What does this mean?" sheet shows
/// "How accurate is this?" with the measured numbers from accuracy.v1.json.
final class AccuracyCardUITests: SandboxedUITestCase {
    @MainActor
    func testOnDeviceBadgeShowsHowAccurateItIs() throws {
        let app = launch(["-seedLengthSession", "-openSession", "ses_ondevice_pose_ball"])
        let median = app.element("lengthStrip.median")
        XCTAssertTrue(median.waitForExistence(timeout: 15), "the seeded on-device session's length strip")
        let badge = median.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'confidenceBadge.'")).firstMatch
        XCTAssertTrue(badge.exists, "the median carries a badge")
        badge.tap()
        XCTAssertTrue(app.navigationBars["What does this mean?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["How accurate is this?"].waitForExistence(timeout: 5), "the accuracy card")
        XCTAssertTrue(app.element(labelContaining: "labelled").exists || app.element(labelContaining: "Not checked yet").exists,
                      "measured numbers with a sample size, or 'not checked yet'")
        XCTAssertTrue(app.element(labelContaining: "tape marks").exists, "length says it isn't checked against tape marks")
        app.buttons["confidenceBadge.done"].tap()
    }
}
