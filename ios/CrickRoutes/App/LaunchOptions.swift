import Foundation

/// Debug-only launch arguments for deterministic screenshots and UI tests, e.g.
/// `-openSession ses_nets_pace_01 -scrollTo insights -playEvidence 0`.
enum LaunchOptions {
    static var openSession: String? { value(for: "-openSession") }
    /// "card" | "insights"
    static var scrollTo: String? { value(for: "-scrollTo") }
    /// Index into the session's insights to start the Evidence Reel for.
    static var playEvidence: Int? { value(for: "-playEvidence").flatMap(Int.init) }
    static var panel: String? { value(for: "-panel") }

    private static func value(for flag: String) -> String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
        #else
        return nil
        #endif
    }
}

/// Navigation value for opening a session's analysis.
struct SessionRoute: Hashable {
    let id: String
}
