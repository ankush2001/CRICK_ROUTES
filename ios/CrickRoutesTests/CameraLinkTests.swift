import Foundation
import Testing
import AVFoundation
import CRContract
import CRDomain
import CRCamera
@testable import CrickRoutes

/// A photo library that never touches the real one.
private final class FakeLibrary: CameraClipLibrary {
    var accessState: ImportCardPlanner.Access
    var answerOnRequest: ImportCardPlanner.Access
    var clips: [CameraClipCandidate]
    var requests = 0

    init(access: ImportCardPlanner.Access, answer: ImportCardPlanner.Access = .granted, clips: [CameraClipCandidate] = []) {
        accessState = access
        answerOnRequest = answer
        self.clips = clips
    }

    func access() -> ImportCardPlanner.Access { accessState }
    func requestAccess() async -> ImportCardPlanner.Access { requests += 1; accessState = answerOnRequest; return accessState }
    func recentVideos(since: Date) async -> [CameraClipCandidate] { clips.filter { $0.createdAt > since } }
    func export(_ clip: CameraClipCandidate, into folder: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        throw CameraImportError.unreadable
    }
}

@Suite("Camera Link (app)", .serialized)
struct CameraLinkTests {
    /// A silent 21 s, 25 fps movie saved under a camera-style name.
    private func movie(_ sb: TestSandbox, name: String) async throws -> URL {
        let url = sb.root.appendingPathComponent(name)
        try await TestVideo.make(at: url, seconds: 21, fps: 25)
        return url
    }

    // MARK: Import and the slow-motion question

    @Test func silentDJIClipAsksOnceThenRemembers() async throws {
        try await withSandbox { sb in
            let defs = freshDefaults()
            let env = try sb.environment()
            let flow = sb.withGlobals { NewAnalysisFlow(env: env, defaults: defs) }
            flow.go(to: .source)
            let url = try await movie(sb, name: "DJI_20261004101500_0001_D.MP4")
            await flow.importCameraClip(at: url, originalName: url.lastPathComponent)
            let q = try #require(flow.slowMotionQuestion)
            #expect(q.cameraName == "DJI camera")
            #expect(q.fileFPS == 25)
            #expect(flow.step == .source)            // waits for the answer

            flow.answerSlowMotion(.eightTimes)
            #expect(flow.slowMotionQuestion == nil)
            #expect(flow.step == .preview)
            let v = try #require(flow.video)
            #expect(v.metadata.fps == 200)            // 25 × 8
            #expect(v.fileFPS == 25)
            #expect(v.camera?.rateSource == .userAnswer)
            #expect(v.report.issues.contains { $0.code == .highFPS })
            let ctx = flow.analysisContext(video: v.metadata)
            #expect(ctx.capture == CaptureInfo(source: .importedFile, cameraModel: "DJI camera", recordedFps: 200, fileFps: 25, lensMode: .unknown))

            // The next clip from the same camera isn't asked about.
            let second = try await movie(sb, name: "DJI_20261004102000_0002_D.MP4")
            flow.discardVideo()
            await flow.importCameraClip(at: second, originalName: second.lastPathComponent)
            #expect(flow.slowMotionQuestion == nil)
            #expect(flow.video?.camera?.rateSource == .remembered)
            #expect(flow.video?.metadata.fps == 200)
            #expect(flow.step == .preview)
        }
    }

    @Test func notSureIsNormalSpeedAndNotRemembered() async throws {
        try await withSandbox { sb in
            let defs = freshDefaults()
            let env = try sb.environment()
            let flow = sb.withGlobals { NewAnalysisFlow(env: env, defaults: defs) }
            let url = try await movie(sb, name: "DJI_20261004101500_0001_D.MP4")
            await flow.importCameraClip(at: url, originalName: url.lastPathComponent)
            flow.answerSlowMotion(.notSure)
            #expect(flow.video?.metadata.fps == 25)
            #expect(CameraLinkSettings.slowMotionMemory(in: defs).answer(for: .djiCamera) == nil)
        }
    }

