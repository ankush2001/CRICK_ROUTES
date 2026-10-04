// AVFoundation frame reading for the on-device ball engine. Everything else (detection,
// tracking, bounce, calibration, length) is pure Swift in `CREngines`.
// On platforms without AVFoundation this module is empty, so the package still builds anywhere.
#if canImport(AVFoundation) && canImport(CoreVideo)
import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import CREngines

/// Decodes the user's video on the device with `AVAssetReader`, after recording (decision D7).
/// The delivery scan reads the whole clip once as small greyscale frames; the tracker then reads
/// only short full-resolution windows, cropped to where the ball can fly. Nothing leaves the phone.
public struct AVBallFrameSource: BallFrameSource {
    public init() {}

    struct Track {
        var asset: AVURLAsset
        var track: AVAssetTrack
        var stored: (w: Int, h: Int)
        var orientation: Orientation
        var fps: Double
        var duration: Double

        var upright: (w: Int, h: Int) { orientation.swapsAxes ? (stored.h, stored.w) : stored }
    }

    /// How stored frames turn upright, from the track's preferred transform.
    enum Orientation {
        case up, right, left, down
        var swapsAxes: Bool { self == .right || self == .left }

        init(_ t: CGAffineTransform) {
            switch (t.a.rounded(), t.b.rounded(), t.c.rounded(), t.d.rounded()) {
            case (0, 1, -1, 0): self = .right
            case (0, -1, 1, 0): self = .left
            case (-1, 0, 0, -1): self = .down
            default: self = .up
            }
        }

        /// Stored pixel for an upright pixel.
        @inline(__always) func stored(_ x: Int, _ y: Int, w: Int, h: Int) -> (Int, Int) {
            switch self {
            case .up: (x, y)
            case .right: (y, h - 1 - x)
            case .left: (w - 1 - y, x)
            case .down: (w - 1 - x, h - 1 - y)
            }
        }
    }

    func load(_ url: URL) async throws -> Track {
        let asset = AVURLAsset(url: url)
        let tracks: [AVAssetTrack]
        do { tracks = try await asset.loadTracks(withMediaType: .video) } catch { throw BallSourceError.unreadableVideo }
        guard let track = tracks.first else { throw BallSourceError.noVideoTrack }
        do {
            let (size, transform, fps) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
            let duration = try await asset.load(.duration).seconds
            return Track(asset: asset, track: track, stored: (Int(size.width.rounded()), Int(size.height.rounded())),
                         orientation: Orientation(transform), fps: Double(fps), duration: duration.isFinite ? duration : 0)
        } catch {
            throw BallSourceError.unreadableVideo
        }
    }

    public func info(of url: URL) async throws -> BallVideoInfo {
        let t = try await load(url)
        return BallVideoInfo(width: t.upright.w, height: t.upright.h, fps: t.fps, durationSeconds: t.duration)
    }

    func reader(_ t: Track, settings: [String: Any], range: CMTimeRange?) throws -> (AVAssetReader, AVAssetReaderTrackOutput) {
        let reader: AVAssetReader
        do { reader = try AVAssetReader(asset: t.asset) } catch { throw BallSourceError.unreadableVideo }
        if let range { reader.timeRange = range }
        let output = AVAssetReaderTrackOutput(track: t.track, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw BallSourceError.unreadableVideo }
        reader.add(output)
        guard reader.startReading() else { throw BallSourceError.unreadableVideo }
        return (reader, output)
    }

