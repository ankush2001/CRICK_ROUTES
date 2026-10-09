import Foundation
import CRContract

/// What the app knows about the video and session before analysis starts.
public struct AnalysisContext: Sendable, Equatable {
    public var sessionId: String
    public var mode: SessionMode
    public var battingHand: BattingHand
    public var captureProfile: CaptureProfile
    public var cameraPosition: CameraPosition
    public var bowlers: [Bowler]
    public var calibration: Calibration?
    /// Read from the file before upload; `nil` when unknown (e.g. demo sessions).
    public var video: VideoMetadata?
    /// Contract 1.3 (Camera Link): the camera, true capture rate and lens mode, when known.
    /// For conformed slow motion, `video.fps` is already the true rate and `video.durationSeconds`
    /// the file's own duration; engines convert to real time with `capture.slowMotionFactor`.
    public var capture: CaptureInfo?
    /// The ball being bowled, for the speed fit (docs/LIVE_SPEED.md §6); `nil` = not sure.
    /// Not in the contract: set by the app, read by the on-device engine.
    public var ballType: BallType? = nil
    /// Live mode: which stretch of the video belongs to which calibration (a recalibration after
    /// the phone moved starts a new one; a segment without a calibration is a stretch after a
    /// move). Empty: `calibration` applies to the whole video, as before.
    public var calibrationSegments: [CalibrationSegment] = []

    public init(sessionId: String, mode: SessionMode, battingHand: BattingHand, captureProfile: CaptureProfile,
                cameraPosition: CameraPosition, bowlers: [Bowler], calibration: Calibration? = nil,
                video: VideoMetadata? = nil, capture: CaptureInfo? = nil) {
        self.sessionId = sessionId
        self.mode = mode
        self.battingHand = battingHand
        self.captureProfile = captureProfile
        self.cameraPosition = cameraPosition
        self.bowlers = bowlers
        self.calibration = calibration
        self.video = video
        self.capture = capture
    }
}

public struct EngineDescriptor: Sendable, Equatable {
    public var id: String
    public var version: String
    public var isSimulated: Bool
    public var capabilities: Set<Capability>

    public init(id: String, version: String, isSimulated: Bool, capabilities: Set<Capability>) {
        self.id = id
        self.version = version
        self.isSimulated = isSimulated
        self.capabilities = capabilities
    }
}

public struct AnalysisJobID: Hashable, Sendable, RawRepresentable {
    public var rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}

/// The only way the app talks to analysis. Mock, on-device and cloud engines all
/// implement this; features depend on the protocol, never on a concrete engine.
public protocol AnalyticsEngine: Sendable {
    var descriptor: EngineDescriptor { get }

    /// Registers a local video file for analysis. The file is read by URL — never loaded into memory.
    func submit(videoURL: URL, context: AnalysisContext) async throws -> AnalysisJobID

    /// Progress updates until the job reaches a terminal status, then finishes.
    func progress(of job: AnalysisJobID) -> AsyncThrowingStream<AnalysisProgress, Error>

    /// The result once the job is terminal. Throws if not yet available.
    func result(of job: AnalysisJobID) async throws -> AnalysisResult

    func cancel(_ job: AnalysisJobID) async
}
