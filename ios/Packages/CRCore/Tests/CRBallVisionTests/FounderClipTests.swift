#if canImport(AVFoundation)
import Foundation
import Testing
@testable import CRContract
@testable import CRDomain
@testable import CREngines
@testable import CRBallVision

/// Swift tracker vs the Python prototype on the founder's 240 fps clip. Local only: the clip is
/// never committed (and CI doesn't have it). Run in release, it decodes the whole 283 s clip once:
///
///   CR_FOUNDER_CLIP=/path/ses_1790779986_fb09.mov swift test -c release -Xswiftc -enable-testing \
///       --filter FounderClip
///
/// Taps and the Python results are in ml/ball/founder_clip_reference.json; the table is printed
/// and written to $TMPDIR/cr-founder-clip-swift.json. Results are recorded in docs/ML.md.
@Suite("Founder clip: Swift vs Python (local only)")
struct FounderClipTests {
    struct Reference: Decodable {
        struct Delivery: Decodable {
            struct Python: Decodable { var first_t: Double; var track_frames: Int; var bounce: [Double]?; var length_m: Double? }
            struct Camera: Decodable { var f_px: Double; var rvec: [Double]; var C: [Double] }
            struct Documented: Decodable { var speed_kmh: Double?; var speed_range_kmh: [Double]? }
            var window: [Double]
            var documented: Documented?
            var taps: [String: AnyCodable]
            var python: Python
            var python_camera: Camera
        }
        var candidates_python: [[Double]]
        var deliveries: [String: Delivery]
    }

    struct AnyCodable: Decodable {
        var value: [Double]?
        init(from decoder: Decoder) throws { value = try? decoder.singleValueContainer().decode([Double].self) }
    }

    static var clip: URL? {
        ProcessInfo.processInfo.environment["CR_FOUNDER_CLIP"].map { URL(fileURLWithPath: $0) }
    }

    static func referenceURL() -> URL {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        while !FileManager.default.fileExists(atPath: dir.appendingPathComponent("ml/ball").path) { dir = dir.deletingLastPathComponent() }
        return dir.appendingPathComponent("ml/ball/founder_clip_reference.json")
    }

