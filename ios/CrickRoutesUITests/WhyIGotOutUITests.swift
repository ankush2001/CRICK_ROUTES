import XCTest

final class WhyIGotOutUITests: SandboxedUITestCase {
    /// "Why I got out" (Cycle 1 #19): on an example match, link a net clip to one of Arjun's
    /// wickets from his profile, then see it under Dismissals with the honest count.
    @MainActor
    func testLinkANetClipToAWicketAndSeeItInDismissals() throws {
        let app = launch(["-tab", "teams", "-seedExampleTeams", "-seedNetClipFor", "example_rangers_1", "-scrollTo", "dismissals"])
        app.segmentedControls.buttons["Players"].tap()
        let arjun = app.buttons["teams.player.example_rangers_1"]
        XCTAssertTrue(arjun.waitForExistence(timeout: 10))
        arjun.tap()

        XCTAssertTrue(app.element("dismissals.linkHint").waitForExistence(timeout: 10), "no clips linked yet")
        let link = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'dismissals.link.'")).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()

        let clip = app.element("linkClips.option.ses_uitest_netclip")
        XCTAssertTrue(clip.waitForExistence(timeout: 10), "Arjun's net session is offered")
        clip.tap()
        app.buttons["linkClips.save"].tap()

        XCTAssertTrue(app.element("netClip.ses_uitest_netclip").waitForExistence(timeout: 5), "the clip shows next to the dismissal")
        let linked = app.element("dismissals.linkedCount")
        XCTAssertTrue(linked.label.hasPrefix("Net clips linked to 1 of "), linked.label)
        XCTAssertFalse(app.element("dismissals.linkHint").exists)
    }
}
