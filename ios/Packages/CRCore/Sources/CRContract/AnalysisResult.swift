import Foundation

/// A value produced by an analytics engine, with how sure it is and where it came from.
public struct Measured<Value: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {
    public var value: Value
    /// 0...1
    public var confidence: Double
    public var source: MeasurementSource

    public init(_ value: Value, confidence: Double, source: MeasurementSource) {
        self.value = value
        self.confidence = confidence
        self.source = source
    }
}

/// Batter-frame pitch position in metres. Origin = middle stump at the batter's end,
/// `y` towards the bowler, `x` positive = OFF side for either batting hand.
public struct PitchPoint: Codable, Sendable, Equatable, Hashable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

/// Root of the engine-independent analysis contract (`analysisVersion` 1.x).
///
/// 1.0: the original contract. 1.1 (additive): `movement.frontFootStrideLegLengths`.
/// 1.2 (additive): `ball.lengthM`, `calibration.extraImagePoints`, calibration method
/// `TAP_STUMPS_BOTH_ENDS` and warnings `BOUNCE_NOT_FOUND`, `BALL_OUT_OF_FRAME`, `STUMPS_NOT_VISIBLE`.
/// 1.3 (additive): `input.capture` (`CaptureInfo`) and warning `LENS_NOT_CORRECTED`.
/// 1.3 (additive, ball speed): `ball.speedRangeKph`, `ball.speedMethod` and warning `SPEED_NOT_MEASURABLE`.
public struct AnalysisResult: Codable, Sendable, Equatable {
    public var analysisVersion: String
    public var engine: EngineInfo
    public var sessionId: String
    public var createdAt: Date
    public var status: AnalysisStatus
    public var input: VideoInput
    public var context: SessionContext
    public var overallConfidence: Double
    public var deliveries: [Delivery]
    public var metrics: [EngineMetric]?
    public var warnings: [AnalysisWarning]
    public var failure: AnalysisFailure?

    public init(analysisVersion: String, engine: EngineInfo, sessionId: String, createdAt: Date, status: AnalysisStatus,
                input: VideoInput, context: SessionContext, overallConfidence: Double, deliveries: [Delivery],
                metrics: [EngineMetric]? = nil, warnings: [AnalysisWarning], failure: AnalysisFailure? = nil) {
        self.analysisVersion = analysisVersion
        self.engine = engine
        self.sessionId = sessionId
        self.createdAt = createdAt
        self.status = status
        self.input = input
        self.context = context
        self.overallConfidence = overallConfidence
        self.deliveries = deliveries
        self.metrics = metrics
        self.warnings = warnings
        self.failure = failure
    }
}

public struct EngineInfo: Codable, Sendable, Equatable {
    public var id: String
    public var version: String
    public var isSimulated: Bool
    public var capabilities: [Capability]

    public init(id: String, version: String, isSimulated: Bool, capabilities: [Capability]) {
        self.id = id
        self.version = version
        self.isSimulated = isSimulated
        self.capabilities = capabilities
    }
}

public struct VideoInput: Codable, Sendable, Equatable {
    public var captureProfile: CaptureProfile
    public var cameraPosition: CameraPosition
    public var fps: Double
    public var width: Int
    public var height: Int
    public var durationSeconds: Double
    public var battingHand: BattingHand
    public var calibration: Calibration?
    /// Contract 1.3 (Camera Link): where the video came from, its true capture rate and lens mode.
    /// When `capture.recordedFps` is set, `fps` equals it; delivery timings stay in file seconds.
    public var capture: CaptureInfo?

    public init(captureProfile: CaptureProfile, cameraPosition: CameraPosition, fps: Double, width: Int, height: Int,
                durationSeconds: Double, battingHand: BattingHand, calibration: Calibration? = nil,
                capture: CaptureInfo? = nil) {
        self.captureProfile = captureProfile
        self.cameraPosition = cameraPosition
        self.fps = fps
        self.width = width
        self.height = height
        self.durationSeconds = durationSeconds
        self.battingHand = battingHand
        self.calibration = calibration
        self.capture = capture
    }
}

/// Contract 1.3: how a video was really captured (`input.capture`). Every field but `source` is
/// optional: an engine or app leaves out what it doesn't know.
public struct CaptureInfo: Codable, Sendable, Equatable, Hashable {
    public var source: CaptureSource
    /// "Osmo Nano", "Osmo Action", "GoPro", "iPhone"…, when recognised.
    public var cameraModel: String?
    /// The true capture rate: 240 for DJI 8× slow motion written as a 30 fps file.
    public var recordedFps: Double?
    /// The frame rate the file declares.
    public var fileFps: Double?
    public var lensMode: LensMode?

