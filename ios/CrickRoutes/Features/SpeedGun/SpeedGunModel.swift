import Foundation
import Observation
import CRContract
import CRDomain
import CRScoring
import CREngines

/// Speed gun mode in live mode: the voice settings the setup card picks.
struct SpeedGunOptions: Equatable {
    var voiceStyle: SpeedGunVoice.Style
}

extension LiveVoice {
    /// The speed gun's voice: on by default (in this mode only), its own setting, "about" and the
    /// range or just "about", a miss said with its reason, and once at the start that speeds are beta.
    static func speedGun(_ options: SpeedGunOptions) -> LiveVoice {
        LiveVoice(key: SpeedGunModel.voiceKey, onByDefault: true, intro: SpeedGunVoice.intro,
                  words: { SpeedGunVoice.callout($0, style: options.voiceStyle) })
    }
}

/// One speed gun spell (Cycle 3 #5, docs/LIVE_SPEED.md §10): the setup card's choices, live mode
/// with the speed goal (behind the bowler), then the full analysis and the spell summary, saved
/// with the session. Drives its own `NewAnalysisFlow`, so the session, video and live log are kept
/// exactly as any live mode session.
@Observable
final class SpeedGunModel {
    enum Stage: Equatable { case setup, live, summary }

    private(set) var stage: Stage = .setup
    let flow: NewAnalysisFlow
    /// The roster player bowling (a `PlayerID` raw string); nil: not set.
    var bowlerID: String?
    var bowlerType: BowlerType = .pace
    var ballType: BallType? {
        get { flow.setup.ballType }
        set { flow.setup.ballType = newValue }
    }
    var voiceOn: Bool {
        didSet { defaults.set(voiceOn, forKey: Self.voiceKey) }
    }
    var voiceStyle: SpeedGunVoice.Style {
        didSet { defaults.set(voiceStyle.rawValue, forKey: Self.voiceStyleKey) }
    }
    /// What live mode showed, kept for the summary while the full analysis runs.
    private(set) var liveResults: [LiveBallResult] = []
    private(set) var liveSkipped = 0
    private(set) var recordedAt = Date.now
    private(set) var savedSpell: SpeedGunSpell?
    private(set) var saveError: String?

    @ObservationIgnored private let env: AppEnvironment
    @ObservationIgnored private let defaults: UserDefaults

    static let voiceKey = "speedGun.voice"
    static let voiceStyleKey = "speedGun.voiceStyle"

    /// - Parameter bowlerID: the player whose profile opened it; else the Me profile's player, if any.
    init(env: AppEnvironment, bowlerID: String? = nil, meID: String? = MeProfileStore().profile?.linkedPlayerID?.rawValue,
         defaults: UserDefaults = DataLocation.defaults) {
        self.env = env
        self.defaults = defaults
        flow = NewAnalysisFlow(env: env, defaults: defaults)
        voiceOn = defaults.object(forKey: Self.voiceKey) as? Bool ?? true
        voiceStyle = defaults.string(forKey: Self.voiceStyleKey).flatMap(SpeedGunVoice.Style.init(rawValue:)) ?? .full
        // The speed goal: behind the bowler. Nobody is "batting" in a speed gun spell.
        flow.setup.cameraPosition = .behindBowler
        flow.setup.onTripod = true
        flow.setup.mode = .nets
        flow.chooseBatter(nil)
        let roster = Set(env.scoring.players.map(\.id.rawValue))
        self.bowlerID = [bowlerID, meID].compactMap { $0 }.first { roster.contains($0) }
        if let p = bowler, p.bowlingStyle == .spin { bowlerType = .spin }
    }

    var bowler: ScoringPlayer? { bowlerID.flatMap { env.scoring.player(PlayerID($0)) } }
    var bowlerName: String? { bowler?.name }
    var options: SpeedGunOptions { SpeedGunOptions(voiceStyle: voiceStyle) }
    var zones: ZoneClassifier { env.zones }

