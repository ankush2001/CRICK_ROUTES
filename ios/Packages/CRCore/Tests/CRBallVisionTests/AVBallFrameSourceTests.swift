#if canImport(AVFoundation) && canImport(CoreVideo)
import AVFoundation
import CoreVideo
import Foundation
import Testing
@testable import CREngines
@testable import CRBallVision

/// Writes a short portrait movie (stored landscape, rotated by the track transform, as an iPhone
/// records it) with a white dot moving down the upright picture.
func writePortraitClip(frames: Int = 24, fps: Int32 = 120, storedW: Int = 320, storedH: Int = 180) async throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("cr-ball-\(UUID().uuidString).mov")
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: storedW, AVVideoHeightKey: storedH,
    ])
    input.transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: CGFloat(storedH), ty: 0)   // portrait
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: storedW,
        kCVPixelBufferHeightKey as String: storedH,
    ])
    writer.add(input)
    #expect(writer.startWriting())
    writer.startSession(atSourceTime: .zero)
    for i in 0..<frames {
        while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer)
        let pb = try #require(buffer)
        CVPixelBufferLockBaseAddress(pb, [])
        let base = CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to: UInt8.self)
        let stride = CVPixelBufferGetBytesPerRow(pb)
        // Upright (x, y) = (60, 40 + 5 i) is stored at (y, storedH − 1 − x).
        let (ux, uy) = (60, 40 + 5 * i)
        for y in 0..<storedH {
            for x in 0..<storedW {
                let p = base + y * stride + x * 4
                let dot = abs(x - uy) < 5 && abs(y - (storedH - 1 - ux)) < 5
                (p[0], p[1], p[2], p[3]) = dot ? (240, 240, 240, 255) : (60, 90, 70, 255)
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

@Suite("Ball frames from AVFoundation")
struct AVBallFrameSourceTests {
    @Test func readsUprightFramesCroppedAndScaled() async throws {
        let url = try await writePortraitClip()
        defer { try? FileManager.default.removeItem(at: url) }
        let source = AVBallFrameSource()
        let info = try await source.info(of: url)
        #expect(info.width == 180 && info.height == 320)
        #expect(abs(info.fps - 120) < 1)

        // A crop around the dot's path: the brightest pixel must be where the dot was drawn (upright).
        var seen: [(Double, Int, Int)] = []
        try await source.frames(in: url, start: 0.05, duration: 0.05, region: PixelRect(x0: 20, y0: 20, x1: 120, y1: 300)) { f in
            let i = f.value.indices.max { f.value[$0] < f.value[$1] }!
            seen.append((f.time, f.region.x0 + i % f.region.width, f.region.y0 + i / f.region.width))
            // White: low spread. Encoders differ (CI measured 33), so check it is well inside the
            // detector's own limit (BallThresholds.maxSpread = 90) rather than an exact value.
            #expect(f.spread[i] < 60)
            return true
        }
        #expect(seen.count == 6)
        for (t, x, y) in seen {
            let frame = Int((t * 120).rounded())
            #expect(abs(x - 60) <= 5 && abs(y - (40 + 5 * frame)) <= 5)
        }

        var scans: [ScanFrame] = []
        try await source.scanFrames(in: url, every: 8, width: 90, progress: { _ in }) { scans.append($0) }
        #expect(scans.count == 3)
        #expect(scans.first?.width == 90 && scans.first?.height == 160)
    }

    @Test func anUnreadableFileSaysSo() async {
        await #expect(throws: BallSourceError.self) {
            try await AVBallFrameSource().info(of: URL(fileURLWithPath: "/dev/null"))
        }
    }
}
#endif
