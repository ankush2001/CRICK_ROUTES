import Foundation
import Observation
import UIKit
import CRContract
import CRDomain
import CRScoring
import CREngines

/// Drives: setup → pick/record → preview → prepare → analysis → done. Nothing leaves the phone:
/// the "prepare" stage (`VideoUploader`, simulated in this build) only hands the stored file to
/// the engine, so the screens say "Preparing video", never "Uploading".
/// Owns no UI; every step's state lives here so screens stay simple.
@Observable
final class NewAnalysisFlow {
    enum Step: Int, CaseIterable, Comparable {
        case setup, source, preview, pipeline
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
        var title: String {
            switch self {
            case .setup: "Session"
            case .source: "Video"
            case .preview: "Check"
            case .pipeline: "Analyse"
            }
        }
    }

    struct ImportedVideo {
        var url: URL
        var metadata: VideoMetadata
        var report: VideoQualityReport
        var thumbnail: UIImage?
        /// Recorded in the app or picked from Photos (decides "Also save new recordings to Photos").
        var origin: VideoOrigin = .picked
    }

    /// The copy put in Photos when "Also save new recordings to Photos" is on (recorded videos only).
    enum PhotosCopy: Equatable {
        case none, saving, saved, failed(SaveToPhotosError)
    }

    enum UploadState: Equatable {
        case idle, running(UploadProgress), failed(UploadError), done
    }

    enum AnalysisState: Equatable {
        case idle, running(AnalysisProgress), failed(String), finished(AnalysisResult)
    }

    private(set) var step: Step = .setup
    var setup = SessionSetup(battingHand: SessionSetup.savedDefaultBattingHand())
    private(set) var video: ImportedVideo?
    private(set) var isImporting = false
    private(set) var importError: String?
    private(set) var upload: UploadState = .idle
    private(set) var analysis: AnalysisState = .idle
    private(set) var sessionId = SessionRecord.newID()
    /// The user picked (or cleared) the batter themselves, so the Me default stops applying.
    private(set) var batterChosen = false
    private(set) var photosCopy: PhotosCopy = .none
    /// "Before you record" (How to record). Optional ticks; never blocks recording or analysis.
    var checklist = RecordingChecklist()
    /// The tap-to-calibrate step's result for the current video (Pitch map goal only); nil until
    /// the user calibrates or skips. Cleared when the video changes.
    private(set) var calibration: CalibrationOutcome?
    /// Live mode's log for this video (what was shown after each ball, the calibration segments);
    /// nil for a video picked or recorded without live mode. Saved next to the session.
    private(set) var live: LiveSessionLog?
    /// Live balls against the full analysis, once it has finished (the full analysis wins).
    private(set) var reconciliation: LiveReconciliation?

    @ObservationIgnored private let env: AppEnvironment
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var uploadAttempts = 0
    @ObservationIgnored private var record: SessionRecord?
    @ObservationIgnored private let photoSaver: any PhotoLibrarySaving
    @ObservationIgnored private let defaults: UserDefaults

    init(env: AppEnvironment, photoSaver: (any PhotoLibrarySaving)? = nil, defaults: UserDefaults? = nil) {
        self.env = env
        self.photoSaver = photoSaver ?? PhotoSavers.shared
        self.defaults = defaults ?? DataLocation.defaults
        refreshBatter()
    }

    // MARK: Navigation

    func go(to step: Step) {
        guard step <= self.step || canAdvance(to: step) else { return }
        self.step = step
    }

    func back() {
        guard let previous = Step(rawValue: step.rawValue - 1), !isBusy else { return }
        step = previous
    }

    var isBusy: Bool {
        if case .running = upload { return true }
        if case .running = analysis { return true }
        return false
    }

    private func canAdvance(to step: Step) -> Bool {
        switch step {
        case .setup, .source: true
        case .preview: video != nil
        case .pipeline: video?.report.canAnalyse == true
        }
    }

    // MARK: Setup

    func addBowler(_ bowler: Bowler) { setup.bowlers.append(bowler) }
    func removeBowler(_ id: String) {
        guard setup.bowlers.count > 1 else { return }
        setup.bowlers.removeAll { $0.id == id }
    }

    // MARK: How to record

    /// The goal the user picked, while the camera position still matches it (Pitch map and Speed
    /// share the view behind the bowler).
    private var pickedGoal: RecordingGoal?

    /// The goal that matches the camera position, if any (behind the batter and "not sure" have none).
    var goal: RecordingGoal? {
        if let pickedGoal, pickedGoal.cameraPosition == setup.cameraPosition { return pickedGoal }
        return RecordingGoal(cameraPosition: setup.cameraPosition)
    }

    /// Picks a goal, which sets the camera position. Goals that aren't available yet are ignored.
    func chooseGoal(_ goal: RecordingGoal) {
        guard goal.isAvailable else { return }
        pickedGoal = goal
        setup.cameraPosition = goal.cameraPosition
    }

