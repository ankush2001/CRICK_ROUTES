import XCTest

/// Base for UI tests. Every launch passes `-uiTesting`, so the app keeps everything in a fresh
/// test sandbox (files, settings and Keychain; see `DataLocation` in the app) and starts like a
/// first launch: onboarding shows, and the developer's own data on the simulator is never read
/// or changed. Feature flags come from `LaunchOptions` and each feature's `*Debug.swift`.
class SandboxedUITestCase: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Launches the app in a fresh sandbox with `arguments`. Unless `atOnboarding`, it goes past
    /// onboarding as a guest, so the test starts in the app. The first-launch welcome pages are
    /// left out (`-skipWelcome`), so onboarding opens on its hand-off; `WelcomeUITests` covers them.
    @MainActor
    @discardableResult
    func launch(_ arguments: [String] = [], atOnboarding: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-skipWelcome"] + arguments
        app.launch()
        let guest = app.buttons["onboarding.guest"]
        XCTAssertTrue(guest.waitForExistence(timeout: 15), "a fresh sandbox starts at onboarding")
        if !atOnboarding { guest.tap() }
        return app
    }
}

extension XCUIApplication {
    /// Any element with this accessibility identifier, whatever its type.
    func element(_ identifier: String) -> XCUIElement {
        descendants(matching: .any)[identifier].firstMatch
    }

    /// The first element of any type whose label contains `text` (cards and rows often
    /// combine their texts into one element).
    func element(labelContaining text: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}

extension XCUIElement {
    /// Swipes `container` up until this element can be tapped (lazy lists build rows on scroll).
    @MainActor
    func scrollIntoView(in container: XCUIElement, maxSwipes: Int = 8) {
        var swipes = 0
        while !(exists && isHittable) && swipes < maxSwipes {
            container.swipeUp(velocity: .slow)
            swipes += 1
        }
    }
}

/// Runs and wickets from the scoring pad's score label, e.g. "Titans 57 for 3, 6.2 overs".
struct ScoreLabel: Equatable {
    var runs: Int
    var wickets: Int
    var overs: String

    init?(_ label: String) {
        let pattern = /(\d+) for (\d+), ([\d.]+) overs/
        guard let m = label.firstMatch(of: pattern), let r = Int(m.1), let w = Int(m.2) else { return nil }
        runs = r
        wickets = w
        overs = String(m.3)
    }
}
