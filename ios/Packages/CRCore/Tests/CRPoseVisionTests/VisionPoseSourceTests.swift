#if canImport(Vision) && canImport(AVFoundation)
import AVFoundation
import CoreVideo
import Foundation
import Testing
@testable import CRContract
@testable import CRDomain
@testable import CREngines
@testable import CRPoseVision

/// Writes a short H.264 movie of a green "pitch" with a red "ball" moving across it and no
/// person, like `ios/tools/make_test_clips.sh` but without ffmpeg (so it runs in CI).
func writeTestClip(seconds: Double, fps: Int32 = 30, width: Int = 640, height: Int = 360) async throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("cr-pose-\(UUID().uuidString).mov")
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
    ])
    writer.add(input)
    #expect(writer.startWriting())
    writer.startSession(atSourceTime: .zero)
    let frames = Int(seconds * Double(fps))
    for i in 0..<frames {
        while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
        let pb = try #require(buffer)
        CVPixelBufferLockBaseAddress(pb, [])
        let base = CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to: UInt8.self)
        let stride = CVPixelBufferGetBytesPerRow(pb)
        let ballX = (i * 7) % width, ballY = height / 3
        for y in 0..<height {
            for x in 0..<width {
                let p = base + y * stride + x * 4
                let isBall = abs(x - ballX) < 8 && abs(y - ballY) < 8
                let isPitch = x > width * 11 / 32 && x < width * 21 / 32
                (p[0], p[1], p[2], p[3]) = isBall ? (0x2f, 0x3b, 0xd2, 255) : isPitch ? (0x48, 0x74, 0x8a, 255) : (0x24, 0x3d, 0x16, 255)
            }
        }
        CVPixelBufferUnlockBaseAddress(pb, [])
        adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
    }
    input.markAsFinished()
    await writer.finishWriting()
    #expect(writer.status == .completed)
    return url
}

private func context(_ url: URL, video: VideoMetadata? = nil) -> AnalysisContext {
    AnalysisContext(sessionId: "ses_clip", mode: .nets, battingHand: .right, captureProfile: .tripodNets,
                    cameraPosition: .sideOnOff, bowlers: [Bowler(id: "b1", type: .pace)], video: video)
}

private func runEngine(on url: URL, sampleRate: Double = 5) async throws -> AnalysisResult {
    let engine = PoseAnalyticsEngine(source: VisionPoseSource(), sampleRate: sampleRate)
    let job = try await engine.submit(videoURL: url, context: context(url))
    var last: AnalysisProgress?
    for try await p in engine.progress(of: job) { last = p }
    #expect(last?.fraction == 1)
    return try await engine.result(of: job)
}

/// With no person in the video, the only honest answers are "no batter" or, if Vision can't
/// run on this machine, "body tracking isn't available". Never deliveries or numbers.
private func expectHonestNothing(_ r: AnalysisResult) {
    #expect(r.engine.isSimulated == false)
    #expect(r.status == .failed)
    #expect([.noBatterDetected, .processingError].contains(r.failure?.code))
    #expect(r.deliveries.isEmpty)
    #expect(r.metrics == nil)
    #expect(r.overallConfidence == 0)
}

@Suite("Vision pose source (Apple Vision, end to end)")
struct VisionPoseSourceTests {
    @Test func readsAClipAtTheSampleRate() async throws {
        let url = try await writeTestClip(seconds: 3)
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let seq = try await VisionPoseSource().poses(in: url, sampleRate: 5) { _ in }
            #expect(seq.width == 640 && seq.height == 360)
            #expect(abs(seq.durationSeconds - 3) < 0.1)
            #expect((13...17).contains(seq.frames.count), "frames \(seq.frames.count)")
            #expect(zip(seq.frames, seq.frames.dropFirst()).allSatisfy { $0.time < $1.time })
            // No person in the clip, so nobody should be found.
            #expect(seq.frames.allSatisfy { $0.people.isEmpty })
        } catch PoseSourceError.detectorFailed(let why) {
            // Vision's model isn't available on some machines (e.g. some CI runners): reported, not hidden.
            print("Vision body pose unavailable here: \(why)")
        }
    }

    @Test func aClipWithNoPersonIsNotMeasurable() async throws {
        let url = try await writeTestClip(seconds: 4)
        defer { try? FileManager.default.removeItem(at: url) }
        expectHonestNothing(try await runEngine(on: url))
    }

    @Test func aMissingFileIsUnreadable() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("does-not-exist-\(UUID()).mov")
        await #expect(throws: PoseSourceError.self) { try await VisionPoseSource().poses(in: url, sampleRate: 5) { _ in } }
        let r = try await runEngine(on: url)
        #expect(r.status == .failed)
        #expect(r.failure?.code == .corruptVideo)
    }

    @Test func portraitTransformsAreTurnedUpright() {
        #expect(VisionPoseSource.orientation(of: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 0, ty: 0)) == .right)
        #expect(VisionPoseSource.orientation(of: .identity) == .up)
        #expect(VisionPoseSource.uprightSize(CGSize(width: 1920, height: 1080), .right) == CGSize(width: 1080, height: 1920))
    }

    /// The synthetic clips from `make clips` (`ios/tools/make_test_clips.sh`), when they've been
    /// generated on this machine. They contain no person, so the engine must say so.
    @Test(arguments: ["nets-30fps.mp4", "nets-slowmo-120fps.mp4", "too-short.mp4"])
    func makeClipsVideosAreNotMeasurable(_ name: String) async throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("crick-routes-clips")
        let url = dir.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else {
            print("Skipping \(name): run `make clips` (or ios/tools/make_test_clips.sh) to generate it.")
            return
        }
        let r = try await runEngine(on: url, sampleRate: 15)
        print("\(name): \(r.status.rawValue), \(r.failure?.code.rawValue ?? "-"), \(r.deliveries.count) deliveries")
        expectHonestNothing(r)
    }
}
#endif
