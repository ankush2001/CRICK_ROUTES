import Foundation
import CRContract

/// One short clip to keep, in the file's own seconds (what an export or a seek uses).
public struct ClipSegment: Equatable, Sendable, Codable {
    public var start: Double
    public var end: Double
    /// The deliveries inside it (more than one when balls are close together).
    public var deliveryIDs: [String]

    public init(start: Double, end: Double, deliveryIDs: [String]) {
        self.start = start
        self.end = end
        self.deliveryIDs = deliveryIDs
    }

    public var duration: Double { end - start }
}

/// "Keep only the deliveries": which parts of a long clip to keep, and how much space it frees.
public struct DeliveryCutPlan: Equatable, Sendable {
    public var segments: [ClipSegment]
    /// Length of the original file, in file seconds.
    public var originalSeconds: Double

    public init(segments: [ClipSegment], originalSeconds: Double) {
        self.segments = segments
        self.originalSeconds = originalSeconds
    }

    public var keptSeconds: Double { segments.reduce(0) { $0 + $1.duration } }
    public var keptFraction: Double { originalSeconds > 0 ? min(1, keptSeconds / originalSeconds) : 0 }

    /// Bytes freed by keeping only the segments instead of the whole file, assuming an even
    /// bitrate (passthrough export, no re-encode). An estimate, shown as "about".
    public func estimatedSavedBytes(originalBytes: Int64) -> Int64 {
        Int64((Double(originalBytes) * (1 - keptFraction)).rounded())
    }
}

/// Plans the cut from the engine's delivery times. Pure: the app's exporter only copies the
/// planned ranges (`AVAssetExportSession` passthrough).
public enum DeliveryCutPlanner {
    /// Real seconds kept before the release (the run-up's last strides).
    public static let secondsBeforeRelease = 1.0
    /// Real seconds kept after the release: the ball reaches the batter within about a second.
    public static let secondsAfterRelease = 2.0
    /// Real seconds kept after the bounce, when one was seen (the shot).
    public static let secondsAfterBounce = 1.5
    /// Segments closer than this (file seconds) are joined into one clip.
    public static let joinGap = 0.25

    /// - Parameters:
    ///   - deliveries: the analysis result's deliveries; timings are in file seconds.
    ///   - fileDuration: the original file's duration, in file seconds.
    ///   - slowMotionFactor: 8 for a conformed 8× slow-motion file, so the padding is real time.
    public static func plan(deliveries: [Delivery], fileDuration: Double, slowMotionFactor: Double = 1) -> DeliveryCutPlan {
        let f = max(1, slowMotionFactor)
        var raw: [ClipSegment] = deliveries.compactMap { d in
            let t = d.timing
            var start: Double, end: Double
            if let release = t.release {
                start = release - secondsBeforeRelease * f
                end = release + secondsAfterRelease * f
                if let bounce = t.bounce { end = max(end, bounce + secondsAfterBounce * f) }
                if let contact = t.contact { end = max(end, contact + secondsAfterBounce * f) }
            } else {
                // No release time (a pose-only delivery): the engine's own window.
                start = t.start
                end = t.end
            }
            start = max(0, start)
            end = min(fileDuration, end)
            return end > start ? ClipSegment(start: start, end: end, deliveryIDs: [d.id]) : nil
        }
        raw.sort { $0.start < $1.start }
        var merged: [ClipSegment] = []
        for s in raw {
            if var last = merged.last, s.start <= last.end + joinGap {
                last.end = max(last.end, s.end)
                last.deliveryIDs += s.deliveryIDs
                merged[merged.count - 1] = last
            } else {
                merged.append(s)
            }
        }
        return DeliveryCutPlan(segments: merged, originalSeconds: fileDuration)
    }
}
