import Foundation
import CRContract

/// Facts read from a video file before upload. Filled by the platform layer (AVFoundation).
public struct VideoMetadata: Sendable, Equatable, Codable {
    public var durationSeconds: Double
    public var width: Int
    public var height: Int
    public var fps: Double
    public var fileSizeBytes: Int64
    public var hasVideoTrack: Bool

    public init(durationSeconds: Double, width: Int, height: Int, fps: Double, fileSizeBytes: Int64, hasVideoTrack: Bool = true) {
        self.durationSeconds = durationSeconds
        self.width = width
        self.height = height
        self.fps = fps
        self.fileSizeBytes = fileSizeBytes
        self.hasVideoTrack = hasVideoTrack
    }

    public var isPortrait: Bool { height > width }
    /// Short side in pixels (720 for 1280×720 in either orientation).
    public var shortSide: Int { min(width, height) }
}

/// One thing worth telling the user about their video, and what it means for analysis.
public struct VideoQualityIssue: Sendable, Equatable, Identifiable {
    public enum Severity: Int, Sendable, Comparable {
        case info, warning, blocking
        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    public enum Code: String, Sendable {
        case noVideoTrack, tooShort, tooLong, lowFPS, standardFPS, highFPS, lowResolution, portrait
    }

    public var id: Code { code }
    public var code: Code
    public var severity: Severity
    public var title: String
    public var detail: String
    /// Capabilities this issue weakens (maps to the contract's warning `affects`).
    public var affects: Set<Capability>
}

public struct VideoQualityReport: Sendable, Equatable {
    public var metadata: VideoMetadata
    public var issues: [VideoQualityIssue]

    public var canAnalyse: Bool { !issues.contains { $0.severity == .blocking } }
    public var worstSeverity: VideoQualityIssue.Severity? { issues.map(\.severity).max() }
}

/// Judges whether a video can be analysed and what it will — and won't — support.
/// Thresholds follow the plan's data-availability matrix: at 30 fps a 130 km/h ball
/// moves ~1.2 m between frames, so bounce points are rough below ~100 fps.
public enum VideoQualityChecker {
    public static let minimumDuration: Double = 20
    public static let maximumDuration: Double = 90 * 60
    public static let minimumFPS: Double = 24
    public static let highFPS: Double = 100
    public static let minimumShortSide = 720

    public static func check(_ m: VideoMetadata) -> VideoQualityReport {
        var issues: [VideoQualityIssue] = []

        guard m.hasVideoTrack, m.durationSeconds > 0 else {
            issues.append(.init(code: .noVideoTrack, severity: .blocking, title: "Not a playable video",
                                detail: "We couldn't find any video in this file. Try exporting it again or pick a different clip.",
                                affects: []))
            return VideoQualityReport(metadata: m, issues: issues)
        }

        if m.durationSeconds < minimumDuration {
            issues.append(.init(code: .tooShort, severity: .blocking, title: "Too short",
                                detail: "This clip is \(Int(m.durationSeconds)) seconds. We need at least \(Int(minimumDuration)) seconds — ideally a full net session.",
                                affects: [.deliverySegmentation]))
        } else if m.durationSeconds > maximumDuration {
            issues.append(.init(code: .tooLong, severity: .blocking, title: "Too long",
                                detail: "Videos can be up to 90 minutes. Trim it or split the session into parts.",
                                affects: []))
        }

        if m.fps < minimumFPS {
            issues.append(.init(code: .lowFPS, severity: .blocking, title: "Frame rate too low",
                                detail: "Recorded at \(Int(m.fps.rounded())) fps. We need at least \(Int(minimumFPS)) fps to follow the batter.",
                                affects: [.pose, .pitchLocation, .ballSpeed]))
        } else if m.fps < highFPS {
            issues.append(.init(code: .standardFPS, severity: .warning, title: "\(Int(m.fps.rounded())) fps — pitch map will be approximate",
                                detail: "Footwork and head position work well at this frame rate, but a fast ball moves over a metre between frames, so where it pitched is an estimate. Record in slow-mo (120 or 240 fps) for a precise pitch map.",
                                affects: [.pitchLocation, .ballSpeed]))
        } else {
            issues.append(.init(code: .highFPS, severity: .info, title: "\(Int(m.fps.rounded())) fps slow-mo",
                                detail: "Great — high frame rate gives the most accurate pitch map and contact timing.",
                                affects: []))
        }

        if m.shortSide < minimumShortSide {
            issues.append(.init(code: .lowResolution, severity: .warning, title: "Low resolution",
                                detail: "\(m.width)×\(m.height) makes the ball hard to see. Record in 1080p if you can.",
                                affects: [.pitchLocation, .shotClassification]))
        }

        if m.isPortrait {
            issues.append(.init(code: .portrait, severity: .info, title: "Portrait video",
                                detail: "Landscape usually fits the whole pitch in frame. Portrait works if the batter and stumps are fully visible.",
                                affects: []))
        }

        return VideoQualityReport(metadata: m, issues: issues.sorted { $0.severity > $1.severity })
    }

    /// Best capture profile given the file and what the user said about the camera.
    public static func captureProfile(for m: VideoMetadata, onTripod: Bool) -> CaptureProfile {
        if m.fps >= highFPS && onTripod { return .highFPS }
        return onTripod ? .tripodNets : .handheld
    }
}
