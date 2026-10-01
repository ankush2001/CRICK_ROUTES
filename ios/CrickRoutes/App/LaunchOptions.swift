import Foundation

/// Debug-only launch arguments for deterministic screenshots and UI tests, e.g.
/// `-openSession ses_nets_pace_01 -scrollTo insights -playEvidence 0`
/// `-tab analyse -importVideo /path/clip.mp4 -autoRun`
///
/// Every UI test also passes `-uiTesting` (see `uiTesting`). Each feature has more flags in its
/// `*Debug.swift` (`MatchesDebug`, `CollabDebug`, `TeamsDebug`, `MeDebug`, `AccountDebug`).
enum LaunchOptions {
    /// `-uiTesting`: this launch keeps **everything** in a fresh test sandbox instead of the
    /// user's data: files in a new temporary folder, settings in a separate `UserDefaults`
    /// suite, and the account identity under a separate Keychain service, all emptied at launch.
    /// So it starts like a first launch (onboarding shows), and nothing it does outlives it.
    /// The app gets the same sandbox while it hosts the unit tests. See `DataLocation`.
    static var uiTesting: Bool { flag("-uiTesting") }
    /// `-reuseSandbox` (with `-uiTesting`): keep the previous test launch's sandbox instead of
    /// emptying it, for the relaunch test (#17) that kills the app mid-over and launches it again.
    static var reuseSandbox: Bool { flag("-reuseSandbox") }
    static var openSession: String? { value(for: "-openSession") }
    /// "card" | "skills" | "insights" | "map"
    static var scrollTo: String? { value(for: "-scrollTo") }
    /// Open the Review Deck once the session loads.
    static var openReviewDeck: Bool { flag("-openReviewDeck") }
    /// Start the Review Deck's first card in "fix" mode.
    static var reviewFix: Bool { flag("-reviewFix") }
    /// Open the drill sheet for this drill id, e.g. `-openDrill drill_offstump_gate`.
    static var openDrill: String? { value(for: "-openDrill") }
    /// Expand "How it's calculated" on this metric, e.g. `-expandMetric footwork`.
    static var expandMetric: String? { value(for: "-expandMetric") }
    /// Index into the session's insights to start the Evidence Reel for.
    static var playEvidence: Int? { value(for: "-playEvidence").flatMap(Int.init) }
    static var panel: String? { value(for: "-panel") }
    /// "home" | "sessions" | "analyse"
    static var tab: String? { value(for: "-tab") }
    /// Start the new-analysis flow with this file already picked.
    static var importVideo: String? { value(for: "-importVideo") }
    /// Continue through upload and analysis automatically after `-importVideo`.
    static var autoRun: Bool { flag("-autoRun") }
    static var simulateUploadFailure: Bool { flag("-simulateUploadFailure") }

    private static func value(for name: String) -> String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
        #else
        return nil
        #endif
    }

    private static func flag(_ name: String) -> Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains(name)
        #else
        false
        #endif
    }
}

/// Navigation value for opening a session's analysis.
struct SessionRoute: Hashable {
    let id: String
}
