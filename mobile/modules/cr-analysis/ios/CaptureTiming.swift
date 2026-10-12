import Foundation
import CRContract
import CRDomain
import CREngines

// Camera Link (docs/CAMERA_LINK.md §2.2): conformed slow motion. A DJI "8× slow motion" clip
// holds 240 frames for each real second but declares 30 fps, so in the file a 0.5 s ball flight
// lasts 4 s. The engines' thresholds are in real seconds (track windows, gravity), so for such a
// file they read it through these adapters, which present the video in real time: times are
// divided by the factor, frame counts are unchanged. The result's timings are then put back in
// the file's own seconds, which is what playback and the contract use.

/// Presents a conformed slow-motion video to the ball engine in real time.
public struct BridgeSlowMotionBallSource: BallFrameSource {
    public let base: any BallFrameSource
    /// How much slower than real time the file plays (8 for 240 fps written at 30).
    public let factor: Double

    public init(base: any BallFrameSource, factor: Double) {
        self.base = base
        self.factor = max(1, factor)
    }

    public func info(of url: URL) async throws -> BallVideoInfo {
        var info = try await base.info(of: url)
        info.fps *= factor
        info.durationSeconds /= factor
        return info
    }

    public func scanFrames(in url: URL, every: Int, width: Int, progress: @escaping @Sendable (Double) -> Void,
                           _ body: (ScanFrame) throws -> Void) async throws {
        let f = factor
        try await base.scanFrames(in: url, every: every, width: width, progress: progress) { frame in
            var frame = frame
            frame.time /= f
            try body(frame)
        }
    }

    public func frames(in url: URL, start: Double, duration: Double, region: PixelRect,
                       _ body: (BallFrame) throws -> Bool) async throws {
        let f = factor
        try await base.frames(in: url, start: start * f, duration: duration * f, region: region) { frame in
            var frame = frame
            frame.time /= f
            return try body(frame)
        }
    }
}

/// Presents a conformed slow-motion video to the pose engine in real time.
public struct BridgeSlowMotionPoseSource: PoseSource {
    public let base: any PoseSource
    public let factor: Double

    public init(base: any PoseSource, factor: Double) {
        self.base = base
        self.factor = max(1, factor)
    }

    public func poses(in url: URL, sampleRate: Double, progress: @escaping @Sendable (Double) -> Void) async throws -> PoseSequence {
        // `sampleRate` real frames a second is `sampleRate / factor` per second of the file.
        var seq = try await base.poses(in: url, sampleRate: sampleRate / factor, progress: progress)
        seq.frames = seq.frames.map { PoseFrame(time: $0.time / factor, people: $0.people) }
        seq.sampleRate *= factor
        seq.videoFPS *= factor
        seq.durationSeconds /= factor
        return seq
    }
}

