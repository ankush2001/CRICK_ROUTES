import XCTest

/// Ball speed (beta): a seeded on-device session (`-seedLengthSession`, the 1.3 golden with three
/// speeds) shows the speed summary with each speed as a range and the Beta label, never a bare number.
final class SpeedUITests: SandboxedUITestCase {
    @MainActor
    func testSpeedSummaryShowsRangesAndBeta() throws {
        let app = launch(["-seedLengthSession", "-openSession", "ses_ondevice_pose_ball", "-scrollTo", "map"])
        XCTAssertTrue(app.element("lengthStrip").waitForExistence(timeout: 15), "the seeded on-device session")
        let scroll = app.scrollViews.firstMatch

        let median = app.element("speedSummary.median")
        median.scrollIntoView(in: scroll)
        XCTAssertTrue(median.exists, "the median speed with its sample size")
        XCTAssertTrue(median.label.contains("likely between"), "spoken as a range: \(median.label)")
        XCTAssertTrue(median.label.contains("3 balls"), "with its sample size: \(median.label)")

        let fastest = app.buttons["speedSummary.fastest"]
        XCTAssertTrue(fastest.exists, "the fastest ball")
        XCTAssertTrue(fastest.label.contains("likely between"), fastest.label)

        // The ball card: the estimate with its range and Beta, never a bare number.
        fastest.tap()
        let card = app.element("deliveryCard.speed")
        card.scrollIntoView(in: scroll)
        XCTAssertTrue(card.exists, "the ball card's speed")
        XCTAssertTrue(card.label.contains("likely between") && card.label.contains("Beta"), card.label)

        let reason = app.element("speedSummary.reason.bounceNotFound")
        XCTAssertTrue(reason.exists && reason.label.contains("Next time"), "a ball with no speed says why and what to do")
        let note = app.element("speedSummary.validation")
        XCTAssertTrue(note.label.contains("radar gun"), note.label)
    }
}