    // MARK: Stages

    /// The setup card is done: one bowler (so every ball is theirs), then the camera.
    func start() {
        flow.setup.bowlers = [Bowler(id: "bwl_1", name: bowlerName, type: bowlerType)]
        stage = .live
    }

    /// Live mode closed without recording: back to the setup card.
    func cancelLive() { stage = .setup }

    /// Recording stopped: show the spell at once (live values), and run the full analysis.
    func finishLive(_ outcome: LiveSessionOutcome) async {
        adoptLive(outcome)
        await flow.finishLive(outcome)
    }

    /// Keeps the live values for the summary (split out for tests).
    func adoptLive(_ outcome: LiveSessionOutcome) {
        liveResults = outcome.log.results
        liveSkipped = outcome.log.skips.count
        recordedAt = outcome.log.recordedAt
        savedSpell = nil
        stage = .summary
    }

    // MARK: The spell

    /// The full analysis's result, once it has finished.
    var finishedResult: AnalysisResult? {
        if case .finished(let r) = flow.analysis { return r }
        return nil
    }

    var isChecking: Bool { flow.isBusy || (stage == .summary && finishedResult == nil && failure == nil) }

    var failure: String? {
        if case .failed(let m) = flow.analysis { return m }
        if case .failed = flow.upload {
            return "The video couldn't be prepared for the full analysis. It's still saved on this phone: retry."
        }
        return flow.importError
    }

    /// The spell as it stands: checked by the full analysis once it has finished (and measured
    /// something), live values until then.
    var spell: SpeedGunSpell {
        if let r = finishedResult,
           let s = SpeedGunSpell.reconciled(live: liveResults, skipped: liveSkipped, post: r, zones: env.zones, recordedAt: recordedAt,
                                            bowlerName: bowlerName, bowlerPlayerID: bowlerID, ballType: flow.setup.ballType) {
            return s
        }
        return SpeedGunSpell.live(liveResults, skipped: liveSkipped, recordedAt: recordedAt, bowlerName: bowlerName,
                                  bowlerPlayerID: bowlerID, ballType: flow.setup.ballType)
    }

    /// The full analysis ran with the simulated engine, which can't check live values.
    var checkedBySimulation: Bool { finishedResult?.engine.isSimulated == true }

    /// Saving waits for the full analysis: the spell kept is the checked one.
    var canSave: Bool { finishedResult != nil && savedSpell == nil }

    /// Saves the spell into the session's live log, next to the video and the full analysis
    /// (deleted with them). It's the bowler's session: their name is on it, and their player link.
    func save() {
        guard canSave else { return }
        let store = LiveResultStore(folder: env.store.liveFolder)
        var log = store.load(sessionId: flow.sessionId)
            ?? LiveSessionLog(recordedAt: recordedAt, ballType: flow.setup.ballType)
        var s = spell
        s.savedAt = Date(timeIntervalSince1970: Date.now.timeIntervalSince1970.rounded(.down))  // as the log stores it
        log.sessionId = flow.sessionId
        log.speedGun = s
        do {
            try store.save(log, sessionId: flow.sessionId)
            savedSpell = s
            saveError = nil
        } catch {
            saveError = "The spell couldn't be saved. The video and full analysis are still in History."
        }
    }

    // MARK: Saved spells

    /// Spells saved for a player, newest first (read from the live logs on this phone).
    static func savedSpells(for playerID: String, in folder: URL) -> [SpeedGunSpell] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let store = LiveResultStore(folder: folder)
        return files.filter { $0.pathExtension == "json" }
            .compactMap { store.load(sessionId: $0.deletingPathExtension().lastPathComponent)?.speedGun }
            .filter { $0.bowlerPlayerID == playerID && $0.savedAt != nil }
            .sorted { $0.recordedAt > $1.recordedAt }
    }
}
