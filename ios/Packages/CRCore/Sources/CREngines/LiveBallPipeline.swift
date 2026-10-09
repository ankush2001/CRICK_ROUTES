import Foundation
import Dispatch
import CRDomain

/// Runs `LiveDeliveryDetector` on its own queue for live mode (docs/LIVE_SPEED.md §2).
///
/// The camera side (any thread, usually the capture queue) only hands over copies: `submit(scan:)`
/// for the small scan frames, and `submit(crop:)` for the flight region while `wantsCrops` is true.
/// Nothing here can block the recording: the pending copies are capped (`Limits.maxPendingFrames`,
/// half a second at 240 fps), and when the analysis falls that far behind, the delivery in progress
/// is dropped ("it will be measured after recording") and its copies freed.
public final class LiveBallPipeline: @unchecked Sendable {
    public struct Limits: Sendable {
        /// Pending camera copies allowed before the delivery in progress is dropped.
        public var maxPendingFrames: Int
        /// Frames converted and detected together (in parallel) per step.
        public var batchFrames: Int

        public init(maxPendingFrames: Int = 120, batchFrames: Int = 24) {
            self.maxPendingFrames = maxPendingFrames
            self.batchFrames = batchFrames
        }
    }

    /// What the pipeline has done so far (for the live log and the replay harness).
    public struct Stats: Sendable, Equatable {
        public var scanFrames = 0
        public var framesAnalysed = 0
        public var windowsDropped = 0
        /// The most camera copies that were ever waiting.
        public var maxPendingFrames = 0
        /// Seconds the analysis queue spent working.
        public var busySeconds = 0.0
    }

    enum Input: Sendable {
        case scan(ScanFrame)
        case crop(LiveYUVCrop)
        case frame(BallFrame)
        case calibration(LiveCalibration?)
        case mode(LiveAnalysisMode)
        case drop(at: Double)
    }

    private let lock = NSLock()
    private let queue: DispatchQueue
    private let limits: Limits
    private let clock: @Sendable () -> Double
    private let handler: @Sendable (LiveDeliveryDetector.Event) -> Void

    // Under `lock`.
    private var pending: [Input] = []
    private var pendingFrames = 0
    private var draining = false
    private var dropping = false
    private var wants = false
    private var currentRegion: PixelRect?
    private var currentStats = Stats()

    // Only on `queue`.
    private var detector: LiveDeliveryDetector

    /// - Parameters:
    ///   - clock: the recording's clock (seconds, same timeline as the frames' times), to stamp
    ///     each result with when it was ready.
    ///   - handler: every event, in order, on the pipeline's queue.
    public init(settings: LiveDeliveryDetector.Settings, thresholds: BallThresholds = .standard, limits: Limits = Limits(),
                clock: @escaping @Sendable () -> Double, handler: @escaping @Sendable (LiveDeliveryDetector.Event) -> Void) {
        detector = LiveDeliveryDetector(settings: settings, thresholds: thresholds)
        self.limits = limits
        self.clock = clock
        self.handler = handler
        queue = DispatchQueue(label: "app.crickroutes.live-analysis", qos: .userInitiated)
    }

    // MARK: Camera side (any thread)

    /// Whether the next frame's flight region should be copied.
    public var wantsCrops: Bool { lock.withLock { wants && !dropping } }
    /// The upright region to copy (the calibration's flight region).
    public var region: PixelRect? { lock.withLock { currentRegion } }
    public var stats: Stats { lock.withLock { currentStats } }

    public func submit(scan: ScanFrame) { enqueue(.scan(scan), isFrame: false) }
    public func submit(crop: LiveYUVCrop) { enqueue(.crop(crop), isFrame: true) }
    /// An upright frame already converted (tests, or a source that has `BallFrame`s).
    public func submit(frame: BallFrame) { enqueue(.frame(frame), isFrame: true) }

