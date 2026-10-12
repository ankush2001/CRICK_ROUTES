import Foundation
import Observation
import CRContract
import CRDomain
import CREngines
import CRPoseVision
import CRBallVision

/// Composition root. The only place that knows which concrete engine, uploader and
/// repository are used — swapping `MockAnalyticsEngine` for a real engine happens here.
@Observable
final class AppEnvironment {
    let engine: any AnalyticsEngine
    let sessions: any SessionRepository
    let store: LocalSessionStore
    let zones: ZoneClassifier
    let patterns: PatternEvaluator
    /// Teams, players and scored matches (streams C and D).
    let scoring: ScoringStore
    /// Accounts on this phone (stream I, docs/SOCIAL.md). V1 is `LocalAuthService`.
    let auth: any AuthService
    /// Bumped whenever the user's sessions change so lists reload.
    private(set) var sessionsVersion = 0
    var selectedTab: AppTab = AppTab(rawValue: LaunchOptions.tab ?? "") ?? .home
    /// A screen another tab asked the Matches tab to open (consumed by `MatchesHomeScreen`).
    var pendingMatchRoute: MatchRoute?
    /// A player another tab asked the Analyse tab to start a new analysis for (a `PlayerID` raw
    /// value, consumed by `NewAnalysisScreen`).
    var pendingAnalysisBatter: String?

    // MARK: Scoring collaboration (stream J)

    // `currentAccountID` (below, from stream I's auth service) drives match roles: nil = guest,
    // and then everyone on this phone can score (see `MatchConfig.canScore(accountID:)`).
    /// Roster players' mobile numbers, on this phone only (never in match JSON or QR codes).
    let contacts: PlayerContactStore
    /// Matches that are view only on this phone (received snapshots, handed-over matches).
    let matchAccess: MatchAccessStore
    /// Cloud sync and live following (stream M). `NoSyncService` unless cloud sign-in is on.
    let sync: any SyncService
    /// Camera Link phase 1: the import card and clips waiting for the Analyse tab.
    let cameraLink = CameraLinkCenter()

    init(engine: any AnalyticsEngine, sessions: any SessionRepository, store: LocalSessionStore,
         zones: ZoneClassifier, patterns: PatternEvaluator, scoring: ScoringStore,
         auth: (any AuthService)? = nil, contacts: PlayerContactStore? = nil, matchAccess: MatchAccessStore? = nil,
         sync: (any SyncService)? = nil) {
        self.engine = engine
        self.sessions = sessions
        self.store = store
        self.zones = zones
        self.patterns = patterns
        self.scoring = scoring
        self.auth = auth ?? LocalAuthService()
        self.contacts = contacts ?? PlayerContactStore()
        self.matchAccess = matchAccess ?? MatchAccessStore()
        self.sync = sync ?? NoSyncService()
    }

    /// The signed-in account's id (an `AccountID` raw value), or `nil` for a guest. Stamped on
    /// new sessions (`SessionRecord.accountID`) and new matches (`MatchConfig.ownerAccountID`).
    var currentAccountID: String? { auth.currentAccount?.id.rawValue }

    static func live() throws -> AppEnvironment {
        let zones = ZoneClassifier(
            pace: try BundledContract.decode(ZoneConfig.self, config: "zones.pace"),
            spin: try BundledContract.decode(ZoneConfig.self, config: "zones.spin"))
        let patterns = PatternEvaluator(
            config: try BundledContract.decode(PatternConfig.self, config: "patterns.v1"), zones: zones)
        let store = LocalSessionStore()
        let scoring = ScoringStore()
        // Local-only unless GoogleService-Info.plist is in the app (stream M, CloudSetup).
        let auth = CloudSetup.makeAuthService()
        let matchAccess = MatchAccessStore()
        return AppEnvironment(
            // Me › Settings picks the engine per analysis; simulated unless the user chose on-device.
            engine: SelectableAnalyticsEngine(
                simulated: MockAnalyticsEngine { try BundledContract.fixture($0) },
                // Pose for every clip; ball length too when filmed from behind the bowler at 120+ fps
                // with the both-ends calibration (docs/BALL_TRACKING.md). Runs after recording.
                onDevice: OnDeviceAnalyticsEngine(poseSource: VisionPoseSource(), ballSource: AVBallFrameSource(), zones: zones),
                useOnDevice: { await MainActor.run { AnalysisEngineChoice.current() == .onDevice } }),
            sessions: CombinedSessionRepository(local: store, demos: FixtureSessionRepository()),
            store: store,
            zones: zones,
            patterns: patterns,
            scoring: scoring,
            auth: auth,
            matchAccess: matchAccess,
            sync: SyncSetup.makeSyncService(auth: auth, scoring: scoring, matchAccess: matchAccess))
    }

    /// Uploader for a given attempt. `-simulateUploadFailure` makes the first attempt drop
    /// part-way so the retry path can be exercised.
    func uploader(attempt: Int) -> any VideoUploader {
        SimulatedVideoUploader(failAtFraction: LaunchOptions.simulateUploadFailure && attempt == 1 ? 0.45 : nil)
    }

    func sessionsDidChange() { sessionsVersion += 1 }

    /// Switches to the Matches tab and opens the scoring screen for `matchID`.
    func resumeScoring(_ matchID: String) {
        pendingMatchRoute = .scoring(matchID)
        selectedTab = .matches
    }

    /// Switches to the Analyse tab with `batterID` picked under "Who's batting?".
    func startAnalysis(batterID: String) {
        pendingAnalysisBatter = batterID
        selectedTab = .analyse
    }
}

/// Tabs per docs/SCORING.md §8.
enum AppTab: String, Hashable {
    case home, matches, analyse, teams, me
}
