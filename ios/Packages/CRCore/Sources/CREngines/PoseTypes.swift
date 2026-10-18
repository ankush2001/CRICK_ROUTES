import Foundation

// Body-pose input for the on-device engine. Pure Foundation: the Apple Vision layer
// (`CRPoseVision`) fills these in from a video, and tests build them by hand.

/// The joints Apple Vision's body-pose request reports (`VNHumanBodyPoseObservation.JointName`).
public enum PoseJoint: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable {
    case nose, leftEye, rightEye, leftEar, rightEar
    case neck, leftShoulder, rightShoulder, leftElbow, rightElbow, leftWrist, rightWrist
    case root, leftHip, rightHip, leftKnee, rightKnee, leftAnkle, rightAnkle
}

/// One detected joint in **normalised image coordinates of the upright (displayed) frame**:
/// origin top-left, `x` to the right and `y` downwards, both 0...1.
public struct PoseKeypoint: Codable, Sendable, Equatable {
    public var x: Double
    public var y: Double
    /// The detector's own confidence, 0...1.
    public var confidence: Double

    public init(x: Double, y: Double, confidence: Double) {
        self.x = x
        self.y = y
        self.confidence = confidence
    }
}

/// One person found in one frame.
public struct PosePerson: Codable, Sendable, Equatable {
    public var joints: [PoseJoint: PoseKeypoint]

    public init(joints: [PoseJoint: PoseKeypoint]) { self.joints = joints }
}

/// Everyone found in one sampled frame. An empty `people` means nobody was detected.
public struct PoseFrame: Codable, Sendable, Equatable {
    /// Seconds from the start of the video.
    public var time: Double
    public var people: [PosePerson]
    /// Striker-crop mode only: why the striker's body wasn't measured in this frame (`people` is
    /// then empty, never a guess). `nil` when the striker was visible, or in full-frame mode.
    public var gap: StrikerGap?

    public init(time: Double, people: [PosePerson], gap: StrikerGap? = nil) {
        self.time = time
        self.people = people
        self.gap = gap
    }
}

/// The pose time series for a whole video, sampled at roughly `sampleRate` frames a second.
public struct PoseSequence: Codable, Sendable, Equatable {
    public var frames: [PoseFrame]
    /// Frames per second actually analysed (the engine samples, it doesn't read every frame).
    public var sampleRate: Double
    /// The source video, as displayed (after rotation).
    public var videoFPS: Double
    public var width: Int
    public var height: Int
    public var durationSeconds: Double

    public init(frames: [PoseFrame], sampleRate: Double, videoFPS: Double, width: Int, height: Int, durationSeconds: Double) {
        self.frames = frames
        self.sampleRate = sampleRate
        self.videoFPS = videoFPS
        self.width = width
        self.height = height
        self.durationSeconds = durationSeconds
    }

    /// Width ÷ height. Normalised `x` is multiplied by this so distances are the same in both axes.
    public var aspect: Double { height > 0 ? Double(width) / Double(height) : 1 }
}

/// A 2-D point or offset in *isotropic* image units (normalised `y`; `x` scaled by the aspect ratio).
public struct PoseVector: Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) { self.x = x; self.y = y }

    public static let zero = PoseVector(x: 0, y: 0)
    public static func + (a: Self, b: Self) -> Self { .init(x: a.x + b.x, y: a.y + b.y) }
    public static func - (a: Self, b: Self) -> Self { .init(x: a.x - b.x, y: a.y - b.y) }
    public static func * (a: Self, k: Double) -> Self { .init(x: a.x * k, y: a.y * k) }
    public var length: Double { (x * x + y * y).squareRoot() }

    public static func mean(_ points: [PoseVector]) -> PoseVector? {
        guard !points.isEmpty else { return nil }
        return points.reduce(.zero, +) * (1 / Double(points.count))
    }
}
