import Foundation
import Dispatch
import CRContract
import CRDomain

/// The calibration live mode measures with: the fitted camera and the image region a flight can occupy.
public struct LiveCalibration: Sendable {
    public var fitted: PitchCalibration
    /// Where the camera copies come from (`PitchCalibration.flightRegion`).
    public var region: PixelRect
    /// Which calibration segment this is: 0 for the first taps, one more for each recalibration.
    public var segment: Int

    public init(_ fitted: PitchCalibration, segment: Int) {
        self.fitted = fitted
        self.region = fitted.flightRegion()
        self.segment = segment
    }
}

/// How much live analysis the phone's temperature allows (`LiveThermalPolicy`).
public enum LiveAnalysisMode: String, Sendable, Equatable, Codable {
    case everyBall
    /// Warm: the delivery after each measured ball is left to the analysis after recording.
    case everyOtherBall
    /// Hot: no live analysis at all (recording carries on).
    case off
}

/// Live mode's per-ball analysis (docs/LIVE_SPEED.md §2), as a pure state machine fed in time order:
/// small scan frames (every 8th camera frame) and, while armed, upright frames of the flight region.
///
/// Everything that measures is the post-analysis code, unchanged: `BallDeliveryScan` for motion,
/// `BallDetector` per frame (streaming: frames t−3, t, t+3), `BallTracker.ball` and
/// `BallAnalysis.rejection` for the track, `BallExtender` for the faint end and the bounce, and
/// `BallAnalysis.measure` for length and speed. Only the trigger is new: it arms on the first scan
/// frame that passes the post-analysis's motion rule over the last half second (the bowler's last
/// strides at the bottom of the picture, the rest quiet, the phone still), and a ball is committed
/// as soon as its track has ended, instead of at the end of a 2 s window.
public struct LiveDeliveryDetector {
    public struct Settings: Sendable {
        /// The true capture rate (with Camera Link: `capture.recordedFps`).
        public var fps: Double
        /// Real seconds per file second (1 for the app's own recording).
        public var timeScale: Double
        public var ballType: BallType?
        public var bowlerType: BowlerType?
        public var zones: ZoneClassifier?
        /// How often (frames) the tracker looks for a finished track.
        public var checkEvery = 12
        /// Converted frames kept for the extender, which starts up to ~25 frames behind the newest.
        public var recentFrames = 48
        /// Detections kept while armed, seconds (a flight lasts 0.4–0.7 s; the post-analysis tracks 2 s windows).
        public var historySeconds = 2.5
        /// A window armed this long without a ball is given up for a while (someone moving at the
        /// bottom of the picture would otherwise keep the analysis running), seconds.
        public var maxArmedSeconds = 8.0
        /// After a ball, triggers are ignored until this long after its release, seconds.
        public var cooldownAfterRelease = 2.0
        /// Detect frames on several cores (off for strictly sequential tests).
        public var parallel = true

        public init(fps: Double = 240, timeScale: Double = 1, ballType: BallType? = nil, bowlerType: BowlerType? = nil,
                    zones: ZoneClassifier? = nil) {
            self.fps = fps
            self.timeScale = timeScale
            self.ballType = ballType
            self.bowlerType = bowlerType
            self.zones = zones
        }
    }

    public enum Event: Sendable, Equatable {
        /// The bowler's last strides: frames of the flight region are wanted from now.
        case armed(at: Double)
        case ball(LiveBallResult)
        /// A delivery live analysis gave up on (it is measured after recording).
        case skipped(LiveSkip)
        /// A window closed without a ball (a false trigger, or nothing the checks accept).
        case closed(at: Double)
    }

    enum Phase: Equatable {
        case idle
        case armed
        /// After a ball: triggers ignored until `until`.
        case cooldown(until: Double)
        /// A delivery deliberately not analysed (warm phone, or a window dropped): ignored until the motion stops.
        case ignoring
    }

    public let thresholds: BallThresholds
    public var settings: Settings
    public private(set) var calibration: LiveCalibration?
    public private(set) var mode: LiveAnalysisMode = .everyBall
    public private(set) var ballCount = 0

    private var scan: BallDeliveryScan
    private(set) var phase: Phase = .idle
    private var skipNextWindow = false
    // The armed window.
    private var windowStart = 0.0
    private var lastHit = 0.0
    private var ring: BoundedRing<BallFrame>
    /// Frames received in this window (the absolute index of the next one).
    private var received = 0
    /// Absolute frame index of `dets[0]` (older detections are trimmed).
    private var base = 0
    private var dets: [[BallDetection]] = []
    private var times: [Double] = []
    private var sinceCheck = 0
    private var committed: [BallTrackPoint]?
    private var extender: BallExtender?
    private var extensionEnd = 0.0
    private var lastFrameTime = 0.0

