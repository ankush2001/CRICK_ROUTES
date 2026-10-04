import XCTest

final class PitchMapLengthUITests: SandboxedUITestCase {
    /// A seeded length-only result (`-seedLengthSession`) opens on the length strip, with a ball
    /// listed as not measurable and why.
    @MainActor
    func testLengthOnlyResultShowsTheLengthStripAndWhyBallsWerentMeasured() throws {
        let app = launch(["-seedLengthSession", "-openSession", "ses_ondevice_pose_ball"])
        let strip = app.element("lengthStrip")
        XCTAssertTrue(strip.waitForExistence(timeout: 15), "the length strip instead of 'Pitch map unavailable'")
        XCTAssertFalse(app.element(labelContaining: "Pitch map unavailable").exists)
        XCTAssertTrue(app.element("lengthStrip.median").exists, "the median with its sample size")
        if screenshots { attach(app, "length-strip") }

        let reason = app.element("lengthStrip.reason.bounceNotFound")
        reason.scrollIntoView(in: app.scrollViews.firstMatch)
        XCTAssertTrue(reason.exists, "a ball that wasn't measurable says why")
        XCTAssertTrue(reason.label.contains("Ball 3: Bounce not found"), reason.label)
        XCTAssertTrue(reason.label.contains("Next time"), reason.label)
        XCTAssertTrue(app.element("lengthStrip.validation").exists, "the 'needs a validation day' note")
        if screenshots { attach(app, "length-strip-not-measurable") }
    }

    /// The calibration screen on a drawn pitch (`-calibrationDemo`): six taps where the points
    /// are, and the engine's check accepts them.
    @MainActor
    func testCalibrationAcceptsSixTapsOnTheStumpsAndCreases() throws {
        let app = launch(["-tab", "analyse", "-calibrationDemo"])
        let frame = app.element("calibration.frame")
        XCTAssertTrue(frame.waitForExistence(timeout: 15), "the calibration screen")
        XCTAssertTrue(app.element(labelContaining: "Point 1 of 6").waitForExistence(timeout: 5))

        // The demo frame is 1080 × 1920, fitted into the frame area; these are its true points.
        let taps: [(Double, Double)] = [(0.49697, 0.75371), (0.16660, 0.68097), (0.83697, 0.68019),
                                        (0.50959, 0.51440), (0.43937, 0.51682), (0.57965, 0.51646)]
        let box = frame.frame
        let aspect = 1080.0 / 1920.0
        var w = box.width, h = w / aspect
        if h > box.height { h = box.height; w = h * aspect }
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for (u, v) in taps {
            let x = box.minX + (box.width - w) / 2 + u * w
            let y = box.minY + (box.height - h) / 2 + v * h
            origin.withOffset(CGVector(dx: x, dy: y)).tap()
        }
        XCTAssertTrue(app.element(labelContaining: "All 6 points tapped").waitForExistence(timeout: 5))
        let verdict = app.element("calibration.verdict")
        XCTAssertTrue(verdict.waitForExistence(timeout: 5))
        XCTAssertTrue(verdict.label.hasPrefix("The taps fit"), verdict.label)
        XCTAssertTrue(app.buttons["calibration.use"].isEnabled)
        XCTAssertTrue(app.buttons["calibration.skip"].exists, "skipping is always possible")
        if screenshots { attach(app, "calibration-six-taps") }
    }

    /// Screenshots at the largest accessibility text size for the PR. Runs only when
    /// `CR_UI_SCREENSHOTS` is set (`TEST_RUNNER_CR_UI_SCREENSHOTS=1`), so CI doesn't pay for it.
    @MainActor
    func testScreenshotsAtLargestTextSize() throws {
        try XCTSkipUnless(screenshots, "screenshots only")
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        var app = launch(["-tab", "analyse", "-calibrationDemo"] + largest)
        XCTAssertTrue(app.element("calibration.frame").waitForExistence(timeout: 15))
        attach(app, "calibration-largest-text")
        app.terminate()
        app = launch(["-seedLengthSession", "-openSession", "ses_ondevice_pose_ball", "-scrollTo", "map"] + largest)
        XCTAssertTrue(app.element("lengthStrip").waitForExistence(timeout: 15))
        attach(app, "length-strip-largest-text")
        app.terminate()
        app = launch(["-seedLengthSession", "-openSession", "ses_ondevice_pose_ball", "-scrollTo", "map"])
        XCTAssertTrue(app.element("lengthStrip").waitForExistence(timeout: 15))
        attach(app, "length-strip-scrolled")
    }

    private var screenshots: Bool { ProcessInfo.processInfo.environment["CR_UI_SCREENSHOTS"] != nil }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