    public init(source: CaptureSource, cameraModel: String? = nil, recordedFps: Double? = nil,
                fileFps: Double? = nil, lensMode: LensMode? = nil) {
        self.source = source
        self.cameraModel = cameraModel
        self.recordedFps = recordedFps
        self.fileFps = fileFps
        self.lensMode = lensMode
    }

    /// How much slower than real time the file plays: 8 for 240 fps written at 30, else 1.
    public var slowMotionFactor: Double {
        guard let recordedFps, let fileFps, fileFps > 0, recordedFps > fileFps else { return 1 }
        return recordedFps / fileFps
    }
}

public struct Calibration: Codable, Sendable, Equatable {
    public var method: CalibrationMethod
    /// Normalised (0...1) image points: batting stumps, bowling stumps, crease off end, crease leg end.
    public var imagePoints: [[Double]]
    /// Row-major 3x3 image → pitch-metres homography.
    public var homography: [Double]
    /// Contract 1.2, `TAP_STUMPS_BOTH_ENDS` only. Normalised points at the bowler's end: bowling
    /// crease off-side end, bowling crease leg-side end, then optionally the tops of the batting
    /// and bowling middle stumps (2 or 4 points).
    public var extraImagePoints: [[Double]]?

    public init(method: CalibrationMethod, imagePoints: [[Double]], homography: [Double],
                extraImagePoints: [[Double]]? = nil) {
        self.method = method
        self.imagePoints = imagePoints
        self.homography = homography
        self.extraImagePoints = extraImagePoints
    }
}

public struct SessionContext: Codable, Sendable, Equatable {
    public var mode: SessionMode
    public var bowlers: [Bowler]

    public init(mode: SessionMode, bowlers: [Bowler]) {
        self.mode = mode
        self.bowlers = bowlers
    }
}

public struct Bowler: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String
    public var name: String?
    public var type: BowlerType
    public var arm: BowlingArm?
    public var angle: BowlingAngle?
    public var nominalSpeedKph: Double?

    public init(id: String, name: String? = nil, type: BowlerType, arm: BowlingArm? = nil,
                angle: BowlingAngle? = nil, nominalSpeedKph: Double? = nil) {
        self.id = id
        self.name = name
        self.type = type
        self.arm = arm
        self.angle = angle
        self.nominalSpeedKph = nominalSpeedKph
    }
}

public struct AnalysisWarning: Codable, Sendable, Equatable {
    public var code: WarningCode
    public var message: String
    public var affects: [Capability]?

    public init(code: WarningCode, message: String, affects: [Capability]? = nil) {
        self.code = code
        self.message = message
        self.affects = affects
    }
}

public struct AnalysisFailure: Codable, Sendable, Equatable {
    public var code: FailureCode
    public var message: String
    public var recovery: String

    public init(code: FailureCode, message: String, recovery: String) {
        self.code = code
        self.message = message
        self.recovery = recovery
    }
}

public struct EngineMetric: Codable, Sendable, Equatable {
    public var id: String
    public var value: Double
    public var unit: String?
    public var sampleSize: Int
    public var confidence: Double
    public var evidenceDeliveryIds: [String]

    public init(id: String, value: Double, unit: String? = nil, sampleSize: Int, confidence: Double,
                evidenceDeliveryIds: [String]) {
        self.id = id
        self.value = value
        self.unit = unit
        self.sampleSize = sampleSize
        self.confidence = confidence
        self.evidenceDeliveryIds = evidenceDeliveryIds
    }
}

// MARK: - Delivery

