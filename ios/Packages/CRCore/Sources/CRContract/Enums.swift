// Raw values match contract/schema/analysis-result.schema.json exactly.

public enum MeasurementSource: String, ContractEnum {
    case measured = "MEASURED"
    case estimated = "ESTIMATED"
    case userLabeled = "USER_LABELED"
    case simulated = "SIMULATED"
    case unknown = "UNKNOWN"
}

public enum AnalysisStatus: String, ContractEnum {
    case uploaded = "UPLOADED"
    case queued = "QUEUED"
    case processing = "PROCESSING"
    case partiallyAnalyzed = "PARTIALLY_ANALYZED"
    case completed = "COMPLETED"
    case failed = "FAILED"
    case lowConfidence = "LOW_CONFIDENCE"
    case insufficientData = "INSUFFICIENT_DATA"
    case unknown = "UNKNOWN"
}

public enum Capability: String, ContractEnum {
    case deliverySegmentation = "DELIVERY_SEGMENTATION"
    case pitchLocation = "PITCH_LOCATION"
    case ballSpeed = "BALL_SPEED"
    case pose = "POSE"
    case shotClassification = "SHOT_CLASSIFICATION"
    case contactAnalysis = "CONTACT_ANALYSIS"
    case outcome = "OUTCOME"
    case unknown = "UNKNOWN"
}

public enum CaptureProfile: String, ContractEnum {
    case tripodNets = "TRIPOD_NETS"
    case handheld = "HANDHELD"
    case highFPS = "HIGH_FPS"
    case broadcast = "BROADCAST"
    case unknown = "UNKNOWN"
}

public enum CameraPosition: String, ContractEnum {
    case sideOnOff = "SIDE_ON_OFF"
    case sideOnLeg = "SIDE_ON_LEG"
    case behindBowler = "BEHIND_BOWLER"
    case behindBatter = "BEHIND_BATTER"
    case unknown = "UNKNOWN"
}

public enum BattingHand: String, ContractEnum {
    case right = "RIGHT"
    case left = "LEFT"
    case unknown = "UNKNOWN"
}

public enum SessionMode: String, ContractEnum {
    case nets = "NETS"
    case bowlingMachine = "BOWLING_MACHINE"
    case match = "MATCH"
    case unknown = "UNKNOWN"
}

public enum BowlerType: String, ContractEnum {
    case pace = "PACE"
    case spin = "SPIN"
    case machine = "MACHINE"
    case unknown = "UNKNOWN"
}

public enum BowlingArm: String, ContractEnum {
    case right = "RIGHT"
    case left = "LEFT"
    case unknown = "UNKNOWN"
}

public enum BowlingAngle: String, ContractEnum {
    case over = "OVER"
    case around = "AROUND"
    case unknown = "UNKNOWN"
}

public enum CalibrationMethod: String, ContractEnum {
    case tap4Point = "TAP_4PT"
    case autoStumps = "AUTO_STUMPS"
    /// Contract 1.2: stump bases and popping-crease ends tapped at both ends of the pitch.
    case tapStumpsBothEnds = "TAP_STUMPS_BOTH_ENDS"
    case unknown = "UNKNOWN"
}

public enum WarningCode: String, ContractEnum {
    case simulatedData = "SIMULATED_DATA"
    case lowFPS = "LOW_FPS"
    case cameraMoving = "CAMERA_MOVING"
    case noCalibration = "NO_CALIBRATION"
    case multipleBatters = "MULTIPLE_BATTERS"
    case ballNotDetected = "BALL_NOT_DETECTED"
    case poorLighting = "POOR_LIGHTING"
    case insufficientDeliveries = "INSUFFICIENT_DELIVERIES"
    case lowResolution = "LOW_RESOLUTION"
    /// Contract 1.2: the ball was tracked but no bounce was seen, so its length is not measurable.
    case bounceNotFound = "BOUNCE_NOT_FOUND"
    /// Contract 1.2: the ball left the picture before it bounced.
    case ballOutOfFrame = "BALL_OUT_OF_FRAME"
    /// Contract 1.2: the stumps or creases at one end couldn't be used, so the pitch isn't calibrated.
    case stumpsNotVisible = "STUMPS_NOT_VISIBLE"
    /// Contract 1.3: filmed with a wide lens and no validated lens profile, so length is not measurable.
    case lensNotCorrected = "LENS_NOT_CORRECTED"
    /// Contract 1.3: the named balls (or the whole video) have no speed; the message says why.
    case speedNotMeasurable = "SPEED_NOT_MEASURABLE"
    /// Contract 1.4: on the named balls the batter's body couldn't be followed (hidden by the
    /// bowler, or too far from the camera); each ball's `movementGap` says which.
    case batterNotVisible = "BATTER_NOT_VISIBLE"
    case unknown = "UNKNOWN"
}