    @Test func anOrdinaryVideoIsNeverAsked() async throws {
        try await withSandbox { sb in
            let defs = freshDefaults()
            let env = try sb.environment()
            let flow = sb.withGlobals { NewAnalysisFlow(env: env, defaults: defs) }
            let url = try await movie(sb, name: "nets.mov")
            await flow.importCameraClip(at: url, originalName: "IMG_0001.MOV")
            #expect(flow.slowMotionQuestion == nil)
            #expect(flow.step == .preview)
            #expect(flow.video?.camera?.camera == .unknown)
            #expect(flow.video?.metadata.fps == 25)
            #expect(flow.captureInfo?.source == .importedFile)
        }
    }

    @Test func importCardEntryGoesToTheGoalPickerWithPitchMap() async throws {
        try await withSandbox { sb in
            let defs = freshDefaults()
            let env = try sb.environment()
            let flow = sb.withGlobals { NewAnalysisFlow(env: env, defaults: defs) }
            flow.go(to: .source)
            let url = try await movie(sb, name: "DJI_20261004101500_0001_D.MP4")
            await flow.importCameraClip(at: url, originalName: url.lastPathComponent, entry: .importCard)
            flow.answerSlowMotion(.fourTimes)
            #expect(flow.step == .setup)
            #expect(flow.goal == .pitchMap)
            flow.continueFromSetup()
            #expect(flow.step == .preview)
        }
    }

    @Test func savedSessionKeepsTheCameraAndTheResultCarriesCapture() async throws {
        try await withSandbox { sb in
            let defs = freshDefaults()
            let env = try sb.environment()
            let flow = sb.withGlobals { NewAnalysisFlow(env: env, defaults: defs) }
            flow.chooseGoal(.batting)
            let url = try await movie(sb, name: "DJI_20261004101500_0001_D.MP4")
            await flow.importCameraClip(at: url, originalName: url.lastPathComponent)
            flow.answerSlowMotion(.eightTimes)
            flow.startPipeline()
            #expect(await waitUntil(timeout: .seconds(20)) { if case .finished = flow.analysis { true } else { false } })
            let rec = try #require(env.store.record(flow.sessionId))
            #expect(rec.camera?.captureRate.slowMotionFactor == 8)
            #expect(rec.camera?.rateSource == .userAnswer)
            #expect(rec.result?.input.capture?.recordedFps == 200)
            #expect(rec.result?.analysisVersion == AnalysisResult.currentVersion)
        }
    }

    // MARK: Copy, not move