public struct Delivery: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var index: Int
    public var bowlerId: String?
    public var timing: Timing
    public var ball: Ball?
    public var movement: Movement?
    public var contact: Contact?
    public var shot: Shot?
    public var outcome: Outcome?
    public var overallConfidence: Double
    public var reviewState: ReviewState
    /// Contract 1.4: why the batter's body movement was not measured on this ball (`movement` is
    /// then omitted). Only set by engines that know, for example when the bowler hid the batter.
    public var movementGap: MovementGap?

    public init(id: String, index: Int, bowlerId: String? = nil, timing: Timing, ball: Ball? = nil,
                movement: Movement? = nil, contact: Contact? = nil, shot: Shot? = nil, outcome: Outcome? = nil,
                overallConfidence: Double, reviewState: ReviewState = .unreviewed, movementGap: MovementGap? = nil) {
        self.id = id
        self.index = index
        self.bowlerId = bowlerId
        self.timing = timing
        self.ball = ball
        self.movement = movement
        self.contact = contact
        self.shot = shot
        self.outcome = outcome
        self.overallConfidence = overallConfidence
        self.reviewState = reviewState
        self.movementGap = movementGap
    }

    public struct Timing: Codable, Sendable, Equatable {
        public var start: Double
        public var release: Double?
        public var bounce: Double?
        public var contact: Double?
        public var end: Double

        public init(start: Double, release: Double? = nil, bounce: Double? = nil, contact: Double? = nil, end: Double) {
            self.start = start
            self.release = release
            self.bounce = bounce
            self.contact = contact
            self.end = end
        }
    }

    public struct Ball: Codable, Sendable, Equatable {
        public var pitch: Measured<PitchPoint>?
        public var speedKph: Measured<Double>?
        /// Contract 1.2: where the ball bounced, as its distance from the batter's stumps along the
        /// pitch in metres (the same as `pitch.y`). Engines that measure length but not line report
        /// this and leave `pitch` out.
        public var lengthM: Measured<Double>?
        /// Contract 1.3: the 95 % range of `speedKph`, `[low, high]` km/h. A measured (not
        /// simulated) speed always has one: the app never shows a speed without its range.
        public var speedRangeKph: [Double]?
        /// Contract 1.3: how `speedKph` was measured.
        public var speedMethod: SpeedMethod?

        public init(pitch: Measured<PitchPoint>? = nil, speedKph: Measured<Double>? = nil, lengthM: Measured<Double>? = nil,
                    speedRangeKph: [Double]? = nil, speedMethod: SpeedMethod? = nil) {
            self.pitch = pitch
            self.speedKph = speedKph
            self.lengthM = lengthM
            self.speedRangeKph = speedRangeKph
            self.speedMethod = speedMethod
        }

        /// `speedRangeKph` as a range, when it is well formed.
        public var speedRange: ClosedRange<Double>? {
            guard let r = speedRangeKph, r.count == 2, r[0] <= r[1] else { return nil }
            return r[0]...r[1]
        }

        /// The bounce's distance from the batter's stumps, from whichever field the engine filled.
        public var length: Measured<Double>? {
            lengthM ?? pitch.map { Measured($0.value.y, confidence: $0.confidence, source: $0.source) }
        }
    }

    public struct Movement: Codable, Sendable, Equatable {
        public var initial: Measured<InitialMovement>?
        public var frontFootStrideM: Measured<Double>?
        /// Contract 1.1: front-foot stride as a multiple of the batter's own leg length (hip to
        /// ankle). Needs no calibration, so a pose-only engine can report it.
        public var frontFootStrideLegLengths: Measured<Double>?
        public var headStability: Measured<Double>?
        public var headOverBall: Measured<Bool>?
        public var balanceAtContact: Measured<Double>?

        public init(initial: Measured<InitialMovement>? = nil, frontFootStrideM: Measured<Double>? = nil,
                    frontFootStrideLegLengths: Measured<Double>? = nil, headStability: Measured<Double>? = nil,
                    headOverBall: Measured<Bool>? = nil, balanceAtContact: Measured<Double>? = nil) {
            self.initial = initial
            self.frontFootStrideM = frontFootStrideM
            self.frontFootStrideLegLengths = frontFootStrideLegLengths
            self.headStability = headStability
            self.headOverBall = headOverBall
            self.balanceAtContact = balanceAtContact
        }

        /// True when nothing was measured (an engine then omits `movement`).
        public var isEmpty: Bool {
            initial == nil && frontFootStrideM == nil && frontFootStrideLegLengths == nil
                && headStability == nil && headOverBall == nil && balanceAtContact == nil
        }
    }

    public struct Contact: Codable, Sendable, Equatable {
        public var timing: Measured<ContactTiming>?
        public var point: Measured<ContactPoint>?
        public var quality: Measured<ContactQuality>?
    }

    public struct Shot: Codable, Sendable, Equatable {
        public var type: Measured<ShotType>?
        public var directionDeg: Measured<Double>?
    }

    public struct Outcome: Codable, Sendable, Equatable {
        public var runs: Measured<Int>?
        public var dismissal: Measured<Dismissal>?
    }
}

// MARK: - Decoding

public enum ContractError: Error, Equatable, Sendable {
    /// The result was produced for a contract major version this build cannot read.
    case unsupportedVersion(String)
}

extension AnalysisResult {
    public static let supportedMajorVersion = 1
    /// The newest version this build writes. Older 1.x results still decode unchanged.
    public static let currentVersion = "1.4"

    public static func decode(from data: Data) throws -> AnalysisResult {
        let result = try makeDecoder().decode(AnalysisResult.self, from: data)
        let major = result.analysisVersion.split(separator: ".").first.flatMap { Int($0) }
        guard major == supportedMajorVersion else {
            throw ContractError.unsupportedVersion(result.analysisVersion)
        }
        return result
    }

    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    public func bowler(for delivery: Delivery) -> Bowler? {
        guard let id = delivery.bowlerId else { return nil }
        return context.bowlers.first { $0.id == id }
    }
}
