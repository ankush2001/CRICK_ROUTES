#if canImport(AVFoundation)
import AVFoundation
import CoreVideo
import Foundation
import Testing
@testable import CRContract
@testable import CRDomain
@testable import CREngines
@testable import CRBallVision

/// Live mode's replay harness (docs/LIVE_SPEED.md §9). Local only: the founder's clip is never
/// committed and CI doesn't have it. It reads the clip as the camera delivers frames (4:2:0 YUV),
/// paces them in real time, and pushes them through the same `LiveFrameTap` and `LiveBallPipeline`
/// the app uses, recalibrating at each delivery as a player would after the phone moved (the
/// founder's phone moved between balls). Each live ball is compared with the offline engine
/// (`BallAnalysis.track` + `measure` on the decoded file, with the same calibration), and the
/// latency from the bounce to the result is measured.
///
///   CR_FOUNDER_CLIP=/path/ses_1790779986_fb09.mov swift test -c release -Xswiftc -enable-testing \
///       --scratch-path <build>/pkg-release --filter LiveReplay
///
/// Options: `CR_LIVE_REPLAY_FULL=1` replays the whole 283 s clip (false triggers included) instead of
/// a stretch around each delivery; `CR_LIVE_REPLAY_PACE=2` replays twice as fast as real time.
/// The table is printed and written to $TMPDIR/cr-live-replay.json.
@Suite("Live mode: replay of the founder's clip (local only)")
struct LiveReplayTests {
    static var clip: URL? { FounderClipTests.clip }
    static let env = ProcessInfo.processInfo.environment

    /// Live vs offline speed must agree this well (km/h): the live pass reads the camera's YUV
    /// instead of the decoder's RGB, so a pixel or two can differ.
    static let speedToleranceKph = 3.0
    static let lengthToleranceM = 0.3
    /// docs/LIVE_SPEED.md §3: a result within 3 s of the bounce.
    static let latencyTargetSeconds = 3.0

    final class Collector: @unchecked Sendable {
        private let lock = NSLock()
        private var items: [(LiveDeliveryDetector.Event, Double)] = []
        func add(_ e: LiveDeliveryDetector.Event, at t: Double) { lock.withLock { items.append((e, t)) } }
        var all: [(LiveDeliveryDetector.Event, Double)] { lock.withLock { items } }
    }

    /// Real-time pacing: media time `t` is due at wall time `wall0 + (t − media0) / pace`.
    final class Pacer: @unchecked Sendable {
        let pace: Double
        private let lock = NSLock()
        private var wall0 = Date()
        private var media0 = 0.0
        init(pace: Double) { self.pace = pace }
        func start(at media: Double) { lock.withLock { wall0 = Date(); media0 = media } }
        /// Media time now.
        func now() -> Double { lock.withLock { media0 + Date().timeIntervalSince(wall0) * pace } }
        func wait(until media: Double) {
            let due = lock.withLock { wall0.addingTimeInterval((media - media0) / pace) }
            let dt = due.timeIntervalSinceNow
            if dt > 0 { Thread.sleep(forTimeInterval: dt) }
        }
    }

