#if DEBUG
import Foundation
import CRContract
import CRDomain

/// Debug-only launch flags for accounts, e.g. `-resetAccounts -showOnboarding`.
///
/// - `-resetAccounts`: forgets every account on this phone (Keychain identity and account
///   profiles) before launch, so the app starts as on first launch. Sessions, videos, teams,
///   matches and the guest Me profile are not touched.
/// - `-showOnboarding`: shows onboarding even when it was finished before.
/// - `-onboardingStep welcome|profile|link`: the step onboarding opens on.
/// - `-skipWelcome`: leaves out the first-launch welcome pages, so onboarding opens on the
///   hand-off ("Create your profile" / "Continue as a guest"). UI tests pass it unless they test
///   the pages themselves.
/// - `-welcomePage what|promise|handoff`: the welcome page to open on (screenshots).
/// - `-onboardingName "Sam Carter"`: prefills the name on "Create your profile".
/// - `-seedAccounts`: adds two example accounts (Sam Carter, Ria Patel) if there are none and
///   signs into the first. `-seedGuest`: signs out after seeding.
/// - `-openAccount`: opens Me › Account (with `-tab me`).
enum AccountDebug {
    private static var args: [String] { ProcessInfo.processInfo.arguments }

    private static func value(_ name: String) -> String? {
        guard let i = args.firstIndex(of: name), i + 1 < args.count, !args[i + 1].hasPrefix("-") else { return nil }
        return args[i + 1]
    }

    static var resetAtLaunch: Bool { args.contains("-resetAccounts") }
    static var forceOnboarding: Bool { args.contains("-showOnboarding") }
    static var onboardingStep: OnboardingFlow.Step? { value("-onboardingStep").flatMap(OnboardingFlow.Step.init(rawValue:)) }
    static var onboardingName: String? { value("-onboardingName") }
    static var skipWelcome: Bool { args.contains("-skipWelcome") }
    static var welcomePage: WelcomePage? { value("-welcomePage").flatMap(WelcomePage.init(rawValue:)) }
    static var openAccount: Bool { args.contains("-openAccount") }

    static func seedIfAsked(_ auth: LocalAuthService) {
        guard args.contains("-seedAccounts") else { return }
        if auth.accounts.isEmpty {
            let sam = Account(displayName: "Sam Carter", email: "sam@example.com")
            let ria = Account(displayName: "Ria Patel")
            _ = try? auth.createAccount(ria, legacyProfileExists: false)
            _ = try? auth.createAccount(sam, legacyProfileExists: false)
            for (account, hand) in [(sam, BattingHand.right), (ria, .left)] {
                let store = MeProfileStore(accountID: account.id.rawValue)
                if store.profile == nil {
                    store.save(MeProfile(name: account.displayName, battingHand: hand, level: .club, format: .t20, role: .batter))
                }
            }
            try? auth.signIn(sam.id)
        }
        if args.contains("-seedGuest") { auth.signOut() }
    }
}
#endif
