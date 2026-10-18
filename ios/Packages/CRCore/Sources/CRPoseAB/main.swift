// `cr-pose-ab`: runs the pose source on one local video in full-frame mode and in striker-crop
// mode, and prints the comparison the analysis-rescue plan asks for (step A): frames with the
// striker found, mean joint confidence, and deliveries with usable body metrics. Mac only; the
// video never leaves the Mac and nothing is written into the repo.
//
//   swift run -c release --scratch-path $TMPDIR/cr-ravi/build cr-pose-ab --video ~/clip.mov \
//       [--mode full|crop|both] [--camera BEHIND_BOWLER] [--from 0 --to 60] [--rate 15] \
//       [--zone x0,y0,x1,y1] [--max-height 0.12] [--cache DIR] [--check-roi SECONDS] [--boxes SECONDS]
//
// `--zone` is where the striker stands in the frame (normalised, top-left), from looking at the
// video: a followed person whose hips are inside it, and whose joints span at most `--max-height`
// of the frame (taller = someone walking past near the camera), counts as "striker found". `--cache` keeps
// each mode's pose sequence as JSON so the analysis can be re-run without Vision.
#if canImport(AVFoundation) && canImport(Vision)
import AVFoundation
import Foundation
import Vision
import CRContract
import CRDomain
import CREngines
import CRPoseVision

struct Options {
    var video: URL?
    var modes = ["full", "crop"]
    var camera = CameraPosition.behindBowler
    var from: Double?
    var to: Double?
    var rate = 15.0
    var zone = NormRect(x: 0.45, y: 0.36, width: 0.17, height: 0.16)
    var cache: URL?
    var checkROI: Double?
    var boxes: Double?
    /// The striker's joints span at most this share of the frame height; a taller person in the
    /// zone is someone walking past near the camera.
    var maxHeight = 0.12

    init(_ args: [String]) throws {
        var it = args.dropFirst().makeIterator()
        while let a = it.next() {
            func value() throws -> String {
                guard let v = it.next() else { throw ABError("\(a) needs a value") }
                return v
            }
            switch a {
            case "--video": video = URL(fileURLWithPath: (try value() as NSString).expandingTildeInPath)
            case "--mode":
                let m = try value()
                modes = m == "both" ? ["full", "crop"] : [m]
            case "--camera": camera = CameraPosition(rawValue: try value()) ?? .unknown
            case "--from": from = Double(try value())
            case "--to": to = Double(try value())
            case "--rate": rate = Double(try value()) ?? 15
            case "--zone":
                let v = try value().split(separator: ",").compactMap { Double($0) }
                guard v.count == 4 else { throw ABError("--zone needs x0,y0,x1,y1") }
                zone = NormRect(x: v[0], y: v[1], width: v[2] - v[0], height: v[3] - v[1])
            case "--cache": cache = URL(fileURLWithPath: try value())
            case "--check-roi": checkROI = Double(try value())
            case "--boxes": boxes = Double(try value())
            case "--max-height": maxHeight = Double(try value()) ?? 0.12
            default: throw ABError("unknown argument \(a)")
            }
        }
    }
}

struct ABError: Error, CustomStringConvertible {
    var description: String
    init(_ s: String) { description = s }
}

struct Stats {
    var mode: String
    var sampled = 0
    var followed = 0
    var strikerFound = 0
    var jointConfidence: [Double] = []
    var confidentJoints: [Int] = []
    var gaps: [StrikerGap: Int] = [:]
    var seconds = 0.0
    var result: AnalysisResult?

    var meanConfidence: Double { jointConfidence.isEmpty ? 0 : jointConfidence.reduce(0, +) / Double(jointConfidence.count) }
    var meanConfidentJoints: Double { confidentJoints.isEmpty ? 0 : Double(confidentJoints.reduce(0, +)) / Double(confidentJoints.count) }
}

/// The person the engine follows in each frame, chosen exactly as `PoseSeriesBuilder` does.
func followed(_ seq: PoseSequence) -> [PosePerson?] { PoseSeriesBuilder.follow(seq).picked }

func hips(_ p: PosePerson) -> PoseVector? {
    if let r = p.joints[.root], r.confidence >= 0.3 { return PoseVector(x: r.x, y: r.y) }
    guard let l = p.joints[.leftHip], let r = p.joints[.rightHip], l.confidence >= 0.3, r.confidence >= 0.3 else { return nil }
    return PoseVector(x: (l.x + r.x) / 2, y: (l.y + r.y) / 2)
}

