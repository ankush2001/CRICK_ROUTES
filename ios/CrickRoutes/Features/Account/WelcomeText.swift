import Foundation

/// The welcome pages' words (opening concept C, "Thumb-first", founder pick 2026-10-03), kept
/// here so a unit test can hold them to the honesty rules: on-device analysis is **beta**, the
/// pitch map's length is **beta** (it needs the tap calibration and isn't validated until the
/// validation day, D5), line and speed are **coming**, no accuracy claims. The promise page reuses
/// `OurPromise` (marketing/promise.md, approved) instead of a second copy of the wording.
enum WelcomeText {
    // MARK: Welcome 1: what it does

    static let whatTitle = "Score the match.\nStudy the nets."

    struct Feature: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let body: String
        /// Shows a "Beta" chip next to the title.
        let beta: Bool
    }

    static let features: [Feature] = [
        Feature(id: "scoring", symbol: "list.number", title: "Ball-by-ball scoring",
                body: "Every ball saved as you go, with scorecards and career stats for your players.", beta: false),
        Feature(id: "video", symbol: "video.fill", title: "Net-session video",
                body: "Footwork, head and balance, measured on your iPhone.", beta: true),
        // Shown as "Pitch map (length) · Beta": the title with the Beta chip.
        Feature(id: "pitchMap", symbol: "scope", title: "Pitch map (length)",
                body: "How far down the pitch each ball bounces, filmed from behind the bowler. Needs a quick calibration (you tap the stumps), and accuracy isn't checked yet. Speed comes from the same video as a likely range (beta); line is coming.", beta: true),
    ]

    static let betaChip = "Beta"

    // MARK: Welcome 2: the promise

    static let promiseTitle = "Our promise"

    /// One of the big "0" lines. `pointID` is the `OurPromise` point it stands for.
    struct Zero: Identifiable {
        let pointID: String
        let text: String
        var id: String { pointID }
        /// What VoiceOver and the art say together, e.g. "0 ads. Ever."
        var spoken: String { "0 \(text)" }
    }

    static let zeros: [Zero] = [
        Zero(pointID: "noAds", text: "ads. Ever."),
        Zero(pointID: "freeStats", text: "paywalls on your own stats."),
        Zero(pointID: "videos", text: "videos leave your phone unless you share them."),
    ]

    /// The promise points the "0" lines stand for, in their approved words, e.g.
    /// "No ads. Ever. Your stats, free forever. Your videos stay on your phone."
    static var promiseSummary: String {
        zeros.compactMap { zero in OurPromise.points.first { $0.id == zero.pointID }?.title }
            .joined(separator: " ")
    }

    static var promiseFooter: String { OurPromise.footer }
    static let readPromise = "Read our promise"

    // MARK: Sign in (the hand-off into onboarding)

    /// Without cloud sign-in in this build (CI, UI tests, a build without the Firebase config):
    /// the page is the local hand-off, as before cloud sign-in existed.
    static let handoffTitle = "Set up your profile"
    static let handoffBody = "Your name and batting hand, stored only on this phone. No email or phone number needed."
    static let createProfile = "Create your profile"

    /// With cloud sign-in: Google (and phone, once approved) first, then the local choices.
    static let signInTitle = "Sign in"
    static let signInBody = "Signing in backs up your teams, players and matches. They stay on this phone too, and your videos stay on your phone."
    static let signInLocalNote = "Or keep everything on this phone: no email or phone number needed."
    static let createLocalProfile = "Create a profile on this phone"
    static let orDivider = "or"
    static let brandName = "Crick Routes"

    static let guest = "Continue as a guest"
    static let guestNote = "As a guest everything works. You can create a profile later in Me."

    static func title(cloud: Bool) -> String { cloud ? signInTitle : handoffTitle }
    static func body(cloud: Bool) -> String { cloud ? signInBody : handoffBody }
    static func createProfileButton(cloud: Bool) -> String { cloud ? createLocalProfile : createProfile }

    static let skip = "Skip"
    static let next = "Next"
    static let close = "Close"
    static let done = "Done"
    static let replay = "Show the welcome pages"

    /// Every visible string, for the honesty test.
    static var all: [String] {
        [whatTitle, betaChip, promiseTitle, promiseSummary, promiseFooter, readPromise,
         handoffTitle, handoffBody, createProfile, signInTitle, signInBody, signInLocalNote,
         createLocalProfile, orDivider, brandName, guest, guestNote, skip, next]
            + features.flatMap { [$0.title, $0.body] }
            + zeros.map(\.spoken)
    }
}

/// The welcome pages show on the first launch only. Once someone has left them (Skip, or
/// reaching the hand-off page), later onboarding (after signing out, say) opens straight on the
/// hand-off. Stored in the app's settings, so a fresh install shows them again.
enum WelcomeGate {
    static let seenKey = "onboarding.welcomePagesSeen"

    static func shouldShowPages(mode: OnboardingFlow.Mode, seen: Bool) -> Bool {
        mode == .firstLaunch && !seen
    }

    static func shouldShowPages(mode: OnboardingFlow.Mode, in defaults: UserDefaults = DataLocation.defaults) -> Bool {
        #if DEBUG
        if AccountDebug.skipWelcome { return false }
        #endif
        return shouldShowPages(mode: mode, seen: defaults.bool(forKey: seenKey))
    }

    static func markSeen(in defaults: UserDefaults = DataLocation.defaults) {
        defaults.set(true, forKey: seenKey)
    }
}
