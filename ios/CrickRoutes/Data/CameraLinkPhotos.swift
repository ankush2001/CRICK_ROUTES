import AVFoundation
import Foundation
import Photos
import CRCamera

/// The photo library as the import card sees it: recent videos' file names and dates, and a way
/// to copy one into the app. Behind a protocol so tests and UI tests never touch the real library.
protocol CameraClipLibrary: AnyObject {
    func access() -> ImportCardPlanner.Access
    /// Asks for Photos access (full or limited). Only called when the person turns on
    /// "Look for new camera clips".
    func requestAccess() async -> ImportCardPlanner.Access
    func recentVideos(since: Date) async -> [CameraClipCandidate]
    /// Copies the clip's original file into `folder` (the library keeps its copy).
    func export(_ clip: CameraClipCandidate, into folder: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL
}

final class PhotoKitCameraClipLibrary: CameraClipLibrary {
    func access() -> ImportCardPlanner.Access {
        Self.map(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    func requestAccess() async -> ImportCardPlanner.Access {
        Self.map(await PHPhotoLibrary.requestAuthorization(for: .readWrite))
    }

    private static func map(_ s: PHAuthorizationStatus) -> ImportCardPlanner.Access {
        switch s {
        case .authorized, .limited: .granted
        case .notDetermined: .notAsked
        default: .denied
        }
    }

    func recentVideos(since: Date) async -> [CameraClipCandidate] {
        guard access() == .granted else { return [] }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "creationDate > %@", since as NSDate)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 50
        let assets = PHAsset.fetchAssets(with: .video, options: options)
        var out: [CameraClipCandidate] = []
        assets.enumerateObjects { asset, _, _ in
            // Only the original file name and the date are read.
            guard let resource = PHAssetResource.assetResources(for: asset).first(where: { $0.type == .video }) else { return }
            out.append(CameraClipCandidate(id: asset.localIdentifier, fileName: resource.originalFilename,
                                           createdAt: asset.creationDate ?? .distantPast, durationSeconds: asset.duration))
        }
        return out
    }

    func export(_ clip: CameraClipCandidate, into folder: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [clip.id], options: nil).firstObject,
              let resource = PHAssetResource.assetResources(for: asset).first(where: { $0.type == .video }) else {
            throw CameraImportError.unreadable
        }
        let dir = folder.appendingPathComponent("camera-import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(resource.originalFilename)
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        options.progressHandler = { progress($0) }
        try await PHAssetResourceManager.default().writeData(for: resource, toFile: dest, options: options)
        return dest
    }
}

#if DEBUG
/// `-seedCameraClip` (test launches only): a library holding one new Osmo Nano-style clip, a
/// silent 30 fps movie named like a DJI file, so a UI test can go card → import → slow-motion
/// question without touching the real Photos library.
final class SeededCameraClipLibrary: CameraClipLibrary {
    static var requested: Bool {
        DataLocation.isTestLaunch && ProcessInfo.processInfo.arguments.contains("-seedCameraClip")
    }

    let clip = CameraClipCandidate(id: "seed-dji-1", fileName: "DJI_20261004101500_0001_D.MP4",
                                   createdAt: Date(), durationSeconds: 21)

    func access() -> ImportCardPlanner.Access { .granted }
    func requestAccess() async -> ImportCardPlanner.Access { .granted }
    func recentVideos(since: Date) async -> [CameraClipCandidate] { [clip] }

    func export(_ clip: CameraClipCandidate, into folder: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let dir = folder.appendingPathComponent("camera-import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(clip.fileName)
        try await SilentMovie.write(to: url, seconds: 21, fps: 30)
        progress(1)
        return url
    }
}

/// A small silent movie of one flat colour (debug seeding only).
enum SilentMovie {
    nonisolated static func write(to url: URL, seconds: Double, fps: Int32, size: Int = 96) async throws {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size, AVVideoHeightKey: size,
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        var pixels: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, size, size, kCVPixelFormatType_32BGRA, nil, &pixels)
        guard let pixels else { throw CocoaError(.fileWriteUnknown) }
        CVPixelBufferLockBaseAddress(pixels, [])
        if let base = CVPixelBufferGetBaseAddress(pixels) { memset(base, 0x5A, CVPixelBufferGetDataSize(pixels)) }
        CVPixelBufferUnlockBaseAddress(pixels, [])
        for frame in 0..<Int(seconds * Double(fps)) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
            guard adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: fps)) else {
                throw writer.error ?? CocoaError(.fileWriteUnknown)
            }
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }
}
#endif
