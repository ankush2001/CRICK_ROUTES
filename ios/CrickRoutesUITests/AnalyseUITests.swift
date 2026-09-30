import XCTest

final class AnalyseUITests: SandboxedUITestCase {
    /// A bundled example session shows its pitch map and Skills, and the Review Deck opens.
    @MainActor
    func testExampleSessionPitchMapSkillsAndReviewDeck() throws {
        let app = launch(["-openSession", "ses_nets_pace_01"])

        XCTAssertTrue(app.element("analysis.pitchMap").waitForExistence(timeout: 15), "the pitch map")
        XCTAssertTrue(app.element(labelContaining: "Simulated").exists || app.element(labelContaining: "SIMULATED").exists,
                      "simulated data is labelled")

        let review = app.buttons["skills.review"]
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        review.scrollIntoView(in: app.scrollViews.firstMatch)
        XCTAssertTrue(app.staticTexts["Skills"].exists, "the Skills section")
        XCTAssertTrue(review.label.hasPrefix("Review "), review.label)
        review.tap()

        let done = app.buttons["reviewDeck.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "the Review Deck opens")
        let title = app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Ball 1 of'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "it starts at the first ball to review")
        XCTAssertTrue(app.element(labelContaining: "Example session").exists, "edits to an example aren't saved, and it says so")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
    }
}
