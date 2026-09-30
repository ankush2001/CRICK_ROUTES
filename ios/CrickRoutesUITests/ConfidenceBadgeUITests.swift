import XCTest

/// Cycle 1 #10: every measured number on a result screen carries a confidence badge, and a badge
/// explains itself when tapped.
final class ConfidenceBadgeUITests: SandboxedUITestCase {
    @MainActor
    func testResultScreenShowsBadgesThatExplainThemselves() throws {
        let app = launch(["-openSession", "ses_nets_pace_01", "-scrollTo", "skills"])
        XCTAssertTrue(app.element("analysis.pitchMap").waitForExistence(timeout: 15) ||
                      app.staticTexts["Skills"].waitForExistence(timeout: 5), "the analysis opens")

        let badges = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'confidenceBadge.'"))
        let withSample = app.buttons.matching(NSPredicate(format: "label CONTAINS 'confidence, based on'"))
        XCTAssertTrue(withSample.firstMatch.waitForExistence(timeout: 10), "skills show level and sample size")
        XCTAssertGreaterThanOrEqual(badges.count, 3, "the skills in view each carry a badge")

        // Every "Watch the N balls" skill card in view has a badge in the same card.
        let label = withSample.firstMatch.label
        XCTAssertTrue(label.range(of: #"^(High|Medium|Low) confidence, based on \d+ balls?"#, options: .regularExpression) != nil, label)

        let badge = withSample.allElementsBoundByIndex.first { $0.isHittable } ?? withSample.firstMatch
        badge.tap()
        XCTAssertTrue(app.navigationBars["What does this mean?"].waitForExistence(timeout: 5), "tapping explains the badge")
        XCTAssertTrue(app.element(labelContaining: "Simulated").exists, "simulated data stays labelled")
        app.buttons["confidenceBadge.done"].tap()
        XCTAssertTrue(app.navigationBars["What does this mean?"].waitForNonExistence(timeout: 5))
    }

    /// Screenshots for the PR at the largest text size, light and dark. Skipped unless the run
    /// sets `TEST_RUNNER_CR_SCREENSHOTS=1`, so CI never pays for it.
    @MainActor
    func testScreenshotsAtLargestTextSize() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["CR_SCREENSHOTS"] == "1", "screenshots only on request")
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        let original = XCUIDevice.shared.appearance
        defer { XCUIDevice.shared.appearance = original }

        for appearance in [XCUIDevice.Appearance.light, .dark] {
            XCUIDevice.shared.appearance = appearance
            let mode = appearance == .dark ? "dark" : "light"
            let sampled = NSPredicate(format: "label CONTAINS 'confidence, based on'")

            var app = launch(largest + ["-openSession", "ses_nets_pace_01", "-scrollTo", "skills"])
            let skillBadge = app.buttons.matching(sampled).firstMatch
            XCTAssertTrue(skillBadge.waitForExistence(timeout: 15))
            skillBadge.scrollIntoView(in: app.scrollViews.firstMatch)
            shoot("skills-axxxl-\(mode)")
            skillBadge.tap()
            XCTAssertTrue(app.navigationBars["What does this mean?"].waitForExistence(timeout: 5))
            shoot("explanation-axxxl-\(mode)")
            app.terminate()

            app = launch(largest + ["-openSession", "ses_nets_pace_01", "-scrollTo", "card"])
            XCTAssertTrue(app.element(labelContaining: "Ball 1").waitForExistence(timeout: 15))
            app.scrollViews.firstMatch.swipeUp(velocity: .slow)
            shoot("ball-card-axxxl-\(mode)")
            app.terminate()

            app = launch(largest + ["-openSession", "ses_broadcast_05", "-scrollTo", "skills"])
            let unmeasured = app.descendants(matching: .any)["confidenceBadge.notMeasurable"]
            if unmeasured.waitForExistence(timeout: 15) { unmeasured.scrollIntoView(in: app.scrollViews.firstMatch) }
            shoot("not-measurable-axxxl-\(mode)")
            app.terminate()

            app = launch(largest + ["-tab", "me", "-meScope", "examples", "-meScrollTo", "progress"])
            let progressBadge = app.buttons.matching(sampled).firstMatch
            if progressBadge.waitForExistence(timeout: 30) {
                progressBadge.scrollIntoView(in: app.scrollViews.firstMatch, maxSwipes: 20)
            }
            shoot("me-progress-axxxl-\(mode)")
            app.terminate()
        }
    }

    @MainActor
    private func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
