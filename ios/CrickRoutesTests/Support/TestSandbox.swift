import AVFoundation
import Foundation
import CRContract
import CRDomain
import CREngines
import CRScoring
@testable import CrickRoutes

/// A private place for one test: a temporary folder, a throwaway `UserDefaults` suite and an
/// in-memory Keychain stand-in. Stores are built with their `root:` initializers, so nothing
/// touches the real locations (or the host app's own sandbox). Always removed afterwards.
///
/// Use `withSandbox { sb in … }` (or the async variant) rather than creating one directly.
final class TestSandbox {
    let root: URL
    let vault = MemoryVault()

    /// One fixed suite, emptied for each test that uses it, so test runs don't leave a settings
    /// file per test in the app's container. Only synchronous tests (or synchronous parts of
    /// tests) use it, so two tests never hold it at once.
    static let suiteName = "app.crickroutes.ios.unittests"
    private(set) lazy var defaults: UserDefaults = {
        let defaults = UserDefaults(suiteName: Self.suiteName)!
        defaults.removePersistentDomain(forName: Self.suiteName)
        usedDefaults = true
        return defaults
    }()
    private var usedDefaults = false

    init() {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("CrickRoutesTests/\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func cleanUp() {
        if usedDefaults { defaults.removePersistentDomain(forName: Self.suiteName) }
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: Stores, rooted here (same layout as the app: see `DataLocation`)

    var scoringRoot: URL { root.appendingPathComponent("Scoring", isDirectory: true) }

    func scoringStore() -> ScoringStore { ScoringStore(root: scoringRoot) }
    func sessionStore() -> LocalSessionStore { LocalSessionStore(root: root) }
    func auth(vault: IdentityVault? = nil) -> LocalAuthService { LocalAuthService(root: root, vault: vault ?? self.vault) }
    func contacts() -> PlayerContactStore { PlayerContactStore(root: root.appendingPathComponent("Private", isDirectory: true)) }
    func matchAccess() -> MatchAccessStore { MatchAccessStore(root: root.appendingPathComponent("Sharing", isDirectory: true)) }
    func profiles(accountID: String?) -> MeProfileStore { MeProfileStore(root: root, accountID: accountID, defaults: defaults) }

    /// The app's composition root with every store in this sandbox and the simulated engine
    /// (fast stages). Pass stores to share them with the test.
    func environment(scoring: ScoringStore? = nil, store: LocalSessionStore? = nil, auth: (any AuthService)? = nil,
                     stageDelay: Duration = .milliseconds(5)) throws -> AppEnvironment {
        let store = store ?? sessionStore()
        return AppEnvironment(
            engine: MockAnalyticsEngine(stageDelay: stageDelay) { try BundledContract.fixture($0) },
            sessions: CombinedSessionRepository(local: store, demos: FixtureSessionRepository()),
            store: store,
            zones: try Contract.zones(),
            patterns: try Contract.patterns(),
            scoring: scoring ?? scoringStore(),
            auth: auth ?? self.auth(),
            contacts: contacts(),
            matchAccess: matchAccess())
    }

    /// Runs `body` with the app's *default* locations (`DataLocation.folder`, `.defaults`) pointed
    /// at this sandbox, for app code that builds stores itself (`MeProfileStore()` in
    /// `AccountActions` and `NewAnalysisFlow`). Synchronous, so no other test can see it.
    func withGlobals<T>(_ body: () throws -> T) rethrows -> T {
        try DataLocation.withTestOverrides(folder: root, defaults: defaults) {
            try body()
        }
    }

    func file(_ path: String) -> URL { root.appendingPathComponent(path) }
    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: file(path).path) }
}

/// Creates a sandbox for `body` and always removes it. Also restores the signed-in account id
/// the app keeps in a global (`AccountStorage.currentAccountID`), which auth services set.
func withSandbox<T>(_ body: (TestSandbox) throws -> T) rethrows -> T {
    let sandbox = TestSandbox()
    let signedIn = AccountStorage.currentAccountID
    defer {
        AccountStorage.currentAccountID = signedIn
        sandbox.cleanUp()
    }
    return try body(sandbox)
}

/// Async variant. Don't call `withGlobals` across an `await` in here.
func withSandbox<T>(_ body: (TestSandbox) async throws -> T) async rethrows -> T {
    let sandbox = TestSandbox()
    let signedIn = AccountStorage.currentAccountID
    defer {
        AccountStorage.currentAccountID = signedIn
        sandbox.cleanUp()
    }
    return try await body(sandbox)
}

// MARK: - Keychain stand-in

/// Holds the identity in memory, like the Keychain would. `failSaves` simulates the Keychain
/// refusing writes.
final class MemoryVault: IdentityVault {
    var identity: AccountIdentity?
    var failSaves = false
    private(set) var saves = 0

    struct Refused: Error {}

    func load() throws -> AccountIdentity? { identity }

    func save(_ identity: AccountIdentity) throws {
        if failSaves { throw Refused() }
        saves += 1
        self.identity = identity
    }

    func clear() throws { identity = nil }
}

// MARK: - Contract

/// The bundled contract, as the app loads it.
enum Contract {
    static func zones() throws -> ZoneClassifier {
        ZoneClassifier(pace: try BundledContract.decode(ZoneConfig.self, config: "zones.pace"),
                       spin: try BundledContract.decode(ZoneConfig.self, config: "zones.spin"))
    }

    static func patterns() throws -> PatternEvaluator {
        PatternEvaluator(config: try BundledContract.decode(PatternConfig.self, config: "patterns.v1"), zones: try zones())
    }

