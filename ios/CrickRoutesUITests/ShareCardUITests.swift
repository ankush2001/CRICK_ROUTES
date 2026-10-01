import XCTest

final class ShareCardUITests: SandboxedUITestCase {
    /// Cycle 1 #14: a finished example match's scorecard › Export › Share card shows the preview;
    /// picking the innings card and the Story size updates it. The share sheet isn't opened.
    @MainActor
    func testShareCardPreviewAndSize() throws {
        let app = launch(["-tab", "matches", "-demoFinishedMatch", "-openScorecard"])
        XCTAssertTrue(app.navigationBars["Scorecard"].waitForExistence(timeout: 15))

        let export = app.buttons["scorecard.export"]
        XCTAssertTrue(export.waitForExistence(timeout: 5))
        export.tap()
        let shareCard = app.buttons["scorecard.export.card"]
        XCTAssertTrue(shareCard.waitForExistence(timeout: 5))
        shareCard.tap()

        XCTAssertTrue(app.navigationBars["Share card"].waitForExistence(timeout: 5))
        let preview = app.element("shareCard.preview")
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertTrue(preview.label.contains("Square") && preview.label.contains("1080 × 1080"), preview.label)
        XCTAssertTrue((preview.value as? String ?? "").contains("Example data"), String(describing: preview.value))
        XCTAssertTrue(app.element("shareCard.initialsNote").exists)

        // The second innings card, then the Story size.
        app.buttons["shareCard.kind.2"].tap()
        XCTAssertTrue(app.buttons["shareCard.kind.2"].isSelected)
        XCTAssertTrue((preview.value as? String ?? "").contains("2nd innings"), String(describing: preview.value))
        app.buttons["shareCard.size.story"].tap()
        XCTAssertTrue(app.buttons["shareCard.size.story"].isSelected)
        XCTAssertTrue(app.element(labelContaining: "1080 × 1920 px").waitForExistence(timeout: 5))
        XCTAssertTrue(preview.label.contains("Story"), preview.label)
        XCTAssertTrue(app.buttons["shareCard.share"].isEnabled)
        if ProcessInfo.processInfo.environment["CR_UI_SCREENSHOTS"] != nil { attach(app, "innings-card-preview-story") }

        app.buttons["shareCard.cancel"].tap()
        XCTAssertTrue(app.navigationBars["Scorecard"].waitForExistence(timeout: 5))
    }

    /// Screenshots of the preview for the PR, at the largest accessibility text size: the
    /// scorecard's card and a player's best knock. Runs only when `CR_UI_SCREENSHOTS` is set
    /// (`TEST_RUNNER_CR_UI_SCREENSHOTS=1`), so CI doesn't pay for it.
    @MainActor
    func testShareCardPreviewAtLargestTextSize() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["CR_UI_SCREENSHOTS"] != nil, "screenshots only")
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        var app = launch(["-tab", "matches", "-demoFinishedMatch", "-openScorecard"] + largest)
        XCTAssertTrue(app.navigationBars["Scorecard"].waitForExistence(timeout: 15))
        app.buttons["scorecard.export"].tap()
        app.buttons["scorecard.export.card"].tap()
        XCTAssertTrue(app.element("shareCard.preview").waitForExistence(timeout: 10))
        attach(app, "scorecard-card-largest-text-top")
        app.swipeUp()
        attach(app, "scorecard-card-largest-text-details")
        app.terminate()

        app = launch(["-tab", "teams", "-seedExampleTeams", "-openPlayer", "1"])
        let share = app.buttons["profile.shareBestKnock"]
        XCTAssertTrue(share.waitForExistence(timeout: 20))
        share.tap()
        XCTAssertTrue(app.element("shareCard.preview").waitForExistence(timeout: 10))
        attach(app, "best-knock-preview")
        app.buttons["shareCard.size.story"].tap()
        attach(app, "best-knock-preview-story")
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
