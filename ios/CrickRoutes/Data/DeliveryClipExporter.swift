import AVFoundation
import Foundation
import CRCamera

/// "Keep only the deliveries" (docs/CAMERA_LINK.md §7 S6): writes one short clip per planned
/// segment (`DeliveryCutPlanner`), passthrough with no re-encode. The original is never touched:
/// deleting it is a separate step the person must confirm (UI not built yet; see CAMERA_LINK.md §20).
enum DeliveryClipExporter {
    enum ExportError: Error, Equatable { case cannotExport, failed(Int) }

    /// - Returns: the clip files, in segment order, named `<baseName>-01.mov`, `-02`…
    nonisolated static func export(videoAt source: URL, plan: DeliveryCutPlan, into folder: URL,
                                   baseName: String = "delivery") async throws -> [URL] {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let asset = AVURLAsset(url: source)
        var out: [URL] = []
        for (i, segment) in plan.segments.enumerated() {
            let url = folder.appendingPathComponent(String(format: "%@-%02d.mov", baseName, i + 1))
            try? FileManager.default.removeItem(at: url)
            guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
                throw ExportError.cannotExport
            }
            session.timeRange = CMTimeRange(start: CMTime(seconds: segment.start, preferredTimescale: 600),
                                            end: CMTime(seconds: segment.end, preferredTimescale: 600))
            do {
                try await session.export(to: url, as: .mov)
            } catch {
                throw ExportError.failed(i)
            }
            out.append(url)
        }
        return out
    }

    /// "Frees about 3.5 GB" for the confirmation, from the plan and the original's size.
    nonisolated static func savingText(plan: DeliveryCutPlan, originalBytes: Int64) -> String {
        let saved = plan.estimatedSavedBytes(originalBytes: originalBytes)
        return "Keeps \(plan.segments.count) \(plan.segments.count == 1 ? "clip" : "clips") and frees about \(ByteCountFormatter.string(fromByteCount: saved, countStyle: .file))"
    }
}
