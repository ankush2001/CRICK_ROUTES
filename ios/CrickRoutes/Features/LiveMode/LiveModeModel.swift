import Foundation
import Observation
import UIKit
import CRContract
import CRDomain
import CREngines

/// Live mode's state (docs/LIVE_SPEED.md): the calibration made on a still from the camera before
/// (or during) recording, the calibration segments when the phone moves, the per-ball results from
/// `LiveBallPipeline`, the heat policy, and the voice. Owns no camera, so tests drive it with fake
/// motion, fake heat and events.
@Observable
final class LiveModeModel {
    /// The calibration in force.
    struct ActiveCalibration {
        var taps: PitchTapSequence
        var width: Int
        var height: Int
        var fitted: PitchCalibration
        /// The phone's gravity (camera axes) went into the fit (it agreed with the taps).
        var usedGravity: Bool
        var heightM: Double { fitted.camera.heightM }
    }

    let setup: SessionSetup
    let zones: ZoneClassifier?
    private(set) var calibration: ActiveCalibration?
    /// The motion sensor and the taps disagreed, so the tilt wasn't used (shown once after calibrating).
    private(set) var gravityRejected = false
    private(set) var results: [LiveBallResult] = []
    /// The newest result, for the big card.
    private(set) var latest: LiveBallResult?
    /// A short line about a delivery live mode didn't measure.
    private(set) var notice: String?
    private(set) var phoneMoved = false
    private(set) var thermal: LiveThermalLevel = .nominal
    private(set) var isRecording = false
    private(set) var segments: [CalibrationSegment] = []
    /// Deliveries live analysis skipped this recording (warm phone, fell behind); the speed gun counts them.
    private(set) var skippedCount = 0
    /// Speak each ball ("Ball 4, about 112"); off by default (on in speed gun mode), remembered.
    var voiceOn: Bool {
        didSet { defaults.set(voiceOn, forKey: voice.key) }
    }
    /// The orientation a recording made now would be upright in (from gravity; portrait until known).
    private(set) var orientation: UprightOrientation = .right

    @ObservationIgnored private(set) var pipeline: LiveBallPipeline?
    @ObservationIgnored private var events: LiveEventBox?
    @ObservationIgnored private var log: LiveSessionLog
    @ObservationIgnored private var moved = PhoneMovedDetector()
    @ObservationIgnored private let motion: any MotionSource
    @ObservationIgnored private let speaker: any LiveSpeaking
    @ObservationIgnored let voice: LiveVoice
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var lastGravity: (x: Double, y: Double, z: Double)?
    @ObservationIgnored private var snapshotGravity: (x: Double, y: Double, z: Double)?
    @ObservationIgnored private var snapshotOrientation: UprightOrientation = .right
    /// Seconds into the recording now (the capture controller's clock); nil before recording.
    @ObservationIgnored var recordingTime: () -> Double? = { nil }

    static let voiceKey = "live.voice"

    init(setup: SessionSetup, zones: ZoneClassifier?, voice: LiveVoice = .standard, motion: any MotionSource = DeviceMotionSource(),
         speaker: any LiveSpeaking = SystemLiveSpeaker(), defaults: UserDefaults = DataLocation.defaults) {
        self.setup = setup
        self.zones = zones
        self.voice = voice
        self.motion = motion
        self.speaker = speaker
        self.defaults = defaults
        voiceOn = defaults.object(forKey: voice.key) as? Bool ?? voice.onByDefault
        log = LiveSessionLog(recordedAt: .now, ballType: setup.ballType)
    }

    func start() { motion.start { [weak self] in self?.ingest($0) } }
    func stop() { motion.stop() }

    // MARK: What the screen shows

    var isCalibrated: Bool { calibration != nil && !phoneMoved }
    var summary: LiveBallSummary { LiveBallSummary(results) }
    var analysisMode: LiveAnalysisMode { LiveThermalPolicy.mode(for: thermal) }
    var heatChip: LiveThermalPolicy.Chip? { LiveThermalPolicy.chip(for: thermal) }
    var animates: Bool { LiveThermalPolicy.animates(thermal) && !UIAccessibility.isReduceMotionEnabled }

