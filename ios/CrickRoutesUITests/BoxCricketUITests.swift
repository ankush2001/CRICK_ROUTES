import XCTest

final class BoxCricketUITests: SandboxedUITestCase {
    /// Cycle 2 #6: Matches › New match › Box cricket › Start, a side-wall hit from the quick
    /// keys, then the scorecard's "House rules: …" header.
    @MainActor
    func testBoxCricketWallHitAndHouseRulesHeader() throws {
        let app = launch(["-tab", "matches"])
        let newMatch = app.buttons["matches.newMatch"]
        XCTAssertTrue(newMatch.waitForExistence(timeout: 10))
        newMatch.tap()

        let box = app.buttons["matchSetup.format.box"]
        XCTAssertTrue(box.waitForExistence(timeout: 5))
        box.tap()
        XCTAssertTrue(box.isSelected)
        app.buttons["matchSetup.start"].tap()

        let score = app.element("scoring.score")
        XCTAssertTrue(score.waitForExistence(timeout: 10))
        XCTAssertEqual(score.label, "Home XI 0 for 0, 0.0 overs")

        // The box preset's walls are one tap each: the side wall is worth 1, and isn't run.
        let sideWall = app.buttons["scoring.key.wall.sideWall"]
        XCTAssertTrue(sideWall.exists)
        XCTAssertTrue(app.buttons["scoring.key.wall.roof"].exists)
        sideWall.tap()
        XCTAssertEqual(score.label, "Home XI 1 for 0, 0.1 overs")

        app.buttons["scoring.scorecard"].tap()
        XCTAssertTrue(app.navigationBars["Scorecard"].waitForExistence(timeout: 5))
        let rules = app.element("scorecard.houseRules")
        XCTAssertTrue(rules.waitForExistence(timeout: 5))
        XCTAssertTrue(rules.label.hasPrefix("House rules: Box cricket"), rules.label)
        XCTAssertTrue(rules.label.contains("roof = out"), rules.label)
    }
}
