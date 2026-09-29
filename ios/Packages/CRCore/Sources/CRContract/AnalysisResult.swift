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
}

public struct EngineInfo: Codable, Sendable, Equatable {
    public var id: String
    public var version: String
    public var isSimulated: Bool
    public var capabilities: [Capability]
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
}

public struct Calibration: Codable, Sendable, Equatable {
    public var method: CalibrationMethod
    /// Normalised (0...1) image points: batting stumps, bowling stumps, crease off end, crease leg end.
    public var imagePoints: [[Double]]
    /// Row-major 3x3 image → pitch-metres homography.
    public var homography: [Double]
}

public struct SessionContext: Codable, Sendable, Equatable {
    public var mode: SessionMode
    public var bowlers: [Bowler]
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
}

public struct EngineMetric: Codable, Sendable, Equatable {
    public var id: String
    public var value: Double
    public var unit: String?
    public var sampleSize: Int
    public var confidence: Double
    public var evidenceDeliveryIds: [String]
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

    public struct Timing: Codable, Sendable, Equatable {
        public var start: Double
        public var release: Double?
        public var bounce: Double?
        public var contact: Double?
        public var end: Double
    }

    public struct Ball: Codable, Sendable, Equatable {
        public var pitch: Measured<PitchPoint>?
        public var speedKph: Measured<Double>?
    }

    public struct Movement: Codable, Sendable, Equatable {
        public var initial: Measured<InitialMovement>?
        public var frontFootStrideM: Measured<Double>?
        public var headStability: Measured<Double>?
        public var headOverBall: Measured<Bool>?
        public var balanceAtContact: Measured<Double>?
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