    /// Filmed from behind the bowler: the calibration step runs between the check and the analysis.
    var needsCalibration: Bool { setup.cameraPosition == .behindBowler }

    /// The calibration screen's model for the current video, keeping earlier taps.
    func makeCalibrationModel() -> CalibrationModel? {
        guard let video else { return nil }
        var taps = PitchTapSequence()
        if case .calibrated(let t, _, _) = calibration { taps = t }
        return CalibrationModel(videoURL: video.url, metadata: video.metadata, taps: taps)
    }

    /// The calibration step finished (calibrated or skipped): analyse with it.
    func finishCalibration(_ outcome: CalibrationOutcome) {
        calibration = outcome
        startPipeline()
    }

    /// What goes to the engine: the setup, plus the both-ends calibration when there is one, and
    /// live mode's calibration segments (each ball measured with the taps in force when it was bowled).
    func analysisContext(video: VideoMetadata) -> AnalysisContext {
        var context = setup.context(sessionId: sessionId, video: video)
        if needsCalibration { context.calibration = calibration?.contractCalibration(battingHand: setup.battingHand) }
        if needsCalibration, let segments = live?.segments, !segments.isEmpty {
            context.calibrationSegments = segments
            context.calibration = context.calibration ?? segments.first { $0.calibration != nil }?.calibration
        }
        return context
    }

    var zones: ZoneClassifier { env.zones }

    // MARK: Live mode

    /// Live mode stopped recording: take its video, its taps (calibrated before recording, so no
    /// calibration step) and its log, and analyse straight away. The full analysis is authoritative.
    func finishLive(_ outcome: LiveSessionOutcome) async {
        await importVideo(at: outcome.videoURL, origin: .recorded)
        guard video != nil else { return }
        adoptLive(outcome)
        startPipeline()
    }

    /// Keeps live mode's state for the current video (split out for tests).
    func adoptLive(_ outcome: LiveSessionOutcome) {
        live = outcome.log
        reconciliation = nil
        calibration = outcome.calibration ?? .skipped
    }

    /// After the full analysis: compare it with what was shown live and keep the log with the session.
    private func reconcileLive(with result: AnalysisResult) {
        guard var log = live else { return }
        log.sessionId = sessionId
        // Only a measured result can confirm or update a live ball (simulated deliveries are examples).
        if !result.engine.isSimulated {
            let r = LiveReconciliation.make(live: log.results, post: result, zones: env.zones)
            reconciliation = r
            log.reconciled = r.rows.map { .init(liveNumber: $0.live.number, deliveryId: $0.deliveryId, updated: $0.isUpdated,
                                                text: LiveReconciliation.text($0)) }
        }
        live = log
        try? LiveResultStore(folder: env.store.liveFolder).save(log, sessionId: sessionId)
    }

    /// Which engine new analyses use, so the screens can label simulated work as simulated.
    var engineChoice: AnalysisEngineChoice { AnalysisEngineChoice.current(in: defaults) }

    // MARK: Batter

    /// Keeps "Who's batting?" valid: drops a player who was removed from the roster, and until
    /// the user chooses, follows the Me profile's "This is me" player (else not set).
    func refreshBatter() {
        if let id = setup.batterID, env.scoring.player(PlayerID(id)) == nil { setup.batterID = nil }
        guard !batterChosen else { return }
        let me = MeProfileStore().profile?.linkedPlayerID?.rawValue
        setup.batterID = SessionLinks.defaultBatter(meLinkedPlayerID: me,
                                                    roster: Set(env.scoring.players.map(\.id.rawValue)))
    }

    /// The user's choice under "Who's batting?". `nil` means not set, which never blocks analysis.
    /// A player with a known batting hand also sets the hand, since that decides off and leg side.
    func chooseBatter(_ id: String?) {
        batterChosen = true
        setup.batterID = id
        if let id, let hand = env.scoring.player(PlayerID(id))?.battingHand, hand != .unknown {
            setup.battingHand = hand
        }
    }

    /// Opens the setup step for a new analysis of `batterID` (from a player profile). Ignored
    /// while an upload or analysis is running so it can't interrupt one.
    func startNewAnalysis(batterID: String) {
        guard !isBusy else { return }
        if step == .pipeline { startOver() }
        chooseBatter(batterID)
        step = .setup
    }

    // MARK: Video

    /// Takes ownership of a temp file from the picker or camera and inspects it.
    func importVideo(at url: URL, origin: VideoOrigin = .picked) async {
        isImporting = true
        importError = nil
        defer { isImporting = false }
        do {
            let metadata = try await VideoInspector.metadata(for: url)
            let thumbnail = await VideoInspector.thumbnail(for: url, at: min(2, metadata.durationSeconds / 2))
            if let old = video?.url, old != url { try? FileManager.default.removeItem(at: old) }
            calibration = nil
            live = nil
            reconciliation = nil
            video = ImportedVideo(url: url, metadata: metadata, report: VideoQualityChecker.check(metadata), thumbnail: thumbnail, origin: origin)
            step = .preview
        } catch {
            importError = "We couldn't read that video. It may be damaged or in a format we don't support. Try another video, or record one with Capture Coach."
        }
    }