    /// The one line under the top bar: the most important thing to do now.
    var guidance: String? {
        if phoneMoved { return LiveCopy.moved }
        guard let c = calibration else { return isRecording ? LiveCopy.recordingUncalibrated : LiveCopy.calibrateFirst }
        if c.fitted.shouldRaiseThePhone && !isRecording { return LiveCopy.raiseThePhone(heightM: c.heightM) }
        if !isRecording { return LiveCopy.dontMove }
        return nil
    }

    // MARK: Motion

    func ingest(_ s: MotionSample) {
        lastGravity = s.gravity
        if !isRecording { orientation = UprightOrientation(gravityX: s.gravity.x, y: s.gravity.y) }
        guard calibration != nil, !phoneMoved else { return }
        let reading = MotionReading(gravity: s.gravity, rotationRate: s.rotationRate, time: s.time)
        if moved.add(reading) { phoneDidMove() }
    }

    /// The tripod was knocked or turned: live results pause until the player recalibrates, and the
    /// analysis after recording leaves this stretch out (a segment with no calibration).
    func phoneDidMove() {
        guard !phoneMoved else { return }
        phoneMoved = true
        if isRecording {
            segments.append(CalibrationSegment(start: recordingTime() ?? 0, calibration: nil))
            log.cameraHeightsM.append(nil)
            log.gravityUsed.append(false)
            pipeline?.setCalibration(nil)
        }
    }

    // MARK: Calibration

    /// The calibration screen on a still from the camera (`width` × `height`, upright as recorded).
    func calibrationModel(snapshot: UIImage, width: Int, height: Int) -> CalibrationModel {
        snapshotGravity = lastGravity
        snapshotOrientation = orientation
        var taps = PitchTapSequence()
        if let c = calibration, c.width == width, c.height == height { taps = c.taps }
        return CalibrationModel(width: width, height: height, duration: 0, taps: taps, frameSource: { _ in snapshot })
    }

    /// The taps are in: fit with the phone's tilt (when it agrees), start a calibration segment and
    /// watch for the phone moving from here. A skip changes nothing.
    @discardableResult
    func finishCalibration(_ outcome: CalibrationOutcome?) -> Bool {
        guard case .calibrated(let taps, let w, let h)? = outcome, let pitchTaps = taps.pitchTaps(width: w, height: h) else { return false }
        let g = snapshotGravity ?? lastGravity
        let cameraGravity = g.map { snapshotOrientation.cameraGravity(deviceX: $0.x, y: $0.y, z: $0.z) }
        guard let fitted = try? PitchCalibration.fit(pitchTaps, width: w, height: h, checkedGravity: cameraGravity) else { return false }
        calibration = ActiveCalibration(taps: taps, width: w, height: h, fitted: fitted, usedGravity: fitted.usedGravity)
        gravityRejected = cameraGravity != nil && !fitted.usedGravity
        let segment = CalibrationSegment(start: isRecording ? (recordingTime() ?? 0) : 0,
                                         calibration: taps.contractCalibration(battingHand: setup.battingHand, fitted: fitted),
                                         gravity: fitted.usedGravity ? cameraGravity : nil)
        if isRecording {
            segments.append(segment)
            log.cameraHeightsM.append(fitted.camera.heightM)
            log.gravityUsed.append(fitted.usedGravity)
        } else {
            // Before recording, the latest taps replace earlier ones.
            segments = [segment]
            log.cameraHeightsM = [fitted.camera.heightM]
            log.gravityUsed = [fitted.usedGravity]
        }
        if let g { moved.reset(reference: g) }
        phoneMoved = false
        pipeline?.setCalibration(LiveCalibration(fitted, segment: segments.count - 1))
        return true
    }

    /// The first calibration, as the analysis flow's calibration step result.
    var firstCalibrationOutcome: CalibrationOutcome? {
        guard let first = log.firstTaps else { return nil }
        return .calibrated(first.taps, width: first.width, height: first.height)
    }

    // MARK: Recording