/// Contract 1.3 `capture.source`: recorded in the app on this phone, or brought in as a file.
public enum CaptureSource: String, ContractEnum {
    case phone = "PHONE"
    case importedFile = "IMPORT"
    case unknown = "UNKNOWN"
}

/// Contract 1.3 `capture.lensMode`. `standard` is a camera-corrected view (DJI Dewarp, GoPro
/// Linear) or a phone lens: close enough to a pinhole camera for the pitch calibration.
public enum LensMode: String, ContractEnum {
    case standard = "STANDARD"
    case wide = "WIDE"
    case unknown = "UNKNOWN"
}

/// Contract 1.3 `ball.speedMethod`: how a speed was measured.
public enum SpeedMethod: String, ContractEnum {
    /// Behind the bowler: a flight fit from release to the bounce, anchored by the bounce on the
    /// calibrated pitch (docs/SPEED.md §2).
    case bounceFit = "BOUNCE_FIT"
    /// Side-on: the time the ball takes to cross a known stretch of pitch (designed, not built yet).
    case sideOnTiming = "SIDE_ON_TIMING"
    case unknown = "UNKNOWN"
}

public enum FailureCode: String, ContractEnum {
    case unsupportedVideo = "UNSUPPORTED_VIDEO"
    case corruptVideo = "CORRUPT_VIDEO"
    case noBatterDetected = "NO_BATTER_DETECTED"
    case noDeliveriesDetected = "NO_DELIVERIES_DETECTED"
    case processingError = "PROCESSING_ERROR"
    case timeout = "TIMEOUT"
    case unknown = "UNKNOWN"
}

public enum InitialMovement: String, ContractEnum {
    case forward = "FORWARD"
    case back = "BACK"
    case across = "ACROSS"
    case none = "NONE"
    case unknown = "UNKNOWN"
}

public enum ContactTiming: String, ContractEnum {
    case early = "EARLY"
    case onTime = "ON_TIME"
    case late = "LATE"
    case missed = "MISSED"
    case unknown = "UNKNOWN"
}

public enum ContactPoint: String, ContractEnum {
    case inFront = "IN_FRONT"
    case underEyes = "UNDER_EYES"
    case behind = "BEHIND"
    case unknown = "UNKNOWN"
}

public enum ContactQuality: String, ContractEnum {
    case middled = "MIDDLED"
    case thickEdge = "THICK_EDGE"
    case thinEdge = "THIN_EDGE"
    case beaten = "BEATEN"
    case pads = "PADS"
    case noContact = "NO_CONTACT"
    case unknown = "UNKNOWN"
}

public enum ShotType: String, ContractEnum {
    case leave = "LEAVE"
    case forwardDefence = "FORWARD_DEFENCE"
    case backDefence = "BACK_DEFENCE"
    case coverDrive = "COVER_DRIVE"
    case straightDrive = "STRAIGHT_DRIVE"
    case onDrive = "ON_DRIVE"
    case squareDrive = "SQUARE_DRIVE"
    case backFootPunch = "BACK_FOOT_PUNCH"
    case cut = "CUT"
    case lateCut = "LATE_CUT"
    case pull = "PULL"
    case hook = "HOOK"
    case flick = "FLICK"
    case glance = "GLANCE"
    case sweep = "SWEEP"
    case reverseSweep = "REVERSE_SWEEP"
    case loftedDrive = "LOFTED_DRIVE"
    case other = "OTHER"
    case unknown = "UNKNOWN"
}

public enum Dismissal: String, ContractEnum {
    case none = "NONE"
    case bowled = "BOWLED"
    case caught = "CAUGHT"
    case lbw = "LBW"
    case stumped = "STUMPED"
    case runOut = "RUN_OUT"
    case other = "OTHER"
    case unknown = "UNKNOWN"
}

public enum ReviewState: String, ContractEnum {
    case unreviewed = "UNREVIEWED"
    case confirmed = "CONFIRMED"
    case corrected = "CORRECTED"
    case rejected = "REJECTED"
    case unknown = "UNKNOWN"
}

/// Contract 1.4: why a ball has no body-movement measurements (`deliveries[].movementGap`).
public enum MovementGap: String, ContractEnum {
    /// Someone nearer the camera (usually the bowler) covered the batter around the release.
    case batterHidden = "BATTER_HIDDEN"
    /// The batter was too small in the video, even zoomed in, for body tracking.
    case batterTooFar = "BATTER_TOO_FAR"
    /// The batter wasn't found at the crease around this ball.
    case batterNotFound = "BATTER_NOT_FOUND"
    case unknown = "UNKNOWN"
}
