import Foundation

/// A video in the photo library that might be a camera clip. Only the file name, date, length and
/// size are read; nothing else about the person's library (docs/CAMERA_LINK.md §17, Maya).
public struct CameraClipCandidate: Codable, Sendable, Equatable, Identifiable {
    /// The library's identifier for the video (`PHAsset.localIdentifier`).
    public var id: String
    public var fileName: String
    public var createdAt: Date
    public var durationSeconds: Double
    public var bytes: Int64?

    public init(id: String, fileName: String, createdAt: Date, durationSeconds: Double, bytes: Int64? = nil) {
        self.id = id
        self.fileName = fileName
        self.createdAt = createdAt
        self.durationSeconds = durationSeconds
        self.bytes = bytes
    }

    /// The camera the file name points to; phone clips (`IMG_…`) and anything else are `.unknown`.
    public var camera: CameraModel {
        switch CameraFileName.parse(fileName) {
        case let f? where f.brand == .dji && f.kind == .video: .djiCamera
        case let f? where f.brand == .gopro && f.kind == .video: .gopro
        default: .unknown
        }
    }
}

/// The dismissible Home card: "New Osmo Nano clip — analyse?".
public struct ImportCard: Sendable, Equatable {
    /// New camera clips, newest first.
    public var clips: [CameraClipCandidate]
    /// The camera named on the card.
    public var camera: CameraModel

    public var newest: CameraClipCandidate { clips[0] }

    public var title: String {
        clips.count == 1 ? "New \(camera.displayName) clip — analyse?"
                         : "\(clips.count) new \(camera.displayName) clips — analyse the latest?"
    }

    public var totalBytes: Int64? {
        let sizes = clips.compactMap(\.bytes)
        return sizes.count == clips.count ? sizes.reduce(0, +) : nil
    }
}

/// Decides whether the import card shows. Pure, so the rules are tested:
/// - only when the person turned on "Look for new camera clips" (opt-in) **and** Photos access was granted;
/// - only videos created after the last check;
/// - only recognised camera files (DJI, GoPro), never the phone's own clips.
public enum ImportCardPlanner {
    public enum Access: Sendable, Equatable {
        /// Full or limited (limited only sees the videos the person shared with us).
        case granted, denied, notAsked
    }

    /// - Parameter djiModel: the DJI model to name on the card. A file name alone says "DJI",
    ///   so the app passes the model it last recognised from a DJI file's metadata, if any.
    public static func card(candidates: [CameraClipCandidate], lastCheck: Date?, optedIn: Bool, access: Access,
                            djiModel: CameraModel = .djiCamera) -> ImportCard? {
        guard optedIn, access == .granted, let lastCheck else { return nil }
        let fresh = candidates
            .filter { $0.createdAt > lastCheck && $0.camera != .unknown }
            .sorted { $0.createdAt > $1.createdAt }
        guard let newest = fresh.first else { return nil }
        // One camera per card: the newest clip's. (Phase 1 assumes one camera per session; clips
        // from a second camera in the same window are left to the picker.)
        let camera = newest.camera
        let clips = fresh.filter { $0.camera == camera }
        let named = camera == .djiCamera && djiModel.isDJI ? djiModel : camera
        return ImportCard(clips: clips, camera: named)
    }

    /// When the person turns the setting on, today's clips count as new (so the net session they
    /// just filmed shows), older ones don't.
    public static func initialLastCheck(enabledAt: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: enabledAt)
    }

    /// After the card is acted on (analysed or dismissed), only clips newer than these are new.
    public static func lastCheck(after card: ImportCard, previous: Date?) -> Date {
        max(card.clips.map(\.createdAt).max() ?? .distantPast, previous ?? .distantPast)
    }
}
