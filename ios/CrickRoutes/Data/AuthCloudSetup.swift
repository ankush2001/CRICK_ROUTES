import Foundation
import os

/// Whether cloud sign-in is on in this build, and the one place that decides which
/// `AuthService` the app uses (docs/FIREBASE.md).
///
/// Firebase is optional. It switches on only when `GoogleService-Info.plist` is in the app
/// (the founder downloads it to `ios/CrickRoutes/`; it's gitignored and never committed) and
/// this isn't a test launch. Otherwise (CI, fresh clones, UI tests, `-uiTesting`, the unit-test
/// host) the app runs local-only on `LocalAuthService`, exactly as before, and never calls
/// Firebase.
enum CloudSetup {
    enum Status: Equatable {
        case configured(configFile: URL)
        case notConfigured(Reason)

        var isConfigured: Bool { if case .configured = self { true } else { false } }
    }

    enum Reason: Equatable {
        /// No `GoogleService-Info.plist` in the app.
        case noConfigFile
        /// The file is there but is missing keys (e.g. Google sign-in wasn't enabled before it
        /// was downloaded).
        case incompleteConfigFile(missing: [String])
        /// Tests never talk to the cloud, even on a Mac that has the file.
        case testLaunch

        /// For the "Cloud sign-in isn't set up yet" row.
        var explanation: String {
            switch self {
            case .noConfigFile, .testLaunch:
                "Google sign-in will appear here once Crick Routes is connected to its cloud service. Until then, accounts stay on this phone and everything works offline."
            case .incompleteConfigFile:
                "The cloud setup for this build is incomplete, so accounts stay on this phone for now. Everything works offline."
            }
        }
    }

    static let configFileName = "GoogleService-Info"

    /// Keys Firebase and Google sign-in need from the file.
    static let requiredKeys = ["GOOGLE_APP_ID", "API_KEY", "PROJECT_ID", "GCM_SENDER_ID", "BUNDLE_ID", "CLIENT_ID"]

    /// Phone-number sign-in (SMS code, with the reCAPTCHA fallback because the free Apple team
    /// has no push notifications). Off until the founder approves it: sending SMS may need the
    /// paid Blaze plan. DEBUG builds can try it with `-enablePhoneSignIn`.
    static var phoneSignInEnabled: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-enablePhoneSignIn") { return true }
        #endif
        return phoneSignInApproved
    }

    /// Flip to `true` only after the founder's yes (docs/DECISIONS.md) and after checking SMS
    /// pricing on the Firebase plan in use.
    static let phoneSignInApproved = false

    /// Decides once per launch.
    static let current: Status = status(bundle: .main, isTestLaunch: isTestLaunch)

    static func status(bundle: Bundle, isTestLaunch: Bool) -> Status {
        if isTestLaunch { return .notConfigured(.testLaunch) }
        guard let url = bundle.url(forResource: configFileName, withExtension: "plist") else {
            return .notConfigured(.noConfigFile)
        }
        return status(configFile: url)
    }

    /// Checks the file has what Firebase and Google sign-in need, without starting Firebase.
    static func status(configFile url: URL) -> Status {
        guard let data = try? Data(contentsOf: url),
              let dict = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else {
            return .notConfigured(.incompleteConfigFile(missing: requiredKeys))
        }
        let missing = requiredKeys.filter { (dict[$0] as? String)?.isEmpty ?? true }
        return missing.isEmpty ? .configured(configFile: url) : .notConfigured(.incompleteConfigFile(missing: missing))
    }

    private static var isTestLaunch: Bool {
        #if DEBUG
        DataLocation.isTestLaunch
        #else
        false
        #endif
    }

    /// The app's auth service: Firebase-backed when configured, local-only otherwise.
    @MainActor
    static func makeAuthService(status: Status = current) -> any AuthService {
        let local = LocalAuthService()
        guard case .configured(let file) = status, let backend = FirebaseCloudBackend.start(configFile: file) else {
            if case .notConfigured(let reason) = status {
                // The reason names missing plist keys at most: nothing personal.
                CloudLog.setup.notice("Cloud sign-in is off (\(String(describing: reason), privacy: .public)). Running local-only.")
            }
            return local
        }
        return FirebaseAuthService(local: local, backend: backend)
    }

    /// Hands URLs opened in the app (Google sign-in and reCAPTCHA redirects) to the SDK. Does
    /// nothing when cloud sign-in is off.
    @MainActor
    static func handleOpenURL(_ url: URL) {
        _ = urlHandler?(url)
    }

    @MainActor static var urlHandler: ((URL) -> Bool)?
}