    @Test(.enabled(if: clip != nil)) func liveMatchesOfflineInRealTime() async throws {
        let url = try #require(Self.clip)
        let ref = try JSONDecoder().decode(FounderClipTests.Reference.self, from: Data(contentsOf: FounderClipTests.referenceURL()))
        let source = AVBallFrameSource()
        let info = try await source.info(of: url)
        let zones = try FounderClipTests().contractZonesFromRepo()
        let t = BallThresholds.standard
        let pace = Double(Self.env["CR_LIVE_REPLAY_PACE"] ?? "") ?? 1
        let full = Self.env["CR_LIVE_REPLAY_FULL"] == "1"
        let names = ref.deliveries.keys.sorted()

        func calibration(_ d: String) throws -> PitchCalibration {
            let tp = ref.deliveries[d]!.taps
            func p(_ k: String) -> ImagePoint { let v = tp[k]!.value!; return ImagePoint(v[0], v[1]) }
            let taps = PitchTaps(bowlerStumpsBase: p("bowlerStumpsBase"), bowlerCreaseLeft: p("bowlerCreaseLeft"),
                                 bowlerCreaseRight: p("bowlerCreaseRight"), batterStumpsBase: p("batterStumpsBase"),
                                 batterCreaseLeft: p("batterCreaseLeft"), batterCreaseRight: p("batterCreaseRight"),
                                 bowlerStumpsTop: p("bowlerStumpsTop"), batterStumpsTop: p("batterStumpsTop"))
            return try PitchCalibration.fit(taps, width: info.width, height: info.height)
        }
        let cals = try Dictionary(uniqueKeysWithValues: names.map { ($0, try calibration($0)) })

        // 1. Offline: the post-recording engine on the decoded file, each ball with its own calibration.
        var offline: [String: BallDelivery] = [:]
        for d in names {
            let r = ref.deliveries[d]!, cal = cals[d]!
            if let tb = try await BallAnalysis.track(url: url, window: r.window[0]..<r.window[1], region: cal.flightRegion(),
                                                     calibration: cal, fps: info.fps, source: source, thresholds: t) {
                offline[d] = BallAnalysis.measure(tb, calibration: cal, bowlerType: .pace, zones: zones, fps: info.fps, thresholds: t)
            }
        }

        // 2. Live: the clip's frames as the camera would deliver them, paced in real time.
        let collector = Collector()
        let pacer = Pacer(pace: pace)
        let pipeline = LiveBallPipeline(
            settings: LiveDeliveryDetector.Settings(fps: info.fps, ballType: nil, bowlerType: .pace, zones: zones),
            clock: { pacer.now() }, handler: { e in collector.add(e, at: pacer.now()) })
        let asset = AVURLAsset(url: url)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let transform = try await track.load(.preferredTransform)
        let orientation = UprightOrientation(rotationDegrees: atan2(Double(transform.b), Double(transform.a)) * 180 / .pi)
        let tap = LiveFrameTap(pipeline: pipeline, orientation: orientation)

        // Stretches to replay, and the calibration (segment) for each delivery: a recalibration
        // 5 s before its window, as after the phone moved between balls.
        let switches: [(time: Double, delivery: String)] = names.map { (max(0, ref.deliveries[$0]!.window[0] - 5), $0) }
        let stretches: [Range<Double>] = full ? [0..<info.durationSeconds]
            : names.map { let w = ref.deliveries[$0]!.window; return max(0, w[0] - 4)..<min(info.durationSeconds, w[1] + 1.5) }
        var replayedMedia = 0.0
        let wallStart = Date()
        var lagMax = 0.0
        for stretch in stretches {
            let reader = try AVAssetReader(asset: asset)
            reader.timeRange = CMTimeRange(start: CMTime(seconds: stretch.lowerBound, preferredTimescale: 600_000),
                                           duration: CMTime(seconds: stretch.upperBound - stretch.lowerBound, preferredTimescale: 600_000))
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange])
            output.alwaysCopiesSampleData = false
            reader.add(output)
            #expect(reader.startReading())
            var started = false
            var segment = -1
            while let sample = output.copyNextSampleBuffer() {
                guard let pb = CMSampleBufferGetImageBuffer(sample) else { continue }
                let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
                if !started { pacer.start(at: time); started = true }
                // The calibration in force (the latest switch at or before this frame).
                if let i = switches.lastIndex(where: { $0.time <= time }), i != segment {
                    segment = i
                    pipeline.setCalibration(LiveCalibration(cals[switches[i].delivery]!, segment: i))
                }
                pacer.wait(until: time)
                lagMax = max(lagMax, pacer.now() - time)
                tap.process(pb, time: time)
            }
            replayedMedia += stretch.upperBound - stretch.lowerBound
            pipeline.waitUntilIdle()
            pipeline.setCalibration(nil)
        }
        pipeline.waitUntilIdle()
        let wall = Date().timeIntervalSince(wallStart)
        let stats = pipeline.stats

        // 3. Compare.
        let events = collector.all
        let balls: [LiveBallResult] = events.compactMap { if case .ball(let r) = $0.0 { r } else { nil } }
        let armed = events.compactMap { e -> Double? in if case .armed(let a) = e.0 { a } else { nil } }
        var rows: [[String: Any]] = []
        var latencies: [Double] = []
        var speedDiffs: [Double] = []
        for d in names {
            let r = ref.deliveries[d]!
            let off = offline[d]
            let release = off?.ball.release ?? r.python.first_t
            let live = balls.first { abs($0.release - release) < 0.3 }
            let arm = armed.last { $0 <= release + 0.05 }
            var row: [String: Any] = ["delivery": d, "release": round3(release)]
            if let arm { row["armed_before_release_s"] = round3(release - arm) }
            if let off {
                row["offline_bounce"] = off.ball.bounce.map { round3($0.time) } as Any
                row["offline_speed"] = off.speed.map { [$0.kph, $0.lowKph, $0.highKph] } as Any
                row["offline_speed_gap"] = off.speed == nil ? String(describing: off.speedGap) : nil as String?
                row["offline_length_m"] = off.length?.metres as Any
                row["offline_frames"] = off.ball.points.count
            } else {
                row["offline"] = "not tracked"
            }
            if let live {
                row["live_release"] = round3(live.release)
                row["live_bounce"] = live.bounce.map(round3) as Any
                row["live_speed"] = live.hasSpeed ? [live.speedKph!, live.speedLowKph!, live.speedHighKph!] : nil as [Double]?
                row["live_speed_gap"] = live.speedGap?.rawValue as Any
                row["live_length_m"] = live.lengthM as Any
                row["live_zone"] = live.lengthZone?.rawValue as Any
                if let lat = live.latency {
                    row["latency_s"] = round3(lat)
                    row["data_after_bounce_s"] = live.analysedUpTo.flatMap { a in live.bounce.map { round3(a - $0) } } as Any
                    latencies.append(lat)
                }
            } else {
                row["live"] = "no live ball"
            }
            // Agreement, as asserted below.
            if let os = off?.speed, let live, let lk = live.speedKph {
                speedDiffs.append(lk - os.kph)
                row["speed_diff_kph"] = round3(lk - os.kph)
            }
            rows.append(row)
            print("LIVE \(row)")
        }
        let extra = balls.filter { b in !names.contains { d in abs((offline[d]?.ball.release ?? ref.deliveries[d]!.python.first_t) - b.release) < 0.3 } }
        let summary: [String: Any] = [
            "pace": pace, "full": full, "replayed_media_s": round3(replayedMedia), "wall_s": round3(wall),
            "max_lag_behind_real_time_s": round3(lagMax), "live_balls": balls.count, "extra_live_balls": extra.map { round3($0.release) },
            "windows_armed": armed.count, "windows_dropped": stats.windowsDropped, "max_pending_frames": stats.maxPendingFrames,
            "frames_analysed": stats.framesAnalysed, "analysis_busy_s": round3(stats.busySeconds),
            "latency_s": ["min": latencies.min().map(round3) as Any, "median": ballMedian(latencies).map(round3) as Any,
                          "max": latencies.max().map(round3) as Any],
            "speed_diff_kph": ["max_abs": speedDiffs.map(abs).max().map(round3) as Any, "mean": speedDiffs.isEmpty ? 0 : round3(speedDiffs.reduce(0, +) / Double(speedDiffs.count))],
        ]
        print("LIVE summary \(summary)")
        let out = try JSONSerialization.data(withJSONObject: ["summary": summary, "deliveries": rows], options: [.prettyPrinted, .sortedKeys])
        try out.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("cr-live-replay.json"))

        // Every ball the offline engine measured a speed for has a live speed that agrees.
        for d in names {
            guard let os = offline[d]?.speed, let off = offline[d] else { continue }
            let live = balls.first { abs($0.release - off.ball.release) < 0.3 }
            #expect(live != nil, "\(d): no live ball")
            guard let live else { continue }
            #expect(live.hasSpeed, "\(d): offline \(os.kph) km/h, live none (\(String(describing: live.speedGap)))")
            if let lk = live.speedKph { #expect(abs(lk - os.kph) <= Self.speedToleranceKph, "\(d): live \(lk) vs offline \(os.kph)") }
            if let ol = off.length?.metres, let ll = live.lengthM { #expect(abs(ol - ll) <= Self.lengthToleranceM, "\(d): length \(ll) vs \(ol)") }
            if let lat = live.latency { #expect(lat <= Self.latencyTargetSeconds, "\(d): latency \(lat) s") }
        }
        #expect(stats.windowsDropped == 0, "the Mac kept up with 240 fps")
    }

    func round3(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }
}
#endif