    @Test(.enabled(if: clip != nil)) func swiftMatchesThePrototype() async throws {
        let url = try #require(Self.clip)
        let ref = try JSONDecoder().decode(Reference.self, from: Data(contentsOf: Self.referenceURL()))
        let source = AVBallFrameSource()
        let info = try await source.info(of: url)
        let zones = try contractZonesFromRepo()
        let t = BallThresholds.standard

        // 1. Delivery scan over the whole clip.
        let started = Date()
        var scan = BallDeliveryScan()
        // Frame order check: AVAssetReader must hand frames over in presentation order (the clip has B-frames).
        var order: [Double] = []
        try await source.frames(in: url, start: 99.4, duration: 0.2, region: PixelRect(x0: 0, y0: 0, x1: 8, y1: 8)) { order.append($0.time); return true }
        print("FOUNDER frame order ok: \(order == order.sorted()), \(order.count) frames, gaps \(Set(zip(order, order.dropFirst()).map { Int((($1 - $0) * 240).rounded()) }))")
        if let probe = try? await calibrationProbe(url: url, source: source) { print("FOUNDER python-roi probe d2: \(probe)") }
        if ProcessInfo.processInfo.environment["CR_FOUNDER_SKIP_SCAN"] == nil {
            try await source.scanFrames(in: url, every: t.scanEvery, width: t.scanWidth, progress: { _ in }) { scan.add($0) }
            let dump = scan.samples.map { [$0.time, $0.shift] + $0.bands }
            try JSONSerialization.data(withJSONObject: dump).write(to: FileManager.default.temporaryDirectory.appendingPathComponent("cr-founder-scan.json"))
        }
        let cands = scan.candidates()
        let scanSeconds = Date().timeIntervalSince(started)
        print("FOUNDER scan: \(cands.count) candidates in \(Int(scanSeconds)) s (Python: \(ref.candidates_python.count))")
        for c in cands { print(String(format: "FOUNDER   candidate %.2f-%.2f", c.trackStart, c.trackEnd)) }
        // Motion around each Python candidate, to compare the scan with the prototype's.
        for w in ref.candidates_python {
            let s = scan.samples.filter { $0.time >= w[0] && $0.time < w[0] + 0.5 }
            func m(_ r: Range<Int>) -> Double { s.map { $0.bands[r].reduce(0, +) / Double(r.count) }.max() ?? -1 }
            print(String(format: "FOUNDER   python window %.2f: bottom %.3f middle %.3f top %.3f shift %.1f", w[0], m(12..<16), m(6..<12), m(0..<6),
                         ballMedian(s.map(\.shift)) ?? -1))
        }

        var rows: [[String: Any]] = []
        var confirmedCandidates = 0
        // 2. Every candidate through the tracker and the confirmation rules (calibration of the nearest delivery).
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
        for c in cands {
            let near = names.min { abs(ref.deliveries[$0]!.window[0] - c.trackStart) < abs(ref.deliveries[$1]!.window[0] - c.trackStart) }!
            let cal = try calibration(near)
            var balls: [Double] = []
            for w in BallAnalysis.trackWindows(c) {
                if let tb = try await BallAnalysis.track(url: url, window: w, region: cal.flightRegion(), calibration: cal,
                                                         fps: info.fps, source: source, thresholds: t),
                   !balls.contains(where: { abs($0 - tb.release) < 0.5 }) { balls.append(tb.release) }
            }
            confirmedCandidates += balls.count
            print(String(format: "FOUNDER   candidate %.2f-%.2f: balls at %@", c.trackStart, c.trackEnd, balls.map { String(format: "%.2f", $0) }.joined(separator: ", ")))
        }
        print("FOUNDER confirmed balls: \(confirmedCandidates) from \(cands.count) candidates")

        // 3. The seven deliveries, each with its own both-ends calibration (the tilt changed between balls).
        for d in names {
            let r = ref.deliveries[d]!
            let cal = try calibration(d)
            // The engine's own windows for the candidate holding this ball (else the prototype's window).
            let windows = (cands.first { $0.trackStart <= r.python.first_t && r.python.first_t <= $0.trackEnd }).map(BallAnalysis.trackWindows)
                ?? [r.window[0]..<r.window[1]]
            var tracked: TrackedBall?
            for w in windows where tracked == nil {
                if let tb = try await BallAnalysis.track(url: url, window: w, region: cal.flightRegion(), calibration: cal,
                                                         fps: info.fps, source: source, thresholds: t),
                   abs(tb.release - r.python.first_t) < 0.5 { tracked = tb }
            }
            let probe = try await BallAnalysis.detect(url: url, window: r.window[0]..<r.window[1], region: cal.flightRegion(),
                                                      calibration: cal, source: source, thresholds: t)
            print("FOUNDER   \(d) region \(cal.flightRegion()) clutter \(probe.clutter) rejection \(probe.rejection ?? "none") track \(probe.track?.count ?? 0) first \(String(describing: probe.track?.first)) last \(String(describing: probe.track?.last))")
            let pyCam = PitchCamera(params: [r.python_camera.f_px] + r.python_camera.rvec + r.python_camera.C, width: info.width, height: info.height)
            var row: [String: Any] = ["delivery": d, "calib_rms_px": round2(cal.rmsErrorPx), "camera_height_m": round2(cal.camera.heightM),
                                      "focal_px": round2(cal.camera.focalPx), "python_first_t": r.python.first_t,
                                      "python_bounce": r.python.bounce as Any, "python_length_m": r.python.length_m as Any]
            if let tb = tracked {
                let m = BallAnalysis.measure(tb, calibration: cal, bowlerType: .pace, zones: zones, fps: info.fps, thresholds: t)
                row["swift_first_t"] = tb.release
                row["swift_frames"] = tb.points.count
                if let b = tb.bounce {
                    row["swift_bounce"] = [b.time, round2(b.u), round2(b.v)]
                    row["swift_length_both_ends_m"] = m.length.map { round2($0.metres) } as Any
                    row["swift_sigma_m"] = m.length.map { round2($0.sigma) } as Any
                    row["swift_confidence"] = m.length.map(\.confidence) as Any
                    row["swift_zone"] = m.length?.zone?.rawValue as Any
                    row["swift_bounce_python_camera_m"] = PitchCalibration.length(pyCam, ImagePoint(b.u, b.v)).map(round2) as Any
                } else {
                    row["swift_no_bounce"] = tb.noBounce?.rawValue as Any
                }
                if let pb = r.python.bounce {
                    row["python_bounce_swift_calibration_m"] = cal.lengthFromBatterStumps(bounce: ImagePoint(pb[1], pb[2])).map(round2) as Any
                }
                // Speed (docs/SPEED.md): the engine as shipped (both-ends calibration), and the same
                // Swift fit through the prototype's own camera (bowler's end only), like for like.
                row["python_speed_kmh"] = r.documented?.speed_kmh as Any
                row["python_speed_range_kmh"] = r.documented?.speed_range_kmh as Any
                if let s = m.speed {
                    row["swift_speed_kmh"] = s.kph
                    row["swift_speed_range_kmh"] = [s.lowKph, s.highKph]
                    row["swift_speed_confidence"] = s.confidence
                    row["swift_vertical_accel"] = s.verticalAccel
                    row["swift_speed_budget"] = ["fit": s.budget.fit, "calibration": s.budget.calibration, "ball": s.budget.ballType,
                                                 "start": s.budget.trackStart, "bounce": s.budget.bounceFrame]
                    row["swift_speed_frames"] = s.frames
                    row["swift_speed_rms_px"] = s.rmsPx
                } else {
                    row["swift_speed_gap"] = String(describing: m.speedGap)
                }
                var wide = t
                wide.maxSpeedHalfWidthKph = 1000
                if case .success(let s) = BallSpeed.measure(tb, calibration: cal, fps: info.fps, thresholds: wide), m.speed == nil {
                    row["swift_speed_unshown_kmh"] = [s.kph, s.lowKph, s.highKph]
                }
                let pyCal = PitchCalibration(camera: pyCam, rmsErrorPx: 0, covariance: [Double](repeating: 0, count: 49), usedGravity: false)
                if case .success(let s) = BallSpeed.measure(tb, calibration: pyCal, fps: info.fps, thresholds: wide) {
                    row["swift_speed_python_camera_kmh"] = s.kph
                    row["swift_vertical_accel_python_camera"] = s.verticalAccel
                }
            } else {
                row["swift_first_t"] = "not tracked"
            }
            rows.append(row)
            print("FOUNDER \(row)")
        }
        let out = try JSONSerialization.data(withJSONObject: ["scan_seconds": Int(scanSeconds), "candidates": cands.count,
                                                              "confirmed": confirmedCandidates, "deliveries": rows],
                                             options: [.prettyPrinted, .sortedKeys])
        try out.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("cr-founder-clip-swift.json"))
        #expect(rows.filter { $0["swift_frames"] != nil }.count == 7)
    }

    /// Detections a frame with the prototype's fixed region, for comparing detectors like for like.
    func calibrationProbe(url: URL, source: AVBallFrameSource) async throws -> String {
        var ring: [BallFrame] = [], counts: [Int] = [], hist: [Int: Int] = [:]
        try await source.frames(in: url, start: 99.03, duration: 2.0, region: PixelRect(x0: 0, y0: 550, x1: 1080, y1: 1200)) { f in
            ring.append(f); if ring.count > 7 { ring.removeFirst() }
            if ring.count == 7 {
                let d = BallDetector.detect(prev: ring[0], cur: ring[3], next: ring[6])
                counts.append(d.count)
                for x in d { hist[Int(x.v) / 100 * 100, default: 0] += 1 }
            }
            return true
        }
        var dumpRing: [BallFrame] = []
        try await source.frames(in: url, start: 99.5, duration: 0.03, region: PixelRect(x0: 0, y0: 550, x1: 1080, y1: 1200)) { f in
            dumpRing.append(f)
            try Data(f.value + f.spread).write(to: FileManager.default.temporaryDirectory.appendingPathComponent("cr-founder-vs-\(dumpRing.count - 1).raw"))
            return dumpRing.count < 7
        }
        let centre = BallDetector.detect(prev: dumpRing[0], cur: dumpRing[3], next: dumpRing[6])
        print("FOUNDER dump centre detections \(centre.count): \(centre.prefix(5))")
        return "frames \(counts.count) mean \(Double(counts.reduce(0, +)) / Double(max(1, counts.count))) by row band \(hist.sorted { $0.key < $1.key })"
    }

    func round2(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    func contractZonesFromRepo() throws -> ZoneClassifier {
        let dir = Self.referenceURL().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("contract/config")
        let d = JSONDecoder()
        return ZoneClassifier(pace: try d.decode(ZoneConfig.self, from: Data(contentsOf: dir.appendingPathComponent("zones.pace.json"))),
                              spin: try d.decode(ZoneConfig.self, from: Data(contentsOf: dir.appendingPathComponent("zones.spin.json"))))
    }
}
#endif
