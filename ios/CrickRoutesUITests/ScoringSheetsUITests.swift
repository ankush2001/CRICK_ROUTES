import XCTest

/// Regression test for the scoring pad's sheets. A root onboarding wrapper (a `fullScreenCover`,
/// then an animated container) once left UIKit unable to present sheets when the app launched
/// straight into a pushed scoring screen while onboarding was showing: the pad's sheets silently
/// did nothing, and no test noticed (see `AccountOnboardingHost` in OnboardingFlow.swift).
///
/// This walks that path. A first launch (onboarding shows) goes straight into a live match
/// whose pad needs a sheet the moment it appears (`-demoPrompt newBowler`: who bowls next?).
/// That prompt is what makes the old wrapper fail every time: it lost both the onboarding and
/// the sheet. Then the extras (Wide), field map (Four) and wicket (OUT) sheets must all open.
final class ScoringSheetsUITests: SandboxedUITestCase {
    @MainActor
    func testScoringPadSheetsOpenAfterOnboarding() throws {
        let app = launch(["-tab", "matches", "-demoLiveMatch", "-demoPrompt", "newBowler", "-openScoring"], atOnboarding: true)
        app.buttons["onboarding.guest"].tap()

        // The over has just ended: the pad asks who bowls next, by itself.
        let endOfOver = app.navigationBars["End of over"]
        XCTAssertTrue(endOfOver.waitForExistence(timeout: 15), "the bowler prompt opens as the pad appears")
        app.buttons.matching(identifier: "bowlerPicker.row").firstMatch.tap()
        XCTAssertTrue(endOfOver.waitForNonExistence(timeout: 5))

        let score = app.element("scoring.score")
        XCTAssertTrue(score.waitForExistence(timeout: 5))
        let before = try XCTUnwrap(ScoreLabel(score.label), score.label)

        // Wide: the extras sheet.
        app.buttons["scoring.key.wide"].tap()
        XCTAssertTrue(app.navigationBars["Wide"].waitForExistence(timeout: 5), "tapping Wide opens the wide sheet")
        app.buttons["scoringSheet.cancel"].tap()
        XCTAssertTrue(app.navigationBars["Wide"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(ScoreLabel(score.label), before, "cancelling records nothing")

        // Four: recorded at once, then "Where did it go?".
        app.buttons["scoring.key.4"].tap()
        let fieldMapSheet = app.navigationBars["Where did it go?"]
        XCTAssertTrue(fieldMapSheet.waitForExistence(timeout: 5), "tapping Four opens the field map")
        let save = app.buttons["fieldMap.save"]
        XCTAssertFalse(save.isEnabled, "nothing placed yet")
        app.element("fieldMap").coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.3)).tap()
        XCTAssertTrue(save.wait(for: \.isEnabled, toEqual: true, timeout: 5), "a tap on the field enables Save")
        save.tap()
        XCTAssertTrue(fieldMapSheet.waitForNonExistence(timeout: 5))
        let after = try XCTUnwrap(ScoreLabel(score.label), score.label)
        XCTAssertEqual(after.runs, before.runs + 4)
        XCTAssertEqual(after.wickets, before.wickets)
        XCTAssertNotEqual(after.overs, before.overs)

        // OUT: the wicket sheet.
        app.buttons["scoring.key.out"].tap()
        XCTAssertTrue(app.navigationBars["How out?"].waitForExistence(timeout: 5), "tapping OUT opens the wicket sheet")
        app.buttons["scoringSheet.cancel"].tap()
        XCTAssertTrue(app.navigationBars["How out?"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(ScoreLabel(score.label), after)
    }
}