    /// A new calibration (nil: the phone moved). Takes effect in order with the frames.
    public func setCalibration(_ c: LiveCalibration?) {
        lock.withLock { wants = false; currentRegion = c?.region }
        enqueue(.calibration(c), isFrame: false)
    }

    public func setMode(_ m: LiveAnalysisMode) { enqueue(.mode(m), isFrame: false) }

    /// Blocks until everything submitted so far is processed (tests and the end of a recording).
    public func waitUntilIdle() {
        while true {
            queue.sync {}
            if lock.withLock({ pending.isEmpty && !draining }) { return }
            Thread.sleep(forTimeInterval: 0.002)
        }
    }

    private func enqueue(_ input: Input, isFrame: Bool) {
        let schedule: Bool = lock.withLock {
            if isFrame {
                guard !dropping else { return false }
                if pendingFrames >= limits.maxPendingFrames {
                    // Fallen half a second behind: drop this delivery, free its copies.
                    dropping = true
                    pending.removeAll { if case .crop = $0 { true } else if case .frame = $0 { true } else { false } }
                    pendingFrames = 0
                    let time: Double
                    switch input {
                    case .crop(let c): time = c.time
                    case .frame(let f): time = f.time
                    default: time = 0
                    }
                    pending.append(.drop(at: time))
                    currentStats.windowsDropped += 1
                } else {
                    pending.append(input)
                    pendingFrames += 1
                    currentStats.maxPendingFrames = max(currentStats.maxPendingFrames, pendingFrames)
                }
            } else {
                pending.append(input)
            }
            guard !draining else { return false }
            draining = true
            return true
        }
        if schedule { queue.async { self.drain() } }
    }

    // MARK: Analysis queue

    private func drain() {
        while true {
            let batch: [Input] = lock.withLock {
                var out: [Input] = []
                var frames = 0
                var i = 0
                while i < pending.count {
                    let input = pending[i]
                    let isFrame: Bool
                    switch input { case .crop, .frame: isFrame = true; default: isFrame = false }
                    if isFrame && frames >= limits.batchFrames { break }
                    if isFrame { frames += 1 }
                    out.append(input)
                    i += 1
                }
                pending.removeFirst(i)
                pendingFrames -= frames
                if out.isEmpty { draining = false }
                return out
            }
            if batch.isEmpty { return }
            let started = Date()
            process(batch)
            let busy = Date().timeIntervalSince(started)
            lock.withLock {
                currentStats.busySeconds += busy
                wants = detector.wantsFrames
                currentRegion = detector.region
            }
        }
    }

    private func process(_ batch: [Input]) {
        var frames: [Input] = []
        func flushFrames() {
            guard !frames.isEmpty else { return }
            let converted = convert(frames)
            frames = []
            lock.withLock { currentStats.framesAnalysed += converted.count }
            emit(detector.addFrames(converted))
        }
        for input in batch {
            switch input {
            case .crop, .frame:
                frames.append(input)
            case .scan(let s):
                flushFrames()
                lock.withLock { currentStats.scanFrames += 1 }
                emit(detector.addScan(s))
            case .calibration(let c):
                flushFrames()
                detector.setCalibration(c)
            case .mode(let m):
                flushFrames()
                detector.setMode(m)
            case .drop(let time):
                frames = []
                emit(detector.dropWindow(at: time))
                lock.withLock { dropping = false }
            }
        }
        flushFrames()
    }

    /// Camera copies to upright frames, on several cores.
    private func convert(_ inputs: [Input]) -> [BallFrame] {
        parallelMap(inputs.count) { i -> BallFrame? in
            switch inputs[i] {
            case .crop(let c): c.ballFrame()
            case .frame(let f): f
            default: nil
            }
        }.compactMap { $0 }
    }

    private func emit(_ events: [LiveDeliveryDetector.Event]) {
        for e in events {
            if case .ball(var r) = e {
                r.publishedAt = clock()
                handler(.ball(r))
            } else {
                handler(e)
            }
        }
    }
}