    /// The photo library couldn't hand over the picked video.
    func reportPickerFailure() {
        importError = "Photos couldn't hand over that video. If it's stored in iCloud, check you're online so it can download, then pick it again."
    }

    func discardVideo() {
        if let url = video?.url { try? FileManager.default.removeItem(at: url) }
        video = nil
        calibration = nil
        live = nil
        reconciliation = nil
        step = .source
    }

    // MARK: Pipeline

    func startPipeline() {
        guard let video, video.report.canAnalyse, !isBusy else { return }
        step = .pipeline
        work = Task { await runPipeline(video) }
    }

    func retry() {
        guard !isBusy, let video else { return }
        if case .done = upload { analysis = .idle } else { upload = .idle; analysis = .idle }
        work = Task { await runPipeline(video) }
    }

    func cancel() {
        work?.cancel()
        work = nil
        if case .running = upload { upload = .idle }
        if case .running = analysis { analysis = .idle }
    }

    private func runPipeline(_ video: ImportedVideo) async {
        do {
            // 1. Move the file into the private store once, then prepare it for the engine.
            if record == nil {
                let fileName = try env.store.adoptVideo(at: video.url, sessionId: sessionId)
                let rec = SessionRecord(id: sessionId, createdAt: .now, setup: setup, video: video.metadata,
                                        videoFileName: fileName, stage: .uploading, result: nil,
                                        accountID: env.currentAccountID)
                try env.store.save(rec)
                record = rec
                self.video?.url = env.store.videoURL(for: rec)
                env.sessionsDidChange()
                copyToPhotosIfAsked(env.store.videoURL(for: rec), origin: video.origin)
            }
            guard var rec = record else { return }
            let fileURL = env.store.videoURL(for: rec)

            if upload != .done {
                uploadAttempts += 1
                for try await p in env.uploader(attempt: uploadAttempts).upload(fileURL: fileURL, sessionId: sessionId) {
                    upload = p.phase == .done ? .done : .running(p)
                }
            }
            try Task.checkCancellation()

            // 2. Analyse.
            rec.stage = .analysing
            try env.store.save(rec)
            let engine = env.engine
            let job = try await engine.submit(videoURL: fileURL, context: analysisContext(video: video.metadata))
            analysis = .running(AnalysisProgress(status: .queued, fraction: 0))
            for try await p in engine.progress(of: job) {
                analysis = .running(p)
            }
            let result = try await engine.result(of: job)
            rec.stage = result.status == .failed ? .failed : .done
            rec.result = result
            try env.store.save(rec)
            record = rec
            analysis = .finished(result)
            reconcileLive(with: result)
            env.sessionsDidChange()
        } catch is CancellationError {
            // User cancelled; states already reset in cancel().
        } catch let error as UploadError {
            upload = .failed(error)
        } catch {
            if case .done = upload {
                analysis = .failed("Analysis stopped unexpectedly. Your video is saved — try again.")
            } else {
                upload = .failed(.rejected(reason: "Your video couldn't be prepared for analysis. It's still saved on this phone. Retry, or start over if it keeps happening."))
            }
        }
    }

    /// With "Also save new recordings to Photos" on, puts a copy of a recorded video in Photos
    /// while it's prepared. The app's copy stays; a failure never stops the analysis.
    private func copyToPhotosIfAsked(_ storedURL: URL, origin: VideoOrigin) {
        guard KeepVideosSettings.shouldAutoSave(origin: origin, settingOn: KeepVideosSettings.autoSaveRecordings(in: defaults)) else { return }
        photosCopy = .saving
        let saver = photoSaver
        Task {
            do throws(SaveToPhotosError) {
                try await SaveToPhotos(saver: saver).save(videoAt: storedURL)
                photosCopy = .saved
            } catch {
                photosCopy = .failed(error)
            }
        }
    }

    /// Resets for another analysis (keeps the setup, which is usually the same next time).
    func startOver() {
        cancel()
        photosCopy = .none
        video = nil
        calibration = nil
        live = nil
        reconciliation = nil
        upload = .idle
        analysis = .idle
        record = nil
        uploadAttempts = 0
        sessionId = SessionRecord.newID()
        step = .source
    }
}

extension SessionSetup {
    /// The batting hand new analyses start with: the one picked in Me › Settings (stored in the
    /// app's settings), right-handed until one is picked.
    static func savedDefaultBattingHand(in defaults: UserDefaults = DataLocation.defaults) -> BattingHand {
        defaultBattingHand(stored: defaults.string(forKey: defaultBattingHandKey))
    }
}
