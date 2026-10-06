import Foundation

/// The cameras Camera Link knows by name. Brand names are used only to say which camera a clip
/// came from (docs/CAMERA_LINK.md F8): no logos, no product photos.
public enum CameraModel: String, Codable, Sendable, CaseIterable {
    case osmoNano = "dji.osmo-nano"
    case osmoAction = "dji.osmo-action"
    /// A DJI file whose model we couldn't read (the file name alone doesn't say which camera).
    case djiCamera = "dji.camera"
    case gopro = "gopro"
    case iPhone = "apple.iphone"
    case unknown = "unknown"

    public var displayName: String {
        switch self {
        case .osmoNano: "Osmo Nano"
        case .osmoAction: "Osmo Action"
        case .djiCamera: "DJI camera"
        case .gopro: "GoPro"
        case .iPhone: "iPhone"
        case .unknown: "Camera"
        }
    }

    public var isDJI: Bool { self == .osmoNano || self == .osmoAction || self == .djiCamera }
    /// An action camera: slow motion and lens modes need checking.
    public var isActionCamera: Bool { isDJI || self == .gopro }
}

/// What the app could read from a video file, for recognising the camera and its capture rate.
/// The app fills it from AVFoundation (`CameraClipInspector`); tests build it by hand.
public struct ClipFacts: Sendable, Equatable {
    /// The original file name (Files picker, or `PHAssetResource.originalFilename`), if known.
    public var fileName: String?
    /// QuickTime / MP4 metadata: make, model and software, as written by the camera.
    public var make: String?
    public var model: String?
    public var software: String?
    /// Any other metadata text worth searching (for example a field-of-view or encoder note).
    public var otherMetadata: [String]
    /// Frames per second the file declares (`nominalFrameRate`).
    public var fileFPS: Double
    public var hasAudio: Bool
    /// A timed-metadata track besides video and audio (DJI writes gyro data only in Wide with EIS off).
    public var hasTimedMetadataTrack: Bool
    public var width: Int
    public var height: Int
    public var durationSeconds: Double
    /// A capture rate written in the metadata (for example 240 when the file plays at 30), if any.
    public var captureFPSHint: Double?

    public init(fileName: String? = nil, make: String? = nil, model: String? = nil, software: String? = nil,
                otherMetadata: [String] = [], fileFPS: Double, hasAudio: Bool, hasTimedMetadataTrack: Bool = false,
                width: Int = 1920, height: Int = 1080, durationSeconds: Double = 60, captureFPSHint: Double? = nil) {
        self.fileName = fileName
        self.make = make
        self.model = model
        self.software = software
        self.otherMetadata = otherMetadata
        self.fileFPS = fileFPS
        self.hasAudio = hasAudio
        self.hasTimedMetadataTrack = hasTimedMetadataTrack
        self.width = width
        self.height = height
        self.durationSeconds = durationSeconds
        self.captureFPSHint = captureFPSHint
    }

    /// Every metadata text, lower-cased, for searching.
    var metadataText: String {
        ([make, model, software].compactMap { $0 } + otherMetadata).joined(separator: " | ").lowercased()
    }
}

/// Which camera made a clip, and how we know.
public struct CameraRecognition: Sendable, Equatable {
    public enum Evidence: String, Sendable, Equatable {
        case metadata, fileName, none
    }

    public var model: CameraModel
    public var evidence: Evidence
    /// The parsed file name, when it follows a camera pattern.
    public var fileName: CameraFileName?

    public var isRecognised: Bool { model != .unknown }
}

public enum CameraRecognizer {
    /// Recognises the camera from metadata first (it can name the model), then the file name
    /// (it can only name the brand). A plain phone or unknown file stays `.unknown`, so it goes
    /// through the ordinary import with no camera questions.
    public static func recognize(_ facts: ClipFacts) -> CameraRecognition {
        let parsed = facts.fileName.flatMap(CameraFileName.parse)
        if let model = model(fromMetadata: facts) {
            // A DJI file name with metadata that only says "DJI" keeps the brand-level model.
            return CameraRecognition(model: model, evidence: .metadata, fileName: parsed)
        }
        switch parsed?.brand {
        case .dji: return CameraRecognition(model: .djiCamera, evidence: .fileName, fileName: parsed)
        case .gopro: return CameraRecognition(model: .gopro, evidence: .fileName, fileName: parsed)
        case nil: return CameraRecognition(model: .unknown, evidence: .none, fileName: nil)
        }
    }

    /// The model named in the metadata, or nil when it names none we know.
    static func model(fromMetadata facts: ClipFacts) -> CameraModel? {
        let text = facts.metadataText
        guard !text.isEmpty else { return nil }
        let squashed = text.replacingOccurrences(of: " ", with: "")
        if squashed.contains("osmonano") { return .osmoNano }
        if squashed.contains("osmoaction") { return .osmoAction }
        if text.contains("gopro") || (facts.make ?? "").lowercased().contains("gopro") { return .gopro }
        let make = (facts.make ?? "").lowercased()
        if make.contains("apple") || (facts.model ?? "").lowercased().contains("iphone") { return .iPhone }
        if make.contains("dji") || text.contains("dji") { return .djiCamera }
        return nil
    }
}