func measure(_ seq: PoseSequence, mode: String, zone: NormRect, maxHeight: Double, camera: CameraPosition) -> Stats {
    var s = Stats(mode: mode)
    s.sampled = seq.frames.count
    for (f, p) in zip(seq.frames, followed(seq)) {
        if let g = f.gap { s.gaps[g, default: 0] += 1 }
        guard let p else { continue }
        s.followed += 1
        let ys = p.joints.values.filter { $0.confidence >= 0.3 }.map(\.y)
        guard let h = hips(p), h.x >= zone.x, h.x <= zone.maxX, h.y >= zone.y, h.y <= zone.maxY,
              let lo = ys.min(), let hi = ys.max(), hi - lo <= maxHeight else { continue }
        s.strikerFound += 1
        let all = PoseJoint.allCases.map { p.joints[$0]?.confidence ?? 0 }
        s.jointConfidence.append(all.reduce(0, +) / Double(all.count))
        s.confidentJoints.append(all.filter { $0 >= 0.3 }.count)
    }
    let ctx = AnalysisContext(sessionId: "ab_\(mode)", mode: .match, battingHand: .right, captureProfile: .tripodNets,
                              cameraPosition: camera, bowlers: [Bowler(id: "b1", type: .pace)])
    s.result = PoseAnalysis.result(for: seq, context: ctx, createdAt: Date(timeIntervalSince1970: 0))
    return s
}

func report(_ s: Stats) {
    let r = s.result
    let deliveries = r?.deliveries ?? []
    let usable = deliveries.filter { $0.movement != nil }
    print(String(format: "\n== %@ (%.0f s of processing)", s.mode, s.seconds))
    print("frames sampled:                 \(s.sampled)")
    print(String(format: "frames with a followed person:  %d (%.1f%%)", s.followed, pct(s.followed, s.sampled)))
    print(String(format: "frames with the striker found:  %d (%.1f%%)", s.strikerFound, pct(s.strikerFound, s.sampled)))
    print(String(format: "mean joint confidence (striker frames, all 19 joints, 0 if missing): %.3f", s.meanConfidence))
    print(String(format: "mean joints ≥ 0.3 confidence (striker frames): %.1f of 19", s.meanConfidentJoints))
    if !s.gaps.isEmpty {
        print("not-visible frames: " + s.gaps.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue) \($0.value)" }.joined(separator: ", "))
    }
    print("analysis status: \(r?.status.rawValue ?? "-")\(r?.failure.map { " (\($0.code.rawValue))" } ?? "")")
    print("deliveries found: \(deliveries.count), with usable body metrics: \(usable.count)")
    for d in deliveries {
        let m = d.movement
        let parts = [m?.initial.map { "first \($0.value.rawValue)" }, m?.frontFootStrideLegLengths.map { String(format: "stride %.2f LL", $0.value) },
                     m?.headStability.map { String(format: "head %.2f", $0.value) }, m?.balanceAtContact.map { String(format: "balance %.2f", $0.value) }]
            .compactMap { $0 }
        print(String(format: "   %@ %.1f–%.1f s  conf %.2f  %@%@", d.id, d.timing.start, d.timing.end, d.overallConfidence,
                     parts.isEmpty ? "no body metrics" : parts.joined(separator: ", "),
                     d.movementGap.map { "  [\($0.rawValue)]" } ?? ""))
    }
}

func pct(_ a: Int, _ b: Int) -> Double { b == 0 ? 0 : 100 * Double(a) / Double(b) }

/// Checks how Vision reports joints found with a `regionOfInterest`: runs pose on the whole frame,
/// then on a region around the largest person, and prints both in whole-frame coordinates.
func checkROI(_ url: URL, at seconds: Double) async throws {
    let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    gen.appliesPreferredTrackTransform = true
    gen.requestedTimeToleranceBefore = .zero
    gen.requestedTimeToleranceAfter = .zero
    let image = try await gen.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
    func run(_ roi: CGRect?) throws -> [VNHumanBodyPoseObservation] {
        let r = VNDetectHumanBodyPoseRequest()
        if let roi { r.regionOfInterest = roi }
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([r])
        return r.results ?? []
    }
    let full = try run(nil)
    guard let big = full.max(by: { ($0.availableJointNames.count) < ($1.availableJointNames.count) }),
          let neck = try? big.recognizedPoint(.neck), let root = try? big.recognizedPoint(.root) else {
        print("no person with neck and root at \(seconds) s"); return
    }
    // A region well inside the frame (8 % off the left and bottom, 12 % off the top), so a mapping
    // error would show as an offset.
    let roi = CGRect(x: 0.08, y: 0.08, width: 0.84, height: 0.8)
    let cropped = try run(roi)
    let region = NormRect(x: roi.minX, y: 1 - roi.maxY, width: roi.width, height: roi.height)
    print(String(format: "roi %.3f %.3f %.3f %.3f", roi.minX, roi.minY, roi.width, roi.height))
    print(String(format: "full frame: neck (%.3f, %.3f)  root (%.3f, %.3f)  [Vision coords]", neck.location.x, neck.location.y, root.location.x, root.location.y))
    for o in cropped {
        guard let n = try? o.recognizedPoint(.neck), let r = try? o.recognizedPoint(.root) else { continue }
        let nf = StrikerCrop.toFrame(regionX: n.location.x, regionY: n.location.y, region: region)
        let rf = StrikerCrop.toFrame(regionX: r.location.x, regionY: r.location.y, region: region)
        print(String(format: "ROI raw: neck (%.3f, %.3f)  → frame top-left (%.3f, %.3f); expected (%.3f, %.3f)", n.location.x, n.location.y,
                     nf.x, nf.y, neck.location.x, 1 - neck.location.y))
        print(String(format: "ROI raw: root (%.3f, %.3f)  → frame top-left (%.3f, %.3f); expected (%.3f, %.3f)", r.location.x, r.location.y,
                     rf.x, rf.y, root.location.x, 1 - root.location.y))
    }
}

