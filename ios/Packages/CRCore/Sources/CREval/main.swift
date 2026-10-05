// `make eval` (Cycle 2 #1, docs/ML.md §5): runs the on-device engine (pose + ball, exactly as the
// app does, through `OnDeviceAnalyticsEngine`) over every labelled clip in a folder on the Mac and
// compares it with the labels. Local only: clips and labels never leave the Mac and are never
// committed; only the aggregate numbers are written (contract/config/accuracy.v1.json and the
// table in docs/ML.md §5). Per-ball rows are printed to the terminal only.
//
//   swift run -c release --scratch-path … cr-eval --dir ~/clips [--json …/accuracy.v1.json] [--ml …/ML.md]
//                                                  [--summary "one founder clip"] [--date 2026-10-05]
//
// A clip's labels are `<clip>.labels.json` next to it (ml/eval/label.py). A clip whose phone moved
// between balls has several calibration segments: the engine runs once per segment (the slow
// whole-clip pose pass and ball scan are read once and replayed from memory), and each labelled
// ball is compared with the run whose calibration was in force when it was bowled.
#if canImport(AVFoundation) && canImport(Vision)
import Foundation
import CRContract
import CRDomain
import CREngines
import CRPoseVision
import CRBallVision

struct Options {
    var dir: URL?
    var json: URL?
    var ml: URL?
    var summary: String?
    var date: String?

    init(_ args: [String]) throws {
        var it = args.dropFirst().makeIterator()
        while let a = it.next() {
            func value() throws -> String {
                guard let v = it.next() else { throw EvalError.usage("\(a) needs a value") }
                return v
            }
            switch a {
            case "--dir": dir = URL(fileURLWithPath: (try value() as NSString).expandingTildeInPath)
            case "--json": json = URL(fileURLWithPath: try value())
            case "--ml": ml = URL(fileURLWithPath: try value())
            case "--summary": summary = try value()
            case "--date": date = try value()
            default: throw EvalError.usage("unknown argument \(a)")
            }
        }
    }
}

enum EvalError: Error, CustomStringConvertible {
    case usage(String)
    case missing(String)
    var description: String {
        switch self {
        case .usage(let s): "\(s)\nusage: cr-eval --dir CLIPS [--json accuracy.v1.json] [--ml docs/ML.md] [--summary TEXT] [--date yyyy-mm-dd]"
        case .missing(let s): s
        }
    }
}

/// The pose pass, read once per clip.
final class CachedPoseSource: PoseSource, @unchecked Sendable {
    private let base = VisionPoseSource()
    private let lock = NSLock()
    private var cache: [URL: PoseSequence] = [:]

    func poses(in url: URL, sampleRate: Double, progress: @escaping @Sendable (Double) -> Void) async throws -> PoseSequence {
        if let hit = lock.withLock({ cache[url] }) { return hit }
        let seq = try await base.poses(in: url, sampleRate: sampleRate, progress: progress)
        lock.withLock { cache[url] = seq }
        return seq
    }
}

/// The ball pass's whole-clip scan, read once per clip and replayed; full-resolution windows only
/// inside `window` (the calibration segment being evaluated), so other segments' balls aren't
/// tracked with the wrong calibration.
final class ScanCache: @unchecked Sendable {
    let lock = NSLock()
    var frames: [URL: [ScanFrame]] = [:]
}

struct SegmentBallSource: BallFrameSource {
    let base = AVBallFrameSource()
    let cache: ScanCache
    let window: Range<Double>

    func info(of url: URL) async throws -> BallVideoInfo { try await base.info(of: url) }

    func scanFrames(in url: URL, every: Int, width: Int, progress: @escaping @Sendable (Double) -> Void,
                    _ body: (ScanFrame) throws -> Void) async throws {
        if let hit = cache.lock.withLock({ cache.frames[url] }) {
            for f in hit { try body(f) }
            progress(1)
            return
        }
        var all: [ScanFrame] = []
        try await base.scanFrames(in: url, every: every, width: width, progress: progress) { f in
            all.append(f)
            try body(f)
        }
        cache.lock.withLock { cache.frames[url] = all }
    }

    func frames(in url: URL, start: Double, duration: Double, region: PixelRect, _ body: (BallFrame) throws -> Bool) async throws {
        guard window.contains(start) || window.contains(start + duration) else { return }
        try await base.frames(in: url, start: start, duration: duration, region: region, body)
    }
}

func repoRoot() -> URL {
    var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    while !FileManager.default.fileExists(atPath: dir.appendingPathComponent("contract/config").path) {
        dir = dir.deletingLastPathComponent()
    }
    return dir
}

func zones(_ root: URL) throws -> ZoneClassifier {
    let d = JSONDecoder(), c = root.appendingPathComponent("contract/config")
    return ZoneClassifier(pace: try d.decode(ZoneConfig.self, from: Data(contentsOf: c.appendingPathComponent("zones.pace.json"))),
                          spin: try d.decode(ZoneConfig.self, from: Data(contentsOf: c.appendingPathComponent("zones.spin.json"))))
}

func pitchTaps(_ s: EvalLabelFile.CalibrationSegment) -> PitchTaps? {
    func p(_ t: EvalLabelFile.CalibrationSegment.Tap) -> ImagePoint? { s.point(t).map { ImagePoint($0.u, $0.v) } }
    guard let ns = p(.nearStumps), let nl = p(.nearCreaseLeft), let nr = p(.nearCreaseRight),
          let fs = p(.farStumps), let fl = p(.farCreaseLeft), let fr = p(.farCreaseRight) else { return nil }
    return PitchTaps(bowlerStumpsBase: ns, bowlerCreaseLeft: nl, bowlerCreaseRight: nr, batterStumpsBase: fs,
                     batterCreaseLeft: fl, batterCreaseRight: fr, bowlerStumpsTop: p(.nearStumpsTop), batterStumpsTop: p(.farStumpsTop))
}