    @Test func filesCopyKeepsTheOriginalAndItsName() async throws {
        try await withSandbox { sb in
            let defs = freshDefaults()
            let src = sb.root.appendingPathComponent("card/DJI_20261004101500_0001_D.MP4")
            try FileManager.default.createDirectory(at: src.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 3, count: 20 * 1024 * 1024 + 5).write(to: src)
            let seen = Locked<[Double]>([])
            let copy = try CameraClipCopier.copy(src, into: sb.root, availableBytes: 10_000_000_000) { p in seen.mutate { $0.append(p) } }
            #expect(copy.lastPathComponent == "DJI_20261004101500_0001_D.MP4")
            #expect(FileManager.default.fileExists(atPath: src.path))   // never moved
            #expect(try Data(contentsOf: copy) == Data(contentsOf: src))
            #expect(seen.value.count >= 3 && seen.value.last == 1)
            #expect(throws: CameraImportError.self) {
                try CameraClipCopier.copy(src, into: sb.root, availableBytes: 1_000)
            }
        }
    }

    // MARK: Import card (opt-in)

    private let enabledAt = Date(timeIntervalSince1970: 1_791_300_000)

    private func clip(_ name: String, minutesAfter m: Double) -> CameraClipCandidate {
        CameraClipCandidate(id: name, fileName: name, createdAt: enabledAt.addingTimeInterval(m * 60), durationSeconds: 60)
    }

    @Test func cardNeedsTheOptInAndAccess() async throws {
        try await withSandbox { sb in
            let defs = freshDefaults()
            let lib = FakeLibrary(access: .notAsked, answer: .denied, clips: [clip("DJI_20261004101500_0001_D.MP4", minutesAfter: 5)])
            let center = CameraLinkCenter(library: lib, defaults: defs, now: { enabledAt })
            await center.refresh()
            #expect(center.card == nil)                               // off by default, never asks
            #expect(lib.requests == 0)
            let note = await center.setLookForNewClips(true)
            #expect(lib.requests == 1)
            #expect(note == CameraLinkSettings.deniedNote)             // denied: explained, stays off
            #expect(!center.lookForNewClips)
            #expect(center.card == nil)
        }
    }

    @Test func cardShowsNewCameraClipsAndGoesAwayWhenHandled() async throws {
        try await withSandbox { sb in
            let defs = freshDefaults()
            let lib = FakeLibrary(access: .notAsked, clips: [clip("DJI_20261004101500_0001_D.MP4", minutesAfter: 5),
                                                             clip("IMG_0002.MOV", minutesAfter: 6)])
            let center = CameraLinkCenter(library: lib, defaults: defs, now: { enabledAt })
            #expect(await center.setLookForNewClips(true) == nil)
            let card = try #require(center.card)
            #expect(card.clips.count == 1)
            #expect(card.title == "New DJI camera clip — analyse?")
            center.analyse()
            #expect(center.pendingImport?.fileName == "DJI_20261004101500_0001_D.MP4")
            #expect(center.card == nil)
            await center.refresh()
            #expect(center.card == nil)                               // not new any more

            lib.clips.append(clip("DJI_20261004110000_0003_D.MP4", minutesAfter: 60))
            CameraLinkSettings.noteRecognised(.osmoNano, in: defs)
            await center.refresh()
            #expect(center.card?.title == "New Osmo Nano clip — analyse?")
            center.dismiss()
            await center.refresh()
            #expect(center.card == nil)
        }
    }

    // MARK: Keep only the deliveries (export function; UI comes later)

    @Test func exportsOneClipPerSegment() async throws {
        try await withSandbox { sb in
            let defs = freshDefaults()
            let url = try await movie(sb, name: "long.mov")
            let plan = DeliveryCutPlan(segments: [ClipSegment(start: 2, end: 5, deliveryIDs: ["d001"]),
                                                  ClipSegment(start: 12, end: 16, deliveryIDs: ["d002"])], originalSeconds: 21)
            let clips = try await DeliveryClipExporter.export(videoAt: url, plan: plan, into: sb.root.appendingPathComponent("cuts"))
            #expect(clips.map(\.lastPathComponent) == ["delivery-01.mov", "delivery-02.mov"])
            for (clip, seg) in zip(clips, plan.segments) {
                let d = try await AVURLAsset(url: clip).load(.duration).seconds
                #expect(abs(d - seg.duration) < 1.0)
            }
            #expect(FileManager.default.fileExists(atPath: url.path))   // the original stays
            #expect(DeliveryClipExporter.savingText(plan: plan, originalBytes: 2_100_000_000).hasPrefix("Keeps 2 clips and frees about"))
        }
    }
}

/// Settings of its own for each test (the sandbox's shared suite is for synchronous tests only).
private func freshDefaults() -> UserDefaults {
    let name = "app.crickroutes.ios.cameralink.\(UUID().uuidString)"
    let d = UserDefaults(suiteName: name)!
    d.removePersistentDomain(forName: name)
    return d
}

/// A tiny lock for collecting progress callbacks.
nonisolated private final class Locked<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: T
    init(_ v: T) { _value = v }
    var value: T { lock.withLock { _value } }
    func mutate(_ f: (inout T) -> Void) { lock.withLock { f(&_value) } }
}
