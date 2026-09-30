import Foundation

/// Every tunable number the on-device pose engine uses, in one place (documented in docs/ML.md).
///
/// Distances are in the batter's own body units (leg lengths or torso lengths), never pixels,
/// so they don't depend on how far away the camera was. Nothing here has been validated against
/// labelled clips yet: that is the evaluation set's job (docs/ML.md, idea #1), and until then
/// every confidence is capped at `unvalidatedConfidenceCap`.
public struct PoseThresholds: Sendable, Equatable {
    // MARK: Input quality
    /// Joints the detector is less sure of than this are treated as missing.
    public var minJointConfidence = 0.3
    /// Gaps of up to this many samples are filled by linear interpolation; longer gaps stay missing.
    public var maxInterpolationGap = 2
    /// The batter must be found in at least this share of sampled frames, or the video fails.
    public var minBatterPresence = 0.05
    /// A person further than this from the batter's usual position (isotropic image units) is someone else.
    public var trackGate = 0.3

    // MARK: Delivery segmentation
    /// Below this body activity (leg lengths per second) the batter counts as still, in their stance.
    public var stillActivity = 0.45
    /// Above this the batter is clearly moving: a shot, a leave with a big stride, a walk.
    public var burstActivity = 1.0
    /// A stance must last this long to count as waiting for a ball.
    public var minStanceSeconds = 0.6
    /// The burst must start within this long after the stance ends.
    public var burstSearchSeconds = 1.5
    /// The longest response (movement into and through the shot) we look at.
    public var maxResponseSeconds = 2.5
    /// How much video before the first movement a delivery includes (for playback).
    public var preRollSeconds = 2.0
    /// How much video after the response a delivery includes.
    public var postRollSeconds = 0.8

    // MARK: Metrics
    /// The stance position is the average over this long before the first movement.
    public var stanceReferenceSeconds = 0.4
    /// A foot must move this far (leg lengths, along the pitch) to count as a forward or back movement.
    public var moveLegLengths = 0.12
    /// Feet that move less than this are "no movement".
    public var stillFeetLegLengths = 0.05
    /// Head movement (relative to the hips, torso lengths) that scores 0 for head stability.
    public var headLimitTorsoLengths = 0.5
    /// How far the upper body's centre can be outside the feet (leg lengths) before balance scores 0.
    public var balanceLimitLegLengths = 0.3
    /// How long after the shot moment balance is judged over.
    public var balanceWindowSeconds = 0.3
    /// A metric needs at least this many sampled frames in its window.
    public var minFramesPerWindow = 4

    // MARK: Confidence
    /// Below this, a value is "not measurable" and left out.
    public var minReportConfidence = 0.3
    /// No confidence goes above this until the evaluation set has measured real accuracy.
    public var unvalidatedConfidenceCap = 0.8
    /// Direction to the bowler guessed from the head's turn, not from the camera position the user gave.
    public var inferredDirectionFactor = 0.7
    /// The user said the camera was handheld: movement is mixed with camera shake.
    public var handheldFactor = 0.6
    /// Broadcast clips: cuts, zooms and small batters.
    public var broadcastFactor = 0.5

    public init() {}

    public static let standard = PoseThresholds()
}