/// Prints the person boxes Vision finds at one moment, on the whole frame and on a few tiles.
func printBoxes(_ url: URL, at seconds: Double) async throws {
    let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    gen.appliesPreferredTrackTransform = true
    gen.requestedTimeToleranceBefore = .zero
    gen.requestedTimeToleranceAfter = .zero
    let image = try await gen.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
    print("image \(image.width)×\(image.height)")
    for roi in [CGRect(x: 0, y: 0, width: 1, height: 1), CGRect(x: 0, y: 0.35, width: 1, height: 0.4), CGRect(x: 0.25, y: 0.45, width: 0.5, height: 0.25)] {
        for rev in [1, 2] {
            let r = VNDetectHumanRectanglesRequest()
            r.revision = rev
            if rev == 2 { r.upperBodyOnly = false }
            r.regionOfInterest = roi
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([r])
            let list = (r.results ?? []).map { o -> String in
                let b = o.boundingBox
                let fx = roi.minX + b.minX * roi.width, fy = 1 - (roi.minY + b.maxY * roi.height)
                return String(format: "(x %.3f y %.3f w %.3f h %.3f c %.2f)", fx, fy, b.width * roi.width, b.height * roi.height, o.confidence)
            }
            print(String(format: "roi %.2f,%.2f %.2fx%.2f rev %d: ", roi.minX, roi.minY, roi.width, roi.height, rev) + list.joined(separator: " "))
        }
    }
}

func run() async throws {
    setvbuf(stdout, nil, _IOLBF, 0)
    let o = try Options(CommandLine.arguments)
    guard let video = o.video else { throw ABError("usage: cr-pose-ab --video FILE [--mode full|crop|both] …") }
    if let t = o.checkROI { try await checkROI(video, at: t); return }
    if let t = o.boxes { try await printBoxes(video, at: t); return }
    let range: ClosedRange<Double>? = o.from.map { $0...(o.to ?? .greatestFiniteMagnitude) } ?? o.to.map { 0...$0 }
    let hint = StrikerHint.make(cameraPosition: o.camera, calibration: nil)
    var all: [Stats] = []
    for mode in o.modes {
        let cacheFile = o.cache?.appendingPathComponent("\(mode)-\(o.from ?? 0)-\(o.to ?? 0)-\(o.rate).json")
        let started = Date()
        let seq: PoseSequence
        if let cacheFile, let data = try? Data(contentsOf: cacheFile), let hit = try? JSONDecoder().decode(PoseSequence.self, from: data) {
            seq = hit
            print("\(mode): loaded \(cacheFile.lastPathComponent)")
        } else {
            var source = VisionPoseSource(mode: mode == "crop" ? .strikerCrop(hint) : .fullFrame)
            source.timeRange = range
            print("\(mode): reading poses…")
            seq = try await source.poses(in: video, sampleRate: o.rate) { f in
                if Int(f * 100) % 10 == 0 { print(String(format: "  %.0f%%", f * 100)) }
            }
            if let cacheFile {
                try FileManager.default.createDirectory(at: cacheFile.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(seq).write(to: cacheFile)
            }
        }
        var s = measure(seq, mode: mode, zone: o.zone, maxHeight: o.maxHeight, camera: o.camera)
        s.seconds = Date().timeIntervalSince(started)
        all.append(s)
        report(s)
    }
    if all.count == 2 {
        let (a, b) = (all[0], all[1])
        print("\n| | \(a.mode) | \(b.mode) |\n|---|---|---|")
        print(String(format: "| Frames with the striker found | %d of %d (%.1f%%) | %d of %d (%.1f%%) |", a.strikerFound, a.sampled, pct(a.strikerFound, a.sampled),
                     b.strikerFound, b.sampled, pct(b.strikerFound, b.sampled)))
        print(String(format: "| Mean joint confidence (striker frames) | %.3f | %.3f |", a.meanConfidence, b.meanConfidence))
        print(String(format: "| Joints ≥ 0.3 (striker frames, of 19) | %.1f | %.1f |", a.meanConfidentJoints, b.meanConfidentJoints))
        func usable(_ s: Stats) -> String {
            let d = s.result?.deliveries ?? []
            return "\(d.filter { $0.movement != nil }.count) of \(d.count) (\(s.result?.status.rawValue ?? "-"))"
        }
        print("| Deliveries with usable body metrics | \(usable(a)) | \(usable(b)) |")
    }
}

do {
    try await run()
} catch {
    FileHandle.standardError.write(Data("cr-pose-ab: \(error)\n".utf8))
    exit(1)
}
#else
print("cr-pose-ab needs macOS (AVFoundation and Vision)")
#endif
