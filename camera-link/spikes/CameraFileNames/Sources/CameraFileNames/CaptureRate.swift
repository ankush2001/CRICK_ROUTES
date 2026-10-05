import Foundation

/// The real capture rate of a clip, which is not always the frame rate written in the file.
///
/// DJI's slow-motion modes record at 120 or 240 fps but write a file that plays at 30 fps (4× or
/// 8× slower), according to DJI forum answers for the Osmo Action range. The Osmo Nano only offers
/// 240 fps as "8× slow motion", so its 240 fps files very likely say 30 fps. **Unverified on a
/// Nano file** (founder test T1 in docs/CAMERA_LINK.md). Our engines time the ball with frame
/// timestamps, so a conformed file must be scaled back, or every speed and bounce time is 8× wrong.
public struct CaptureRate: Equatable, Sendable {
    /// Frames per second as the file declares them (AVAsset `nominalFrameRate`).
    public var fileFPS: Double
    /// How much slower than real time the file plays (1 for normal video, 4 or 8 for DJI slow-mo).
    public var slowMotionFactor: Double

    public init(fileFPS: Double, slowMotionFactor: Double = 1) {
        self.fileFPS = fileFPS
        self.slowMotionFactor = max(1, slowMotionFactor)
    }

    /// Frames per second of real time: 30 fps × 8 = 240 fps.
    public var captureFPS: Double { fileFPS * slowMotionFactor }

    /// Converts a time in the file's own timeline to real elapsed time.
    public func realSeconds(fromFileSeconds t: Double) -> Double { t / slowMotionFactor }

    /// A guess at the slow-motion factor from facts the import screen can read, for a file whose
    /// name says it came from a DJI camera. Returns nil when we can't tell; the app then asks the
    /// user ("Was this filmed in Slow Motion?") instead of guessing.
    ///
    /// - fileFPS: the declared frame rate.
    /// - hasAudio: DJI slow-motion clips are expected to have no audio track (to verify, T1).
    public static func djiSlowMotionFactor(fileFPS: Double, hasAudio: Bool) -> Double? {
        let isThirty = abs(fileFPS - 30) < 0.5 || abs(fileFPS - 29.97) < 0.05
        // Normal video mode writes the rate that was set (24–60 on the Nano), so it is real time.
        guard isThirty else { return 1 }
        // 30 fps with sound is ordinary video; 30 fps without sound may be 4× or 8× slow motion.
        return hasAudio ? 1 : nil
    }
}
