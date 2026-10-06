import AVFoundation
import CoreTransferable
import UIKit
import UniformTypeIdentifiers
import CRDomain

/// A movie picked from Photos, copied to a temp file (never loaded into memory).
struct PickedMovie: Transferable {
    let url: URL
    /// The name Photos handed over (often the camera's original file name, e.g. `DJI_…_D.MP4`),
    /// used to recognise camera clips.
    var originalName: String?

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { SentTransferredFile($0.url) } importing: { received in
            let dest = FileManager.default.temporaryDirectory
                .appendingPathComponent("import-\(UUID().uuidString).\(received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension)")
            try FileManager.default.copyItem(at: received.file, to: dest)
            return PickedMovie(url: dest, originalName: received.file.lastPathComponent)
        }
    }
}

enum VideoInspector {
    /// Reads duration, orientation-corrected size, frame rate and file size.
    nonisolated static func metadata(for url: URL) async throws -> VideoMetadata {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            return VideoMetadata(durationSeconds: duration, width: 0, height: 0, fps: 0, fileSizeBytes: size, hasVideoTrack: false)
        }
        let (natural, transform, fps) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let oriented = natural.applying(transform)
        return VideoMetadata(durationSeconds: duration.isFinite ? duration : 0,
                             width: Int(abs(oriented.width).rounded()), height: Int(abs(oriented.height).rounded()),
                             fps: Double(fps), fileSizeBytes: size)
    }

    nonisolated static func thumbnail(for url: URL, at seconds: Double = 1) async -> UIImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 800, height: 800)
        guard let image = try? await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image else { return nil }
        return UIImage(cgImage: image)
    }
}

extension VideoMetadata {
    var durationText: String {
        let s = Int(durationSeconds.rounded())
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
    var resolutionText: String { shortSide >= 2160 ? "4K" : "\(shortSide)p" }
    var sizeText: String { ByteCountFormatter.string(fromByteCount: fileSizeBytes, countStyle: .file) }
}