    /// Recording started at `fps` (the camera's real rate): the pipeline that measures each ball.
    /// `clock` is the recording's clock (seconds), callable from any thread.
    func recordingStarted(fps: Double, format: String?, clock: @escaping @Sendable () -> Double) -> LiveBallPipeline {
        isRecording = true
        results = []
        latest = nil
        notice = nil
        skippedCount = 0
        log = LiveSessionLog(recordedAt: .now, formatDescription: format, fps: fps, ballType: setup.ballType,
                             segments: [], cameraHeightsM: log.cameraHeightsM, gravityUsed: log.gravityUsed)
        if let c = calibration { log.firstTaps = .init(taps: c.taps, width: c.width, height: c.height) }
        if phoneMoved || calibration == nil {
            // Recording without a usable calibration: the stretch until one is made has none.
            segments = [CalibrationSegment(start: 0, calibration: nil)]
            log.cameraHeightsM = [nil]
            log.gravityUsed = [false]
        }
        let bowlerType = setup.bowlers.count == 1 ? setup.bowlers[0].type : nil
        let box = LiveEventBox()
        events = box
        let p = LiveBallPipeline(
            settings: .init(fps: fps, timeScale: 1, ballType: setup.ballType, bowlerType: bowlerType, zones: zones),
            clock: clock,
            handler: { [weak self] event in
                box.add(event)
                Task { @MainActor in self?.handle(event) }
            })
        pipeline = p
        p.setMode(analysisMode)
        if let c = calibration, !phoneMoved { p.setCalibration(LiveCalibration(c.fitted, segment: 0)) }
        // Said once, before the first ball (speed gun: speeds are beta estimates).
        if let intro = voice.intro, voiceOn, !UIAccessibility.isVoiceOverRunning { speaker.say(intro) }
        return p
    }

    /// One event from the pipeline (on the main actor).
    func handle(_ event: LiveDeliveryDetector.Event) {
        switch event {
        case .ball(let r):
            results.append(r)
            latest = r
            notice = nil
            announce(r)
        case .skipped(let s):
            log.skips.append(s)
            skippedCount += 1
            notice = LiveBallText.skipped(s)
        case .armed, .closed:
            break
        }
    }

    private func announce(_ r: LiveBallResult) {
        if UIAccessibility.isVoiceOverRunning {
            // VoiceOver users hear the full card, whether or not the voice is on.
            speaker.announce(LiveBallText.accessibility(r))
        } else if voiceOn {
            speaker.say(voice.words(r))
        }
    }

    // MARK: Heat

    func updateThermal(_ level: LiveThermalLevel) {
        thermal = level
        log.hottest = max(log.hottest, level)
        pipeline?.setMode(LiveThermalPolicy.mode(for: level))
    }

    // MARK: Stop

    /// Recording stopped: everything the analysis flow needs, and the live log to keep.
    func recordingStopped(videoURL: URL, framesRecorded: Int, framesDropped: Int) -> LiveSessionOutcome {
        isRecording = false
        pipeline?.waitUntilIdle()
        // Every ball the pipeline found, including one whose card hadn't reached the screen yet.
        if let box = events { results = box.balls }
        events = nil
        log.results = results
        log.segments = segments
        log.framesRecorded = framesRecorded
        log.framesDroppedByCamera = framesDropped
        log.windowsDropped = pipeline?.stats.windowsDropped ?? 0
        log.framesAnalysed = pipeline?.stats.framesAnalysed ?? 0
        pipeline = nil
        let firstCalibrated = segments.first { $0.calibration != nil }
        return LiveSessionOutcome(videoURL: videoURL, log: log,
                                  calibration: firstCalibrated == nil ? nil : firstCalibrationOutcome)
    }
}

/// How live mode speaks: where the on/off setting is kept, whether it starts on, what it says
/// once when recording starts and after each ball. Speed gun mode has its own (`LiveVoice.speedGun`).
struct LiveVoice {
    var key: String
    var onByDefault: Bool
    var intro: String?
    var words: (LiveBallResult) -> String

    static let standard = LiveVoice(key: LiveModeModel.voiceKey, onByDefault: false, intro: nil, words: LiveBallText.callout)
}

