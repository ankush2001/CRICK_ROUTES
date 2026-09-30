import XCTest

final class TeamsUITests: SandboxedUITestCase {
    /// Load the example teams, open a player's batting stats, then the leaderboards.
    @MainActor
    func testExampleTeamsPlayerStatsAndLeaderboards() throws {
        let app = launch(["-tab", "teams"])
        let load = app.buttons["teams.loadExamples"]
        XCTAssertTrue(load.waitForExistence(timeout: 10), "a fresh sandbox has no teams")
        load.tap()
        XCTAssertTrue(app.element(labelContaining: "Riverside Rangers").waitForExistence(timeout: 15))

        app.segmentedControls.buttons["Players"].tap()
        let arjun = app.buttons["teams.player.example_rangers_1"]
        XCTAssertTrue(arjun.waitForExistence(timeout: 5))
        arjun.tap()

        XCTAssertTrue(app.navigationBars["Arjun Mehta"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Batting"].exists)
        let runs = app.element("profile.batting.runs")
        XCTAssertTrue(runs.exists)
        XCTAssertTrue(runs.label.hasSuffix("Runs"), runs.label)
        XCTAssertNotNil(Int(runs.label.prefix { $0.isNumber }), "a number of runs: \(runs.label)")
        XCTAssertTrue(app.element("profile.batting.average").exists)
        XCTAssertTrue(app.element("profile.batting.strikeRate").exists)

        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.segmentedControls.buttons["Leaderboards"].tap()
        XCTAssertTrue(app.staticTexts["Most runs"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Most wickets"].exists)
    }
}