    public func scanFrames(in url: URL, every: Int, width: Int, progress: @escaping @Sendable (Double) -> Void,
                           _ body: (ScanFrame) throws -> Void) async throws {
        let t = try await load(url)
        let outW = width
        let outH = Int((Double(t.upright.h) * Double(width) / Double(t.upright.w) / 2).rounded()) * 2
        // Ask the decoder to scale (stored orientation); the copy below copes if it doesn't.
        let sw = t.orientation.swapsAxes ? outH : outW, sh = t.orientation.swapsAxes ? outW : outH
        let (reader, output) = try reader(t, settings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
            kCVPixelBufferWidthKey as String: sw, kCVPixelBufferHeightKey as String: sh,
        ], range: nil)
        defer { reader.cancelReading() }
        var n = 0
        var reported = 0.0
        while let sample = output.copyNextSampleBuffer() {
            defer { n += 1 }
            guard n % max(every, 1) == 0, let pb = CMSampleBufferGetImageBuffer(sample) else { continue }
            try Task.checkCancellation()
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            CVPixelBufferLockBaseAddress(pb, .readOnly)
            let bw = CVPixelBufferGetWidthOfPlane(pb, 0), bh = CVPixelBufferGetHeightOfPlane(pb, 0)
            let stride = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
            let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0)!.assumingMemoryBound(to: UInt8.self)
            var luma = [UInt8](repeating: 0, count: outW * outH)
            // Upright output pixel → stored pixel at output scale → the block of buffer pixels it
            // covers, averaged (if the decoder didn't scale, a plain pick would keep all the sensor
            // noise of a 240 fps night clip and every pixel would look "changed").
            let fx = max(1, bw / sw), fy = max(1, bh / sh)
            for y in 0..<outH {
                for x in 0..<outW {
                    let (xs, ys) = t.orientation.stored(x, y, w: sw, h: sh)
                    let bx0 = min(bw - fx, xs * bw / sw), by0 = min(bh - fy, ys * bh / sh)
                    var sum = 0
                    for by in by0..<(by0 + fy) {
                        let row = base + by * stride
                        for bx in bx0..<(bx0 + fx) { sum += Int(row[bx]) }
                    }
                    luma[y * outW + x] = UInt8(sum / (fx * fy))
                }
            }
            CVPixelBufferUnlockBaseAddress(pb, .readOnly)
            try body(ScanFrame(time: time, width: outW, height: outH, luma: luma))
            if t.duration > 0, time / t.duration - reported >= 0.02 {
                reported = min(1, time / t.duration)
                progress(reported)
                await Task.yield()
            }
        }
        if reader.status == .failed { throw BallSourceError.unreadableVideo }
        progress(1)
    }

    public func frames(in url: URL, start: Double, duration: Double, region: PixelRect,
                       _ body: (BallFrame) throws -> Bool) async throws {
        let t = try await load(url)
        let begin = max(0, start)
        let range = CMTimeRange(start: CMTime(seconds: begin, preferredTimescale: 600_000),
                                duration: CMTime(seconds: duration + max(0, start - begin) + 0.05, preferredTimescale: 600_000))
        let (reader, output) = try reader(t, settings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ], range: range)
        defer { reader.cancelReading() }
        let up = t.upright
        let reg = PixelRect(x0: max(0, region.x0), y0: max(0, region.y0), x1: min(up.w, region.x1), y1: min(up.h, region.y1))
        guard reg.width > 0, reg.height > 0 else { return }
        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            guard time >= start - 1e-6 else { continue }
            guard time < start + duration - 1e-6 else { break }
            guard let pb = CMSampleBufferGetImageBuffer(sample) else { continue }
            CVPixelBufferLockBaseAddress(pb, .readOnly)
            let bw = CVPixelBufferGetWidth(pb), bh = CVPixelBufferGetHeight(pb)
            let stride = CVPixelBufferGetBytesPerRow(pb)
            let base = CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to: UInt8.self)
            let n = reg.width * reg.height
            var value = [UInt8](repeating: 0, count: n), spread = [UInt8](repeating: 0, count: n)
            value.withUnsafeMutableBufferPointer { vb in
                spread.withUnsafeMutableBufferPointer { sb in
                    var i = 0
                    for y in reg.y0..<reg.y1 {
                        for x in reg.x0..<reg.x1 {
                            let (xs, ys) = t.orientation.stored(x, y, w: bw, h: bh)
                            let p = base + ys * stride + xs * 4
                            let b = p[0], g = p[1], r = p[2]
                            let hi = max(r, max(g, b)), lo = min(r, min(g, b))
                            vb[i] = hi; sb[i] = hi - lo
                            i += 1
                        }
                    }
                }
            }
            CVPixelBufferUnlockBaseAddress(pb, .readOnly)
            if try !body(BallFrame(time: time, region: reg, value: value, spread: spread)) { break }
        }
        if reader.status == .failed { throw BallSourceError.unreadableVideo }
    }
}
#endif