    public init(settings: Settings = Settings(), thresholds: BallThresholds = .standard) {
        self.settings = settings
        self.thresholds = thresholds
        scan = BallDeliveryScan(thresholds: thresholds)
        ring = BoundedRing(capacity: max(settings.recentFrames, 2 * thresholds.neighbourGap + 2))
    }

    /// Frames of the flight region are wanted (armed, calibrated, live analysis on).
    public var wantsFrames: Bool { phase == .armed && calibration != nil && mode != .off }
    public var region: PixelRect? { calibration?.region }
    public var isArmed: Bool { phase == .armed }

    // MARK: Control

    /// A new calibration (recalibrated) or none (the phone moved): any window in progress is dropped.
    public mutating func setCalibration(_ c: LiveCalibration?) {
        closeWindow()
        phase = .idle
        calibration = c
    }

    public mutating func setMode(_ m: LiveAnalysisMode) {
        mode = m
        if m != .everyOtherBall { skipNextWindow = false }
        if m == .off, phase == .armed { closeWindow(); phase = .idle }
    }

    /// The pipeline fell behind: the delivery in progress is left to the analysis after recording.
    public mutating func dropWindow(at time: Double) -> [Event] {
        guard phase == .armed else { return [] }
        closeWindow()
        phase = .ignoring
        lastHit = time
        return [.skipped(LiveSkip(time: time, reason: .fellBehind))]
    }

    // MARK: Scan frames (every 8th camera frame)

    public mutating func addScan(_ f: ScanFrame) -> [Event] {
        scan.add(f)
        scan.dropSamples(before: f.time - 3)
        guard mode != .off, calibration != nil else { return [] }
        let hit = scan.liveHit(at: f.time)
        let t = thresholds
        switch phase {
        case .idle:
            guard hit else { return [] }
            if mode == .everyOtherBall && skipNextWindow {
                skipNextWindow = false
                phase = .ignoring
                lastHit = f.time
                return []
            }
            openWindow(at: f.time)
            return [.armed(at: f.time)]
        case .ignoring:
            if hit { lastHit = f.time } else if f.time > lastHit + t.scanTrackTail { phase = .idle }
            return []
        case .cooldown(let until):
            if f.time >= until { phase = .idle }
            return []
        case .armed:
            if hit { lastHit = f.time }
            guard committed == nil else { return [] }
            if f.time > lastHit + t.scanTrackTail {
                closeWindow()
                phase = .idle
                return [.closed(at: f.time)]
            }
            if f.time - windowStart > settings.maxArmedSeconds {
                closeWindow()
                phase = .cooldown(until: f.time + settings.cooldownAfterRelease)
                return [.closed(at: f.time)]
            }
            return []
        }
    }

    // MARK: Frames of the flight region (every camera frame while armed)

    /// Upright frames in time order. Detection runs on several cores; tracking, the extender and the
    /// fit run in order.
    public mutating func addFrames(_ batch: [BallFrame]) -> [Event] {
        guard phase == .armed, let cal = calibration, !batch.isEmpty else { return [] }
        let k = thresholds.neighbourGap
        // Detections for every new frame that completes a (t − k, t, t + k) triple.
        var newDets = [[BallDetection]](repeating: [], count: batch.count)
        if committed == nil {
            let window = ring.elements + batch
            let windowBase = received - ring.count
            let firstNew = received
            let jobs = (0..<batch.count).filter { firstNew + $0 >= 2 * k }
            let t = thresholds
            let found = parallelMap(jobs.count, parallel: settings.parallel) { n in
                let a = firstNew + jobs[n] - windowBase
                return BallDetector.detect(prev: window[a - 2 * k], cur: window[a - k], next: window[a], thresholds: t)
            }
            for (n, j) in jobs.enumerated() { newDets[j] = found[n] }
        }
        var events: [Event] = []
        for (j, f) in batch.enumerated() {
            ring.append(f)
            received += 1
            lastFrameTime = f.time
            if var ext = extender, let track = committed {
                if f.time >= extensionEnd - 1e-6 {
                    events += finish(ext.result(track: track), calibration: cal)
                } else if !ext.feed(f) {
                    events += finish(ext.result(track: track), calibration: cal)
                } else {
                    extender = ext
                }
            } else {
                times.append(f.time)
                dets.append([])
                if received - 1 >= 2 * k { dets[received - 1 - k - base] = newDets[j] }
                sinceCheck += 1
                if sinceCheck >= settings.checkEvery {
                    sinceCheck = 0
                    events += check(calibration: cal)
                }
                if committed == nil { trimHistory() }
            }
            if phase != .armed { break }
        }
        return events
    }

