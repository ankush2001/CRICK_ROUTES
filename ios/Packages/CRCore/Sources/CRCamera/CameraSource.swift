import Foundation
import CRContract

/// What a camera source can do. The UI shows only what's true (docs/CAMERA_LINK.md §10).
public struct CameraCapabilities: OptionSet, Sendable, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let control = CameraCapabilities(rawValue: 1 << 0)
    public static let livePreview = CameraCapabilities(rawValue: 1 << 1)
    public static let wirelessDownload = CameraCapabilities(rawValue: 1 << 2)
    public static let importOnly = CameraCapabilities(rawValue: 1 << 3)
    public static let timeSync = CameraCapabilities(rawValue: 1 << 4)
    public static let status = CameraCapabilities(rawValue: 1 << 5)
}

/// Every way a clip can reach the analysis. Phase 1 has three; a second iPhone (phase 2) and
/// GoPro (phase 3) add their own cases with more capabilities.
public enum CameraSource: String, Codable, Sendable, CaseIterable {
    /// Recorded in the app on this phone (Capture Coach).
    case phone = "phone"
    /// Any video brought in from Photos or Files.
    case importedFile = "imported-file"
    /// A clip from the Osmo Nano, imported (the Nano has no control API: import only).
    case osmoNanoImport = "osmo-nano-import"

    public var capabilities: CameraCapabilities {
        switch self {
        case .phone: [.control, .livePreview]
        case .importedFile, .osmoNanoImport: [.importOnly]
        }
    }

    public var title: String {
        switch self {
        case .phone: "This iPhone"
        case .importedFile: "Imported video"
        case .osmoNanoImport: "Osmo Nano (import)"
        }
    }

    /// `capture.source` in the contract.
    public var contractSource: CaptureSource { self == .phone ? .phone : .importedFile }

    public static func forImport(camera: CameraModel) -> CameraSource {
        camera == .osmoNano ? .osmoNanoImport : .importedFile
    }
}

/// Everything the pipeline needs to know about where one clip came from. Saved with the session.
public struct CapturedClipInfo: Codable, Sendable, Equatable {
    public var source: CameraSource
    public var camera: CameraModel
    /// The original file name, when known.
    public var fileName: String?
    public var captureRate: CaptureRate
    public var rateSource: CaptureRateSource
    public var lensMode: LensMode

    public init(source: CameraSource, camera: CameraModel, fileName: String?, captureRate: CaptureRate,
                rateSource: CaptureRateSource, lensMode: LensMode) {
        self.source = source
        self.camera = camera
        self.fileName = fileName
        self.captureRate = captureRate
        self.rateSource = rateSource
        self.lensMode = lensMode
    }

    /// The true frames per second.
    public var recordedFPS: Double { captureRate.captureFPS }
    public var isSlowMotion: Bool { captureRate.slowMotionFactor > 1 }

    public var lensProfile: LensProfile { LensProfile.profile(for: camera, lens: lensMode) }
    public var lensNote: String? { LensModeClassifier.note(for: lensMode, camera: camera) }

    /// `input.capture` for the contract (1.3).
    public var contractCapture: CaptureInfo {
        CaptureInfo(source: source.contractSource,
                    cameraModel: camera == .unknown ? nil : camera.displayName,
                    recordedFps: recordedFPS, fileFps: captureRate.fileFPS, lensMode: lensMode)
    }

    /// One line for the check screen: "Osmo Nano · Slow motion 8× → 240 fps".
    public var summary: String {
        let fps = Int(recordedFPS.rounded())
        let name = camera == .unknown ? source.title : camera.displayName
        guard isSlowMotion else { return "\(name) · \(fps) fps" }
        let factor = Int(captureRate.slowMotionFactor.rounded())
        return "\(name) · Slow motion \(factor)× → \(fps) fps"
    }

    /// How we know the rate, in plain words, or nil when it's simply the file's own rate.
    public var rateExplanation: String? {
        switch rateSource {
        case .file: nil
        case .metadata: "Read from the file."
        case .userAnswer: "From your answer."
        case .remembered: "From your earlier answer for this camera."
        }
    }

    /// Builds the info for an imported file, given its facts and the decided rate.
    public static func imported(facts: ClipFacts, recognition: CameraRecognition, rate: CaptureRate,
                                rateSource: CaptureRateSource) -> CapturedClipInfo {
        CapturedClipInfo(source: .forImport(camera: recognition.model), camera: recognition.model,
                         fileName: facts.fileName, captureRate: rate, rateSource: rateSource,
                         lensMode: LensModeClassifier.classify(facts, camera: recognition.model))
    }
}