    static func result(_ fixture: String = "session-nets-pace-rhb") throws -> AnalysisResult {
        try AnalysisResult.decode(from: BundledContract.fixture(fixture))
    }

    /// A fixture with its JSON edited first (e.g. to make some readings uncertain).
    static func result(_ fixture: String = "session-nets-pace-rhb", modifying edit: (inout [String: Any]) -> Void) throws -> AnalysisResult {
        var json = try JSONSerialization.jsonObject(with: BundledContract.fixture(fixture)) as! [String: Any]
        edit(&json)
        return try AnalysisResult.decode(from: JSONSerialization.data(withJSONObject: json))
    }
}

extension Dictionary where Key == String, Value == Any {
    /// Reads or writes a value in nested dictionaries: `json[path: "ball", "pitch", "confidence"]`.
    subscript(path keys: String...) -> Any? {
        get { value(at: keys[...]) }
        set { set(newValue, at: keys[...]) }
    }

    private func value(at keys: ArraySlice<String>) -> Any? {
        guard let first = keys.first else { return nil }
        if keys.count == 1 { return self[first] }
        return (self[first] as? [String: Any])?.value(at: keys.dropFirst())
    }

    private mutating func set(_ value: Any?, at keys: ArraySlice<String>) {
        guard let first = keys.first else { return }
        if keys.count == 1 { self[first] = value; return }
        var child = self[first] as? [String: Any] ?? [:]
        child.set(value, at: keys.dropFirst())
        self[first] = child
    }
}

// MARK: - Matches

enum TestMatch {
    static let home: TeamID = "t_home"
    static let away: TeamID = "t_away"

    /// Home `h1…hN` v Away `a1…aN`, not started.
    static func make(id: String = "m_test", overs: Int = 2, players: Int = 5, date: Date = Date(timeIntervalSince1970: 1_790_000_000),
                     scorers: [String]? = nil) -> Match {
        let h = (1...players).map { PlayerID("h\($0)") }
        let a = (1...players).map { PlayerID("a\($0)") }
        let config = MatchConfig(id: id, teamA: home, teamB: away, oversPerInnings: overs, playersPerSide: players,
                                 date: date, ownerAccountID: scorers?.first, scorerAccountIDs: scorers)
        return Match(config: config,
                     teams: [ScoringTeam(id: home, name: "Home Club", shortName: "HOM", colorHex: "#F97316", playerIDs: h),
                             ScoringTeam(id: away, name: "Away Club", shortName: "AWY", colorHex: "#38BDF8", playerIDs: a)],
                     players: (h + a).map { ScoringPlayer(id: $0, name: "Player \($0.rawValue.uppercased())") })
    }

    /// Home batting, h1 on strike, h2 at the other end, a1 bowling.
    static func started(id: String = "m_test", overs: Int = 2, players: Int = 5, date: Date = Date(timeIntervalSince1970: 1_790_000_000),
                        scorers: [String]? = nil) throws -> Match {
        var m = make(id: id, overs: overs, players: players, date: date, scorers: scorers)
        try m.record(.toss(winner: home, decision: .bat))
        try m.record(.startInnings(batting: home, striker: "h1", nonStriker: "h2", bowler: "a1"))
        return m
    }

    /// A 1-over, 2-a-side match played to a result. Home make 6 (h1: 4, 2, four dots) off a1;
    /// then Away (a1 on strike, h1 bowling) either chase it with 6 and 1 (a1 7*) or make 0.
    static func finished(id: String, awayWins: Bool, date: Date = Date(timeIntervalSince1970: 1_790_000_000)) throws -> Match {
        var m = try started(id: id, overs: 1, players: 2, date: date)
        // Home: 6 legal balls, 4 + 2 = 6 runs.
        for ball in [BallEvent.four, .runs(2), .dot, .dot, .dot, .dot] { try m.record(.ball(ball)) }
        try m.record(.startInnings(batting: away, striker: "a1", nonStriker: "a2", bowler: "h1"))
        if awayWins {
            try m.record(.ball(.six))
            try m.record(.ball(.runs(1)))
        } else {
            for _ in 0..<6 { try m.record(.ball(.dot)) }
        }
        return m
    }
}

extension Match {
    /// JSON the way `ScoringStore` writes it, for comparing two copies.
    var storedJSON: Data {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return try! e.encode(self)
    }
}

// MARK: - Waiting

/// Polls `condition` on the main actor until it holds or `timeout` passes.
func waitUntil(timeout: Duration = .seconds(10), _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return condition()
}

// MARK: - Videos

/// Writes small real movies for the new-analysis flow (AVFoundation reads them like a picked video).
enum TestVideo {
    /// A silent H.264 movie, `seconds` long at `fps`, `size`×`size` pixels, of one flat colour.
    static func make(at url: URL, seconds: Double, fps: Int32 = 25, size: Int = 96) async throws {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size, AVVideoHeightKey: size,
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)

        var pixels: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, size, size, kCVPixelFormatType_32BGRA, nil, &pixels)
        guard let pixels else { throw CocoaError(.fileWriteUnknown) }
        CVPixelBufferLockBaseAddress(pixels, [])
        if let base = CVPixelBufferGetBaseAddress(pixels) {
            memset(base, 0x5A, CVPixelBufferGetDataSize(pixels))
        }
        CVPixelBufferUnlockBaseAddress(pixels, [])

        for frame in 0..<Int(seconds * Double(fps)) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
            guard adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: fps)) else {
                throw writer.error ?? CocoaError(.fileWriteUnknown)
            }
        }
        input.markAsFinished()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            writer.finishWriting { done.resume() }
        }
        guard writer.status == .completed else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }
}
