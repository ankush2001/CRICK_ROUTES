import Foundation

/// The real capture rate of a clip, which is not always the frame rate written in the file.
///
/// DJI's slow-motion modes record at 120 or 240 fps but write a file that plays at 30 fps (4× or
/// 8× slower), according to DJI forum answers for the Osmo Action range. The Osmo Nano only offers
/// 240 fps as "8× slow motion", so its 240 fps files very likely say 30 fps. **Unverified on a
/// Nano file** (founder test T1 in docs/CAMERA_LINK.md). Our engines time the ball with frame
/// timestamps, so a conformed file must be scaled back, or every speed and bounce time is 8× wrong.
public struct CaptureRate: Equatable, Sendable, Codable {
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

    /// Converts real elapsed time to the file's own timeline (for seeking and cutting).
    public func fileSeconds(fromRealSeconds t: Double) -> Double { t * slowMotionFactor }
}

/// The one question we ask when a camera file doesn't say: "Was this filmed in slow motion?"
public enum SlowMotionAnswer: String, Codable, Sendable, CaseIterable, Identifiable {
    case eightTimes = "8x"
    case fourTimes = "4x"
    case normal = "1x"
    /// Treated as normal speed and never remembered; the pitch map then says the frame rate is too low.
    case notSure = "unsure"

    public var id: String { rawValue }

    public var factor: Double {
        switch self {
        case .eightTimes: 8
        case .fourTimes: 4
        case .normal, .notSure: 1
        }
    }

    /// Button title in the prompt.
    public var title: String {
        switch self {
        case .eightTimes: "Slow motion 8×"
        case .fourTimes: "Slow motion 4×"
        case .normal: "Normal speed"
        case .notSure: "Not sure"
        }
    }

    /// Only a definite answer is remembered for the next clip from the same camera.
    public var isRememberable: Bool { self != .notSure }

    /// The answer closest to a factor (for showing a known rate in the same terms).
    public static func closest(to factor: Double) -> SlowMotionAnswer {
        factor >= 6 ? .eightTimes : factor >= 3 ? .fourTimes : .normal
    }
}

/// How we know a clip's capture rate. Saved with the session, so a result can say so.
public enum CaptureRateSource: String, Codable, Sendable {
    /// The file's own frame rate is the real one (normal video, phone slow motion, GoPro).
    case file
    /// The camera wrote the true rate in the file's metadata.
    case metadata
    /// The person answered the slow-motion question for this clip.
    case userAnswer
    /// An earlier answer for the same camera, applied again (shown on the check screen with "Change").
    case remembered
}

/// What the import screen should do about the capture rate.
public enum CaptureRateDecision: Equatable, Sendable {
    case known(CaptureRate, CaptureRateSource)
    /// We can't tell: ask the slow-motion question once.
    case ask(fileFPS: Double)
}

public enum CaptureRateResolver {
    /// Conformed slow motion plays at these rates (DJI: 30; PAL regions may use 25; unverified).
    static func isConformedPlaybackRate(_ fps: Double) -> Bool {
        [24.0, 25.0, 30.0].contains { abs(fps - $0) < 0.6 } || abs(fps - 23.976) < 0.05 || abs(fps - 29.97) < 0.05
    }

    /// Decides the capture rate from the file, or asks.
    ///
    /// 1. A capture rate in the metadata wins.
    /// 2. Anything but a DJI camera: the file's rate is real (phones and GoPro write 120/240 fps files).
    /// 3. DJI at 48–60 fps or above: normal video, real time.
    /// 4. DJI at 24–30 fps with sound: normal video (slow-motion clips are expected to be silent; T1).
    /// 5. DJI at 24–30 fps, silent: an earlier answer for this camera, else ask.
    public static func resolve(_ facts: ClipFacts, camera: CameraModel, remembered: SlowMotionAnswer?) -> CaptureRateDecision {
        let fps = facts.fileFPS
        if let hint = facts.captureFPSHint, fps > 0, hint > fps * 1.5 {
            return .known(CaptureRate(fileFPS: fps, slowMotionFactor: snap(hint / fps)), .metadata)
        }
        guard camera.isDJI, isConformedPlaybackRate(fps) else { return .known(CaptureRate(fileFPS: fps), .file) }
        if facts.hasAudio { return .known(CaptureRate(fileFPS: fps), .file) }
        if let remembered, remembered.isRememberable {
            return .known(CaptureRate(fileFPS: fps, slowMotionFactor: remembered.factor), .remembered)
        }
        return .ask(fileFPS: fps)
    }

    /// The rate after the person answered the question.
    public static func rate(fileFPS: Double, answer: SlowMotionAnswer) -> CaptureRate {
        CaptureRate(fileFPS: fileFPS, slowMotionFactor: answer.factor)
    }

    /// A capture rate written as text in the metadata ("240fps", "120 FPS"), if any of the texts
    /// has one of 100 fps or more. Whether DJI writes one at all is unknown until T1.
    public static func fpsHint(in texts: [String]) -> Double? {
        let pattern = /(?i)\b(\d{3})(?:\.\d+)?\s?fps\b/
        for text in texts {
            if let m = text.firstMatch(of: pattern), let fps = Double(m.1), fps >= 100, fps <= 1000 { return fps }
        }
        return nil
    }

    /// Snaps a measured factor to DJI's 4× or 8× when it's within 10 %; otherwise keeps it.
    static func snap(_ factor: Double) -> Double {
        for f in [4.0, 8.0] where abs(factor - f) / f < 0.1 { return f }
        return factor
    }
}

/// Answers to the slow-motion question, remembered per camera (Me › Settings can forget them).
public struct SlowMotionMemory: Codable, Sendable, Equatable {
    public private(set) var answers: [String: SlowMotionAnswer]

    public init(answers: [String: SlowMotionAnswer] = [:]) { self.answers = answers }

    public func answer(for camera: CameraModel) -> SlowMotionAnswer? { answers[camera.rawValue] }

    /// Remembers a definite answer; "Not sure" leaves the memory unchanged.
    public mutating func remember(_ answer: SlowMotionAnswer, for camera: CameraModel) {
        guard answer.isRememberable, camera != .unknown else { return }
        answers[camera.rawValue] = answer
    }

    public mutating func forget(_ camera: CameraModel) { answers[camera.rawValue] = nil }
}
