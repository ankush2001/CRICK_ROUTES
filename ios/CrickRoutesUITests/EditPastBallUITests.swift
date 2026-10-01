import XCTest

final class EditPastBallUITests: SandboxedUITestCase {
    /// Cycle 1 #4: a finished match's scorecard › Ball by ball › edit the first ball (1 → 4),
    /// then the scorecard total and the change log show the change.
    @MainActor
    func testEditAPastBallUpdatesTheScorecardAndChangeLog() throws {
        let app = launch(["-tab", "matches", "-demoFinishedMatch", "-openScorecard"])
        XCTAssertTrue(app.navigationBars["Scorecard"].waitForExistence(timeout: 15))

        // First innings total before the edit.
        let firstInnings = app.segmentedControls.buttons.element(boundBy: 0)
        XCTAssertTrue(firstInnings.waitForExistence(timeout: 5))
        firstInnings.tap()
        let total = app.element("scorecard.total")
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        let runsBefore = try XCTUnwrap(Self.runs(total.label), total.label)

        let ballByBall = app.buttons["scorecard.ballByBall"]
        ballByBall.scrollIntoView(in: app.scrollViews.firstMatch)
        ballByBall.tap()
        XCTAssertTrue(app.navigationBars["Ball by ball"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons.element(boundBy: 0).tap()

        // The first ball of the match was a single. Make it a four.
        let firstBall = app.buttons["ballByBall.ball.0.1"]
        firstBall.scrollIntoView(in: app.scrollViews["ballByBall.list"], maxSwipes: 3)
        XCTAssertTrue(firstBall.label.contains("1 run"), firstBall.label)
        firstBall.tap()
        XCTAssertTrue(app.navigationBars["Edit ball"].waitForExistence(timeout: 5))
        app.buttons["editBall.run.4"].tap()
        let save = app.buttons["editBall.save"]
        save.scrollIntoView(in: app.scrollViews["editBall.form"])
        XCTAssertTrue(save.isEnabled)
        save.tap()
        XCTAssertTrue(app.navigationBars["Edit ball"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(firstBall.waitForExistence(timeout: 5))
        XCTAssertTrue(firstBall.label.contains("four") && firstBall.label.contains("edited"), firstBall.label)

        // The change log says what changed.
        app.buttons["ballByBall.changeLog"].tap()
        XCTAssertTrue(app.navigationBars["Change log"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(labelContaining: "ball 0.1 edited").waitForExistence(timeout: 5))
        XCTAssertTrue(app.element(labelContaining: "Ball changed from 1 run to four").exists)

        // Back on the scorecard, the first innings has 3 more runs.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Scorecard"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.element("scorecard.editedNote").waitForExistence(timeout: 5))
        XCTAssertEqual(Self.runs(app.element("scorecard.total").label), runsBefore + 3)
    }

    /// "Strikers 78-3 (10.0)" → 78.
    static func runs(_ label: String) -> Int? {
        guard let range = label.range(of: #"\d+-\d+"#, options: .regularExpression) else { return nil }
        return Int(label[range].split(separator: "-")[0])
    }
}
