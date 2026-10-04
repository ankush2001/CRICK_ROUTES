import Foundation

// Ball-tracking input and intermediate types. Pure Foundation: the AVFoundation layer
// (`CRBallVision`) decodes the video into these, and tests synthesise them.

/// A rectangle of pixels in the upright (displayed) frame, `x0..<x1`, `y0..<y1`.
public struct PixelRect: Sendable, Equatable, Codable {
    public var x0: Int, y0: Int, x1: Int, y1: Int
    public init(x0: Int, y0: Int, x1: Int, y1: Int) { self.x0 = x0; self.y0 = y0; self.x1 = x1; self.y1 = y1 }
    public var width: Int { x1 - x0 }
    public var height: Int { y1 - y0 }
}

/// One full-resolution frame, cropped to a region, as the detector needs it:
/// `value` = max(R, G, B) and `spread` = max(R, G, B) − min(R, G, B) (low for white and grey).
public struct BallFrame: Sendable {
    /// Presentation time, seconds from the start of the video.
    public var time: Double
    /// The crop, in upright full-frame pixels.
    public var region: PixelRect
    public var value: [UInt8]
    public var spread: [UInt8]

    public init(time: Double, region: PixelRect, value: [UInt8], spread: [UInt8]) {
        precondition(value.count == region.width * region.height && spread.count == value.count)
        self.time = time
        self.region = region
        self.value = value
        self.spread = spread
    }
}

/// A small greyscale frame for the delivery scan (the whole picture, downscaled).
public struct ScanFrame: Sendable {
    public var time: Double
    public var width: Int
    public var height: Int
    public var luma: [UInt8]

    public init(time: Double, width: Int, height: Int, luma: [UInt8]) {
        precondition(luma.count == width * height)
        self.time = time
        self.width = width
        self.height = height
        self.luma = luma
    }
}

public struct BallVideoInfo: Sendable, Equatable {
    /// Upright frame size in pixels.
    public var width: Int
    public var height: Int
    public var fps: Double
    public var durationSeconds: Double

    public init(width: Int, height: Int, fps: Double, durationSeconds: Double) {
        self.width = width
        self.height = height
        self.fps = fps
        self.durationSeconds = durationSeconds
    }
}

/// Decodes a video for the ball engine. The app's implementation is `AVBallFrameSource`
/// (`CRBallVision`); tests render synthetic frames. Frames are streamed to `body` one at a
/// time (a 2 s window at 240 fps would not fit in memory at once). `body` returns false to stop early.
public protocol BallFrameSource: Sendable {
    func info(of url: URL) async throws -> BallVideoInfo
    /// Every `every`-th frame of the whole video, scaled to `width` pixels wide, greyscale.
    func scanFrames(in url: URL, every: Int, width: Int, progress: @escaping @Sendable (Double) -> Void,
                    _ body: (ScanFrame) throws -> Void) async throws
    /// Full-resolution frames with presentation times in `start ..< start + duration`, cropped to `region`.
    func frames(in url: URL, start: Double, duration: Double, region: PixelRect,
                _ body: (BallFrame) throws -> Bool) async throws
}

public enum BallSourceError: Error, Equatable, Sendable {
    case unreadableVideo
    case noVideoTrack
}

/// One blob that looks like a ball in one frame (full-frame pixel coordinates).
public struct BallDetection: Sendable, Equatable {
    public var u: Double
    public var v: Double
    public var area: Int
    /// Width across the direction of travel (minor axis of the blob's second moments), pixels.
    public var diameter: Double
    /// Mean brightness above both neighbouring frames, grey levels.
    public var contrast: Double
}

/// A point on a ball track.
public struct BallTrackPoint: Sendable, Equatable, Codable {
    public var time: Double
    public var u: Double
    public var v: Double
    /// nil for points found by the weak, physics-guided detector after the main track.
    public var diameter: Double?
    public var contrast: Double

    public init(time: Double, u: Double, v: Double, diameter: Double?, contrast: Double) {
        self.time = time; self.u = u; self.v = v; self.diameter = diameter; self.contrast = contrast
    }
}

/// Why a tracked ball has no bounce.
public enum NoBounceReason: String, Sendable, Equatable, Codable {
    /// Followed down the pitch but it never climbed back up the picture (full balls into the
    /// batter, or the bounce hidden by the batter).
    case notSeen
    /// The ball left the picture (or the tracked region) before it bounced.
    case outOfFrame
}

/// One delivery as the ball tracker saw it.
public struct TrackedBall: Sendable, Equatable {
    /// The main track (strong detector) followed by the extension (weak detector), in time order.
    public var points: [BallTrackPoint]
    /// How many of `points` came from the extension.
    public var extendedCount: Int
    public var bounce: BallTrackPoint?
    public var noBounce: NoBounceReason?

    public var release: Double { points.first?.time ?? 0 }
    public var lastSeen: Double { points.last?.time ?? 0 }
}
