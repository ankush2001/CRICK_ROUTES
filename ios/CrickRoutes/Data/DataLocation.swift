import Foundation

/// Where the app keeps what it stores: its files, its settings (`UserDefaults`) and the Keychain
/// item that remembers who's signed in. Every store's *default* location comes from here, so
/// one switch moves all of them. Stores keep their `root:` initializers for tests.
///
/// A normal launch uses the real places, exactly as before: `Application Support/CrickRoutes`
/// (stores add `Scoring`, `Sessions`, `Videos`, `Sharing`, `Private`, `Accounts`, `Me`),
/// `UserDefaults.standard`, and the Keychain service `app.crickroutes.ios.auth`.
///
/// **Test sandbox** (DEBUG builds only): under `-uiTesting` (see `LaunchOptions`), and while the
/// app hosts the unit tests (`CrickRoutesTests`), a launch gets a fresh place of its own instead:
/// a new folder under `tmp/CrickRoutesSandbox/`, a separate `UserDefaults` suite and a separate
/// Keychain service, all emptied at launch. Tests share the simulator with the developer's own
/// data; the sandbox means they never read or change it. Release builds never sandbox.
enum DataLocation {
    /// One set of places.
    struct Place: Equatable {
        /// The app's folder. Stores add their own subfolder.
        var folder: URL
        /// `nil` = `UserDefaults.standard`.
        var defaultsSuite: String?
        /// The account identity's Keychain service (`KeychainIdentityVault`).
        var keychainService: String

        /// Where a normal launch keeps everything.
        static var real: Place {
            Place(folder: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("CrickRoutes", isDirectory: true),
                  defaultsSuite: nil,
                  keychainService: "app.crickroutes.ios.auth")
        }

        /// A test launch's places: its own folder, and a settings suite and Keychain service that
        /// are never the real ones.
        static func sandbox(launchID: String) -> Place {
            Place(folder: sandboxParent.appendingPathComponent(launchID, isDirectory: true),
                  defaultsSuite: "app.crickroutes.ios.sandbox",
                  keychainService: "app.crickroutes.ios.auth.sandbox")
        }

        /// Holds every sandbox launch's folder (in the app's `tmp/`).
        static var sandboxParent: URL {
            FileManager.default.temporaryDirectory.appendingPathComponent("CrickRoutesSandbox", isDirectory: true)
        }
    }

    /// This launch's places, decided once.
    static let current: Place = {
        #if DEBUG
        if isTestLaunch { return prepareSandbox() }
        #endif
        return .real
    }()

    /// Whether this launch uses the test sandbox. Always false in release builds.
    static var isSandboxed: Bool { current != .real }

    /// The app's folder: `Application Support/CrickRoutes`, or the sandbox folder.
    static var folder: URL {
        #if DEBUG
        if let testFolder { return testFolder }
        #endif
        return current.folder
    }

    /// The app's settings. Direct reads and writes go through this, and `@AppStorage` uses it
    /// via `.defaultAppStorage` at the app root.
    static var defaults: UserDefaults {
        #if DEBUG
        if let testDefaults { return testDefaults }
        #endif
        return launchDefaults
    }

    static var keychainService: String { current.keychainService }

    private static let launchDefaults: UserDefaults = current.defaultsSuite.flatMap(UserDefaults.init(suiteName:)) ?? .standard

    #if DEBUG
    /// `-uiTesting`, or Xcode launched the app to host unit tests.
    static var isTestLaunch: Bool { LaunchOptions.uiTesting || isHostingUnitTests }

    /// The unit tests run inside the app, so this process was started by the test runner.
    static var isHostingUnitTests: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["XCTestConfigurationFilePath"] != nil || env["XCTestBundlePath"] != nil
            || env["XCTestSessionIdentifier"] != nil
    }

    /// Empties the sandbox (earlier launches' folders, the settings suite and the Keychain item)
    /// and makes this launch's folder. With `-reuseSandbox` (the relaunch UI test, #17) it keeps
    /// the previous test launch's folder, settings and Keychain item instead, so a relaunch sees
    /// what the killed launch saved.
    private static func prepareSandbox() -> Place {
        let fm = FileManager.default
        if LaunchOptions.reuseSandbox, let previous = previousSandbox() {
            NSLog("[sandbox] Reusing the previous test launch's data in %@", previous.folder.path)
            return previous
        }
        let place = Place.sandbox(launchID: "launch-\(UUID().uuidString)")
        try? fm.removeItem(at: Place.sandboxParent)
        try? fm.createDirectory(at: place.folder, withIntermediateDirectories: true)
        if let suite = place.defaultsSuite {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        try? KeychainIdentityVault(service: place.keychainService).clear()
        NSLog("[sandbox] Test launch: data in %@, settings suite %@, Keychain service %@",
              place.folder.path, place.defaultsSuite ?? "standard", place.keychainService)
        return place
    }

    /// The newest earlier test launch's places (each fresh launch removes the others, so there's
    /// at most one), or nil if there's none.
    private static func previousSandbox() -> Place? {
        let fm = FileManager.default
        let folders = (try? fm.contentsOfDirectory(at: Place.sandboxParent, includingPropertiesForKeys: [.creationDateKey])) ?? []
        let newest = folders.filter { $0.lastPathComponent.hasPrefix("launch-") }.max { a, b in
            let da = (try? a.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            return da < db
        }
        return newest.map { Place.sandbox(launchID: $0.lastPathComponent) }
    }

    private static var testFolder: URL?
    private static var testDefaults: UserDefaults?

    /// Unit tests only: points every default location at `folder` and `defaults` while `body`
    /// runs, for code that builds its stores itself (e.g. `MeProfileStore()`). Synchronous on
    /// purpose: nothing else on the main actor can run in between and see it.
    static func withTestOverrides<T>(folder: URL, defaults: UserDefaults, _ body: () throws -> T) rethrows -> T {
        let saved = (testFolder, testDefaults)
        testFolder = folder
        testDefaults = defaults
        defer { (testFolder, testDefaults) = saved }
        return try body()
    }
    #endif
}