func labelFiles(in dir: URL) -> [URL] {
    let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)
    var out: [URL] = []
    while let u = e?.nextObject() as? URL {
        if u.lastPathComponent.hasSuffix(".labels.json") { out.append(u) }
    }
    return out.sorted { $0.path < $1.path }
}

func run() async throws {
    setvbuf(stdout, nil, _IOLBF, 0)   // progress shows as it happens, even into a log file
    let opts = try Options(CommandLine.arguments)
    guard let dir = opts.dir ?? ProcessInfo.processInfo.environment["CR_EVAL_DIR"].map({ URL(fileURLWithPath: $0) }) else {
        throw EvalError.usage("no clip folder: pass --dir or set CR_EVAL_DIR")
    }
    let root = repoRoot()
    let zoneClassifier = try zones(root)
    let files = labelFiles(in: dir)
    guard !files.isEmpty else { throw EvalError.missing("no *.labels.json under \(dir.path)") }

    let poseSource = CachedPoseSource()
    let scanCache = ScanCache()
    var total = EvalComparison()
    var engine: AccuracyReport.Engine?
    var reviewed = true
    var labellers = Set<String>()

    for file in files {
        let labels = try EvalLabelFile.decode(Data(contentsOf: file))
        let clip = file.deletingLastPathComponent().appendingPathComponent(labels.clip.file)
        guard FileManager.default.fileExists(atPath: clip.path) else { throw EvalError.missing("clip not found: \(clip.path)") }
        reviewed = reviewed && labels.labelling.reviewedByFounder
        labellers.insert(labels.labelling.by)
        print("== \(labels.clip.file): \(labels.deliveries.count) labelled deliveries, \(labels.calibrations.count) calibration segment(s)")

        let segments: [(segment: EvalLabelFile.CalibrationSegment?, range: Range<Double>)] =
            labels.calibrations.isEmpty ? [(nil, 0..<Double.infinity)] : labels.calibrationRanges.map { ($0.segment, $0.range) }
        var runs: [EvalComparison.Run] = []
        for (i, seg) in segments.enumerated() {
            // Only segments holding a labelled ball need a run.
            guard labels.deliveries.contains(where: { $0.releaseFrame.value.map { seg.range.contains(labels.seconds($0)) } ?? false }) else { continue }
            let started = Date()
            let cal = seg.segment?.contractCalibration(width: labels.clip.width, height: labels.clip.height, battingHand: labels.setup.battingHand)
            let ctx = labels.analysisContext(sessionId: "eval_\(i)", calibration: cal)
            let source = SegmentBallSource(cache: scanCache, window: seg.range)
            let e = OnDeviceAnalyticsEngine(poseSource: poseSource, ballSource: source, zones: zoneClassifier)
            let job = try await e.submit(videoURL: clip, context: ctx)
            for try await _ in e.progress(of: job) {}
            let result = try await e.result(of: job)
            engine = AccuracyReport.Engine(id: result.engine.id, version: result.engine.version)
            runs.append(EvalComparison.Run(range: seg.range, result: result))
            print(String(format: "   segment %d (from %.1f s): %@, %d deliveries, %.0f s", i, seg.range.lowerBound,
                         result.status.rawValue, result.deliveries.filter { seg.range.contains($0.timing.release ?? $0.timing.start) }.count,
                         Date().timeIntervalSince(started)))
        }

        let fits: [(Range<Double>, PitchCalibration)] = segments.compactMap { s in
            guard let seg = s.segment, let taps = pitchTaps(seg),
                  let c = try? PitchCalibration.fit(taps, width: labels.clip.width, height: labels.clip.height) else { return nil }
            return (s.range, c)
        }
        let comparison = EvalComparison.compare(labels: labels, runs: runs, zones: zoneClassifier) { t, u, v in
            fits.first { $0.0.contains(t) }?.1.lengthFromBatterStumps(bounce: ImagePoint(u, v))
        }
        for r in comparison.rows { print("   \(r.labelId) → \(r.engineId ?? "not found")  \(r.notes.joined(separator: "; "))") }
        total.merge(comparison)
    }

    let date = opts.date ?? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }()
    let summary = opts.summary ?? (total.clips == 1 ? "one clip" : "\(total.clips) clips")
    let report = AccuracyReport.make(
        from: total, date: date, engine: engine, summary: summary, labelsReviewed: reviewed,
        labelledBy: labellers.sorted().joined(separator: "; "),
        notes: "Agreement is out of the balls where both the person and the engine gave a value; error metrics count as agreeing within their tolerance. Generated by `make eval`; clips and labels stay outside git.")
    print("\n" + report.markdown())

    let json = opts.json ?? root.appendingPathComponent("contract/config/accuracy.v1.json")
    try report.encoded().write(to: json)
    print("\nwrote \(json.path)")
    let ml = opts.ml ?? root.appendingPathComponent("docs/ML.md")
    if let doc = try? String(contentsOf: ml, encoding: .utf8) {
        if let updated = report.replacingTable(in: doc) {
            try updated.write(to: ml, atomically: true, encoding: .utf8)
            print("updated \(ml.path)")
        } else {
            print("note: no <!-- eval:start --> / <!-- eval:end --> markers in \(ml.path); table not written")
        }
    }
}

do {
    try await run()
} catch {
    FileHandle.standardError.write(Data("cr-eval: \(error)\n".utf8))
    exit(1)
}
#else
print("cr-eval needs macOS (AVFoundation and Vision)")
#endif
