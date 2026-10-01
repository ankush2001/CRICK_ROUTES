import XCTest

/// #17 (gate for Cycle 1 #5, "never lose a match"): score part of an over, edit a past ball,
/// kill the app mid-over, launch it again on the same sandbox, and the match, the over and the
/// edit are all still there.
final class RelaunchUITests: SandboxedUITestCase {
    @MainActor
    func testKillingTheAppMidOverLosesNothing() throws {
        let app = launch(["-tab", "matches", "-demoLiveMatch", "-openScoring"])
        let score = app.element("scoring.score")
        XCTAssertTrue(score.waitForExistence(timeout: 15))

        // Edit a past ball first: the chase's first ball, a dot, becomes a four.
        app.buttons["scoring.scorecard"].tap()
        XCTAssertTrue(app.navigationBars["Scorecard"].waitForExistence(timeout: 5))
        let ballByBall = app.buttons["scorecard.ballByBall"]
        ballByBall.scrollIntoView(in: app.scrollViews.firstMatch)
        ballByBall.tap()
        XCTAssertTrue(app.navigationBars["Ball by ball"].waitForExistence(timeout: 5))
        let firstBall = app.buttons["ballByBall.ball.0.1"]
        firstBall.scrollIntoView(in: app.scrollViews["ballByBall.list"], maxSwipes: 3)
        firstBall.tap()
        XCTAssertTrue(app.navigationBars["Edit ball"].waitForExistence(timeout: 5))
        app.buttons["editBall.run.4"].tap()
        let save = app.buttons["editBall.save"]
        save.scrollIntoView(in: app.scrollViews["editBall.form"])
        save.tap()
        XCTAssertTrue(app.navigationBars["Edit ball"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(firstBall.waitForExistence(timeout: 5))
        XCTAssertTrue(firstBall.label.contains("edited"), firstBall.label)

        // Back on the pad: two more balls, part-way through the over.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(score.waitForExistence(timeout: 5))
        let start = try XCTUnwrap(ScoreLabel(score.label), score.label)
        app.buttons["scoring.key.0"].tap()
        app.buttons["scoring.key.0"].tap()
        let beforeKill = try XCTUnwrap(ScoreLabel(score.label), score.label)
        XCTAssertNotEqual(beforeKill.overs, start.overs, "the balls were recorded")
        XCTAssertFalse(beforeKill.overs.hasSuffix(".0"), "still mid-over")
        let labelBeforeKill = score.label

        // Kill it, no warning, and launch again on the same data.
        app.terminate()
        let relaunched = XCUIApplication()
        relaunched.launchArguments = ["-uiTesting", "-reuseSandbox", "-tab", "matches", "-openScoring"]
        relaunched.launch()
        let scoreAgain = relaunched.element("scoring.score")
        XCTAssertTrue(scoreAgain.waitForExistence(timeout: 15), "the live match reopens on the pad")
        XCTAssertEqual(scoreAgain.label, labelBeforeKill, "same score, same over, same ball")

        // The edit survived too.
        relaunched.buttons["scoring.scorecard"].tap()
        XCTAssertTrue(relaunched.element("scorecard.editedNote").waitForExistence(timeout: 5))
        let ballByBallAgain = relaunched.buttons["scorecard.ballByBall"]
        ballByBallAgain.scrollIntoView(in: relaunched.scrollViews.firstMatch)
        ballByBallAgain.tap()
        let firstBallAgain = relaunched.buttons["ballByBall.ball.0.1"]
        firstBallAgain.scrollIntoView(in: relaunched.scrollViews["ballByBall.list"], maxSwipes: 3)
        XCTAssertTrue(firstBallAgain.waitForExistence(timeout: 5))
        XCTAssertTrue(firstBallAgain.label.contains("four") && firstBallAgain.label.contains("edited"), firstBallAgain.label)
    }
}
