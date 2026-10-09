import Foundation

/// Every tunable number the ball engine uses, in one place (documented in docs/ML.md).
///
/// The detector and tracker values are the Python prototype's (`ml/speed/track_ball.py`,
/// `extend_track.py`, `find_deliveries.py`), tuned on the founder's 240 fps clip filmed from
/// behind the bowler. Pixel sizes assume about 1080 px across the short side of the picture.
/// Nothing here has been validated against measured bounce points yet (that needs the
/// validation day, docs/BALL_TRACKING.md §7), so every confidence is capped.
public struct BallThresholds: Sendable, Equatable {
    // MARK: When to run
    /// Below this frame rate the ball is a long smear and the bounce falls between frames.
    public var minFPS = 120.0

    // MARK: Delivery scan (find_deliveries.py)
    public var scanEvery = 8
    public var scanWidth = 270
    public var scanBands = 16
    /// A scan pixel "changed" when it moved by more than this many grey levels.
    public var scanDelta = 30
    public var scanWindowSeconds = 0.5
    /// The prototype used 6 %; this port averages 4×4 pixel blocks (less sensor noise) and the
    /// founder's deliveries measured 4–13 %, so the scan is kept permissive: the tracker confirms.
    public var scanBottomMin = 0.035
    public var scanTopMax = 0.05
    public var scanMiddleMax = 0.08
    /// Median camera shift (scan pixels) above which the phone counts as moving.
    public var scanMaxShift = 2.0
    public var scanMergeSeconds = 3.0
    /// The ball is released within about a second of the bowler's last strides.
    public var scanTrackTail = 1.5

    // MARK: Detector (track_ball.py)
    /// Frames either side for "brighter than both neighbours" (3 at 240 fps).
    public var neighbourGap = 3
    public var differenceThreshold = 30
    public var minValue = 120
    public var maxSpread = 90
    public var minArea = 4
    public var maxArea = 1500
    public var maxElongation = 4
    public var minFill = 0.35
    public var minContrast = 40.0

    // MARK: Tracker
    public var maxTrackGap = 3
    public var minTrackLength = 15
    public var minTravelPx = 60.0
    /// The ball flies away from the camera: its first third must be this much wider than its last third.
    public var minShrink = 1.3
    /// Just after release the ball is 10–25 px across; a smaller shrinking blob is usually a shoe or a fielder.
    public var nearDiameterPx = 9.0

    // MARK: Extension and bounce (extend_track.py)
    public var extensionHorizon = 0.35
    public var extensionSearchPx = 9
    public var weakThreshold = 10.0
    public var gatePx = 4.0
    public var maxMisses = 8
    public var maxOffPath = 6
    /// Points of the track used for the image-space prediction (quadratic in time).
    public var predictionPoints = 20
    /// Off-path points after the lowest point that must climb back up the picture.
    public var bounceRisingPoints = 3

    // MARK: Length and confidence
    /// How far (pixels) the ball's centre at the bounce may be from where we put it.
    public var bouncePixelSigma = 1.0
    /// Unmodelled error in where a bounce is, metres (the lowest image point is not exactly the contact).
    public var lengthModelSigmaM = 0.10
    /// Length standard deviation (m) that still earns full confidence, and the one that earns the floor.
    public var fullConfidenceSigmaM = 0.15
    public var floorConfidenceSigmaM = 1.0
    /// Below this, a value is "not measurable" and left out.
    public var minReportConfidence = 0.3
    /// No confidence the ball pass reports (a ball's length, and its track) goes above this until
    /// the validation day (decision D5, docs/BALL_TRACKING.md §7) has measured real accuracy.
    /// It sits inside "Medium" (0.6 to under 0.8, `design/tokens.json` → `encoding.confidence`),
    /// so an unvalidated length can never show "High". Raise it only with the validation results.
    /// `LengthStrip.confidenceCap` mirrors it for results saved before this cap.
    public static let unvalidatedLengthCap = 0.75

    // MARK: Speed (speed_fit.py, docs/SPEED.md)
    /// Tracked frames needed between release and bounce for a flight fit.
    public var minSpeedFrames = 20
    /// A fit worse than this (root-mean-square pixels) is "not measurable".
    public var maxSpeedFitRmsPx = 3.0
    /// Speeds outside this are a fit gone wrong, not a bowled ball.
    public var plausibleSpeedKph: ClosedRange<Double> = 30...170
    /// Fitted vertical acceleration (m/s²): gravity minus spin lift. The founder's clip gave −7.0
    /// to −10.7; outside this the fit has found something a ball doesn't do.
    public var plausibleVerticalAccel: ClosedRange<Double> = -18.0 ... -3.0
    /// Unmodelled speed error, km/h (one standard deviation): rolling shutter, lens distortion and
    /// the calibration model. Set so the founder's clip's two calibrations (both ends vs bowler's
    /// end, 3–8 km/h apart) sit inside each other's ranges; the radar session replaces it with a
    /// measured spread (docs/SPEED.md §13).
    public var speedModelSigmaKph = 3.0
    /// When the player says which ball it is (docs/LIVE_SPEED.md §6), the "ball type" term of the
    /// range is that ball's own drag uncertainty instead of leather vs tennis: its drag ±20 %
    /// (the drag coefficient of a seamed or fuzzy ball varies with seam angle, wear and speed by
    /// about ±10–15 %, and air density with heat and altitude by about ±5 %).
    public var knownBallDragUncertainty = 0.2
    /// A 95 % half-width this tight or tighter earns full confidence (before the cap).
    public var speedFullConfidenceHalfKph = 3.0
    /// Wider than this 95 % half-width a speed is "not measurable"; at it, confidence is the floor (0.3).
    public var maxSpeedHalfWidthKph = 15.0
    /// No speed confidence goes above this until a radar-gun session (at least 30 balls, docs/SPEED.md §7,
    /// ship bar ±5 km/h on 90 % of balls) has measured real accuracy. Same value as
    /// `unvalidatedLengthCap`: inside "Medium" (0.6 to under 0.8), so an unvalidated speed never
    /// shows "High". `SpeedSummary.confidenceCap` mirrors it. Raise it only with the radar results.
    public static let unvalidatedSpeedCap = 0.75

    public init() {}

    public static let standard = BallThresholds()
}