    /// Looks for the ball's track: the best one, accepted by the post-analysis's checks, that has ended.
    private mutating func check(calibration cal: LiveCalibration) -> [Event] {
        let t = thresholds, k = t.neighbourGap
        let detected = dets.count - k   // the newest k frames still wait for their "next" frame
        guard detected > t.minTrackLength else { return [] }
        let d = Array(dets.prefix(detected)), ts = Array(times.prefix(detected))
        guard let track = BallTracker.ball(d, times: ts, thresholds: t), let last = track.last else { return [] }
        let clutter = Double(d.reduce(0) { $0 + $1.count }) / Double(max(d.count, 1))
        guard BallAnalysis.rejection(track, clutter: clutter, calibration: cal.fitted, thresholds: t) == nil,
              let lastIndex = ts.lastIndex(of: last.time), detected - 1 - lastIndex > t.maxTrackGap + 1 else { return [] }
        return commit(track, calibration: cal)
    }

    private mutating func commit(_ track: [BallTrackPoint], calibration cal: LiveCalibration) -> [Event] {
        let t = thresholds
        if let i = BallExtender.bounceIndex(in: track, need: t.bounceRisingPoints) {
            return finish(TrackedBall(points: Array(track[...i]), extendedCount: 0, bounce: track[i], noBounce: nil), calibration: cal)
        }
        // As `BallAnalysis.track`: the extender reads from (k + 1) frames before the track's last
        // point, for `extensionHorizon` seconds; the start is still in the ring.
        let start = track[track.count - 1].time - Double(t.neighbourGap + 1) / settings.fps
        extensionEnd = start + t.extensionHorizon
        committed = track
        var ext = BallExtender(track: track, thresholds: t)
        for f in ring.elements where f.time >= start - 1e-6 {
            guard f.time < extensionEnd - 1e-6 else { return finish(ext.result(track: track), calibration: cal) }
            if !ext.feed(f) { return finish(ext.result(track: track), calibration: cal) }
        }
        extender = ext
        return []
    }

    private mutating func finish(_ tracked: TrackedBall, calibration cal: LiveCalibration) -> [Event] {
        let s = settings
        let d = BallAnalysis.measure(tracked, calibration: cal.fitted, bowlerType: s.bowlerType, zones: s.zones, fps: s.fps,
                                     timeScale: s.timeScale, ballType: s.ballType, thresholds: thresholds)
        ballCount += 1
        let result = LiveBallResult(d, number: ballCount, publishedAt: lastFrameTime, segment: cal.segment)
        closeWindow()
        phase = .cooldown(until: tracked.release + s.cooldownAfterRelease)
        if mode == .everyOtherBall { skipNextWindow = true }
        return [.ball(result)]
    }

    // MARK: Window

    private mutating func openWindow(at time: Double) {
        closeWindow()
        phase = .armed
        windowStart = time
        lastHit = time
    }

    /// Frees the window's frames and detections.
    private mutating func closeWindow() {
        ring.removeAll()
        received = 0
        base = 0
        dets = []
        times = []
        sinceCheck = 0
        committed = nil
        extender = nil
    }

    private mutating func trimHistory() {
        let keep = Int(settings.historySeconds * settings.fps)
        let excess = dets.count - keep
        guard excess > 60 else { return }
        dets.removeFirst(excess)
        times.removeFirst(excess)
        base += excess
    }
}

extension LiveBallResult {
    /// A live ball from what the post-analysis measure step found.
    public init(_ d: BallDelivery, number: Int, publishedAt: Double, segment: Int) {
        let s = d.speed, l = d.length
        self.init(number: number, release: d.ball.release, bounce: d.ball.bounce?.time,
                  speedKph: s?.kph, speedLowKph: s?.lowKph, speedHighKph: s?.highKph, speedConfidence: s?.confidence,
                  speedGap: s == nil ? OnDeviceAnalysis.speedReason(d.speedGap) : nil,
                  lengthM: l?.metres, lengthZone: l?.zone, lengthConfidence: l?.confidence,
                  publishedAt: publishedAt, analysedUpTo: publishedAt, segment: segment)
    }
}
