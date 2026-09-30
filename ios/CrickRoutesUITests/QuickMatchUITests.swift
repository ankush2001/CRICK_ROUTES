import XCTest

final class QuickMatchUITests: SandboxedUITestCase {
    /// Matches › New match › Quick match › Start, a few balls (field map, Undo, the end-of-over
    /// bowler prompt), then the scorecard.
    @MainActor
    func testQuickMatchFromSetupToScorecard() throws {
        // Example teams first, so setup offers "Quick match" next to "My teams".
        let app = launch(["-tab", "teams", "-seedExampleTeams"])
        XCTAssertTrue(app.element(labelContaining: "Riverside Rangers").waitForExistence(timeout: 15))
        app.tabBars.buttons["Matches"].tap()
        let newMatch = app.buttons["matches.newMatch"]
        XCTAssertTrue(newMatch.waitForExistence(timeout: 10))
        newMatch.tap()

        let quick = app.buttons["matchSetup.quick"]
        XCTAssertTrue(quick.waitForExistence(timeout: 5))
        XCTAssertFalse(quick.isSelected, "with two saved teams, setup starts on My teams")
        quick.tap()
        XCTAssertTrue(quick.isSelected)
        app.buttons["matchSetup.start"].tap()

        // Toss and openers come from setup, so the pad is ready: Home XI bat.
        let score = app.element("scoring.score")
        XCTAssertTrue(score.waitForExistence(timeout: 10))
        XCTAssertEqual(score.label, "Home XI 0 for 0, 0.0 overs")

        let dot = app.buttons["scoring.key.0"]
        dot.tap()
        dot.tap()
        XCTAssertEqual(ScoreLabel(score.label)?.overs, "0.2")

        // A single asks where it went; Skip keeps the ball.
        app.buttons["scoring.key.1"].tap()
        let fieldMap = app.navigationBars["Where did it go?"]
        XCTAssertTrue(fieldMap.waitForExistence(timeout: 5))
        app.buttons["fieldMap.skip"].tap()
        XCTAssertTrue(fieldMap.waitForNonExistence(timeout: 5))
        XCTAssertEqual(score.label, "Home XI 1 for 0, 0.3 overs")

        app.buttons["scoring.key.undo"].tap()
        XCTAssertEqual(score.label, "Home XI 0 for 0, 0.2 overs")

        // Four more dots end the over: the pad asks who bowls next.
        for _ in 0..<4 { dot.tap() }
        let endOfOver = app.navigationBars["End of over"]
        XCTAssertTrue(endOfOver.waitForExistence(timeout: 5), "the bowler prompt opens by itself")
        let bowler = app.buttons.matching(identifier: "bowlerPicker.row").firstMatch
        XCTAssertTrue(bowler.isEnabled, "eligible bowlers are listed first")
        bowler.tap()
        XCTAssertTrue(endOfOver.waitForNonExistence(timeout: 5))
        XCTAssertEqual(score.label, "Home XI 0 for 0, 1.0 overs")

        app.buttons["scoring.scorecard"].tap()
        XCTAssertTrue(app.navigationBars["Scorecard"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(labelContaining: "Home XI v Away XI").waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(labelContaining: "Home 1").exists, "the openers are on the card")
    }
}
