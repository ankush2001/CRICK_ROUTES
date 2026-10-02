import XCTest

/// "Keep your videos": an example session's menu exports a data-only package through the system
/// share sheet. Test launches use the fake Photos saver, so the real library is never touched.
final class KeepVideosUITests: SandboxedUITestCase {
    /// My videos › Save to Photos with the fake saver (`-uiTesting` never uses the real library),
    /// then Settings shows where videos live and the auto-save setting is off by default.
    @MainActor
    func testMyVideosSavesToPhotosWithTheFakeSaver() throws {
        let app = launch(["-tab", "me", "-openMeVideos", "-seedVideoSession"])
        XCTAssertTrue(app.navigationBars["My videos"].waitForExistence(timeout: 10))

        let save = app.buttons["videos.saveToPhotos"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "the seeded video has a Save to Photos button")
        save.tap()
        let saved = app.alerts["Saved to Photos"]
        XCTAssertTrue(saved.waitForExistence(timeout: 10), "the fake saver reports success")
        XCTAssertTrue(saved.staticTexts.element(matching: NSPredicate(format: "label CONTAINS %@", "keeps its own copy")).exists)
        saved.buttons["OK"].tap()
        XCTAssertTrue(app.element(labelContaining: "Your video").exists, "the app's copy is still listed")

        app.navigationBars["My videos"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.element("settings.videosWhere").waitForExistence(timeout: 5))
        // The row is an icon plus text; on some runtimes the identifier lands on the icon, so look
        // for the wording itself.
        XCTAssertTrue(app.element(labelContaining: "not in iCloud backup").exists, "where videos live")
        let toggle = app.switches["settings.autoSavePhotos"]
        toggle.scrollIntoView(in: app.collectionViews.firstMatch)
        XCTAssertTrue(toggle.exists, "Also save new recordings to Photos")
        XCTAssertEqual(toggle.value as? String, "0", "off by default")
    }

    @MainActor
    func testExampleSessionExportsThroughTheShareSheet() throws {
        let app = launch(["-openSession", "ses_nets_pace_01"])
        XCTAssertTrue(app.element("analysis.pitchMap").waitForExistence(timeout: 15), "the session opens")

        let menu = app.buttons["analysis.menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "the session menu")
        menu.tap()
        let export = app.buttons["analysis.export"]
        XCTAssertTrue(export.waitForExistence(timeout: 5), "Export session… is in the menu")
        XCTAssertFalse(app.buttons["analysis.saveToPhotos"].exists, "an example has no video to save")
        export.tap()

        XCTAssertTrue(app.navigationBars["Export session"].waitForExistence(timeout: 5), "the export sheet")
        XCTAssertTrue(app.element(labelContaining: "Example sessions don't have one").exists, "no video, and it says why")
        XCTAssertTrue(app.element(labelContaining: "analysis.json").exists)
        XCTAssertTrue(app.element(labelContaining: "README.txt").exists)
        XCTAssertTrue(app.element(labelContaining: "simulated example data").exists, "the engine is labelled")

        let share = app.buttons["export.share"]
        XCTAssertTrue(share.exists)
        share.tap()

        // The system share sheet (its element names vary between iOS versions).
        let candidates = [app.otherElements["ActivityListView"], app.collectionViews["ActivityListView"],
                          app.element(labelContaining: "Save to Files"), app.element(labelContaining: "AirDrop")]
        let anyShown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in candidates.contains { $0.exists } }, object: nil)
        let shown = XCTWaiter().wait(for: [anyShown], timeout: 15) == .completed
        XCTAssertTrue(shown, "the share sheet opens with the package")
    }
}
