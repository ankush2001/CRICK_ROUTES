// Live mode's camera side (docs/LIVE_SPEED.md §2): from each 4:2:0 camera buffer, a small grey
// scan frame every 8th frame and, while the pipeline is armed, a byte copy of the flight region.
// Used by the app's capture and by the replay harness, so the harness runs the camera's code path.
#if canImport(CoreVideo)
import CoreVideo
import Foundation
import CREngines

public final class LiveFrameTap: @unchecked Sendable {
    public let pipeline: LiveBallPipeline
    public let orientation: UprightOrientation
    let scanEvery: Int
    let scanWidth: Int
    private var frameIndex = 0
    /// Frames not in a 4:2:0 bi-planar format (the live pass skips them; the recording keeps them).
    public private(set) var unsupportedFrames = 0

    /// - Parameter orientation: how the camera's buffers turn upright for this recording.
    public init(pipeline: LiveBallPipeline, orientation: UprightOrientation, thresholds: BallThresholds = .standard) {
        self.pipeline = pipeline
        self.orientation = orientation
        scanEvery = thresholds.scanEvery
        scanWidth = thresholds.scanWidth
    }

    /// Full-range 4:2:0 only: the conversion to max(R, G, B) assumes full range (the capture asks for it).
    public static let supportedFormats: Set<OSType> = [kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]

    /// Call for every camera frame, in order, on one queue. `time` is seconds into the recording.
    /// Only copies: well under a millisecond for a 1080p frame.
    public func process(_ pb: CVPixelBuffer, time: Double) {
        defer { frameIndex += 1 }
        let wantsScan = frameIndex % max(scanEvery, 1) == 0
        let wantsCrop = pipeline.wantsCrops
        guard wantsScan || wantsCrop else { return }
        guard Self.supportedFormats.contains(CVPixelBufferGetPixelFormatType(pb)), CVPixelBufferGetPlaneCount(pb) == 2 else {
            unsupportedFrames += 1
            return
        }
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0)
        guard let y = CVPixelBufferGetBaseAddressOfPlane(pb, 0)?.assumingMemoryBound(to: UInt8.self),
              let c = CVPixelBufferGetBaseAddressOfPlane(pb, 1)?.assumingMemoryBound(to: UInt8.self) else { return }
        let yStride = CVPixelBufferGetBytesPerRowOfPlane(pb, 0), cStride = CVPixelBufferGetBytesPerRowOfPlane(pb, 1)
        if wantsScan {
            pipeline.submit(scan: ScanFrame.fromLuma(time: time, orientation: orientation, storedWidth: w, storedHeight: h,
                                                     luma: y, bytesPerRow: yStride, width: scanWidth))
        }
        if wantsCrop, let region = pipeline.region {
            pipeline.submit(crop: LiveYUVCrop(time: time, orientation: orientation, storedWidth: w, storedHeight: h, region: region,
                                              luma: y, lumaBytesPerRow: yStride, chroma: c, chromaBytesPerRow: cStride))
        }
    }
}
#endif