/// The pipeline's balls as they come (its queue), so stopping never loses the last one.
nonisolated final class LiveEventBox: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [LiveBallResult] = []
    nonisolated func add(_ e: LiveDeliveryDetector.Event) {
        if case .ball(let r) = e { lock.withLock { items.append(r) } }
    }
    nonisolated var balls: [LiveBallResult] { lock.withLock { items } }
}

/// What live mode hands the analysis flow when recording stops.
struct LiveSessionOutcome {
    var videoURL: URL
    var log: LiveSessionLog
    /// The first calibration's taps (the analysis's `input.calibration`); nil when never calibrated.
    var calibration: CalibrationOutcome?
}

/// Kept next to the session for evaluation (docs/LIVE_SPEED.md §5): what was shown live, the
/// calibration segments, and, once the full analysis is done, how they compared. Numbers only.
struct LiveSessionLog: Codable, Equatable {
    struct Taps: Codable, Equatable {
        var taps: PitchTapSequence
        var width: Int
        var height: Int
    }

    struct Reconciled: Codable, Equatable {
        var liveNumber: Int
        var deliveryId: String?
        var updated: Bool
        var text: String
    }

    var version = 1
    var sessionId: String?
    var recordedAt: Date
    var formatDescription: String?
    var fps: Double?
    var framesRecorded = 0
    var framesDroppedByCamera = 0
    var framesAnalysed = 0
    var ballType: BallType?
    var segments: [CalibrationSegment] = []
    /// Camera height (m) each segment's calibration gave (nil: a stretch with none).
    var cameraHeightsM: [Double?] = []
    var gravityUsed: [Bool] = []
    var firstTaps: Taps?
    var results: [LiveBallResult] = []
    var skips: [LiveSkip] = []
    var windowsDropped = 0
    var hottest: LiveThermalLevel = .nominal
    /// After the full analysis.
    var reconciled: [Reconciled]?
    /// Speed gun mode: the spell summary, once saved to the bowler's session (Features/SpeedGun).
    var speedGun: SpeedGunSpell?

    init(recordedAt: Date, formatDescription: String? = nil, fps: Double? = nil, ballType: BallType? = nil,
         segments: [CalibrationSegment] = [], cameraHeightsM: [Double?] = [], gravityUsed: [Bool] = []) {
        self.recordedAt = recordedAt
        self.formatDescription = formatDescription
        self.fps = fps
        self.ballType = ballType
        self.segments = segments
        self.cameraHeightsM = cameraHeightsM
        self.gravityUsed = gravityUsed
    }
}

/// Live logs, one per session, in `Live/` next to the sessions (deleted with them).
struct LiveResultStore {
    let folder: URL

    init(folder: URL) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func url(for sessionId: String) -> URL { folder.appendingPathComponent("\(sessionId).json") }

    func save(_ log: LiveSessionLog, sessionId: String) throws {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        try e.encode(log).write(to: url(for: sessionId), options: .atomic)
    }

    func load(sessionId: String) -> LiveSessionLog? {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try? d.decode(LiveSessionLog.self, from: Data(contentsOf: url(for: sessionId)))
    }
}

/// Live mode's words (docs/DESIGN.md "Live mode"). Per-ball words are `LiveBallText` (CRDomain).
enum LiveCopy {
    static let title = "Live mode"
    static let calibrateFirst = "Calibrate first: tap the stumps and creases on a still from the camera."
    static let recordingUncalibrated = "Not calibrated: speed after each ball needs the taps. Tap Calibrate; recording carries on."
    static let dontMove = "Don't move the phone. Each ball's speed appears a moment after it bounces."
    static let moved = "Phone moved: recalibrate. Live results are paused; recording carries on."
    static let gravityNotUsed = "The phone's tilt sensor didn't agree with the taps, so only the taps are used."
    static let afterRecording = "When you stop, the full analysis runs and its numbers are the ones kept."

    static func raiseThePhone(heightM: Double) -> String {
        "Raise the phone if you can: it's about \(String(format: "%.1f", heightM)) m up. At 2–2.5 m the speed range is narrower."
    }

    static func fps(_ fps: Double?) -> String? {
        guard let fps, fps > 0 else { return nil }
        return fps >= 119 ? nil : "\(Int(fps.rounded())) fps: live results need 120 fps or more (240 is best)."
    }
}
