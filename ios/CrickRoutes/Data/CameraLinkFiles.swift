import AVFoundation
import Foundation
import CRCamera

// Camera Link phase 1 (docs/CAMERA_LINK.md §7): reading a camera clip's facts, and copying a
// large file from a USB-C drive or SD card reader into the app without loading it into memory.

/// Reads what the camera wrote in the file, for recognising it (`CameraRecognizer`) and its
/// capture rate (`CaptureRateResolver`). Only technical metadata is read.
enum CameraClipInspector {
    nonisolated static func facts(for url: URL, fileName: String?) async -> ClipFacts {
        let asset = AVURLAsset(url: url)
        var facts = ClipFacts(fileName: fileName ?? url.lastPathComponent, fileFPS: 0, hasAudio: false)
        if let video = try? await asset.loadTracks(withMediaType: .video).first,
           let loaded = try? await video.load(.nominalFrameRate, .naturalSize, .preferredTransform) {
            let (fps, size, transform) = loaded
            let upright = size.applying(transform)
            facts.fileFPS = Double(fps)
            facts.width = Int(abs(upright.width).rounded())
            facts.height = Int(abs(upright.height).rounded())
        }
        facts.hasAudio = !((try? await asset.loadTracks(withMediaType: .audio)) ?? []).isEmpty
        facts.hasTimedMetadataTrack = !((try? await asset.loadTracks(withMediaType: .metadata)) ?? []).isEmpty
        if let d = try? await asset.load(.duration).seconds, d.isFinite { facts.durationSeconds = d }

        var other: [String] = []
        for item in (try? await asset.load(.metadata)) ?? [] {
            guard let text = try? await item.load(.stringValue), !text.isEmpty else { continue }
            let key = item.commonKey
            let id = item.identifier?.rawValue.lowercased() ?? ""
            if key == .commonKeyMake || id.hasSuffix("make") || id.hasSuffix("%a9mak") { facts.make = facts.make ?? text }
            else if key == .commonKeyModel || id.hasSuffix("model") || id.hasSuffix("%a9mod") { facts.model = facts.model ?? text }
            else if key == .commonKeySoftware || id.hasSuffix("software") || id.hasSuffix("%a9swr") { facts.software = facts.software ?? text }
            else if other.count < 40 { other.append(String(text.prefix(200))) }
        }
        facts.otherMetadata = other
        facts.captureFPSHint = CaptureRateResolver.fpsHint(in: other)
        return facts
    }
}

enum CameraImportError: Error, Equatable {
    case notEnoughSpace(needed: Int64, available: Int64)
    case unreadable
    case cancelled

    var message: String {
        switch self {
        case .notEnoughSpace(let needed, let available):
            let f = { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
            return "This clip needs \(f(needed)) and the phone has \(f(available)) free. Free up some space, then try again."
        case .unreadable:
            return "We couldn't copy that file. Check the cable or card is still connected, then try again."
        case .cancelled:
            return "Copy cancelled. The original is untouched."
        }
    }
}

/// Copies (never moves) a picked file into the app's temporary folder in chunks, with progress.
/// The original stays on the camera, card or drive.
nonisolated enum CameraClipCopier {
    static let chunkSize = 8 * 1024 * 1024
    /// Room kept free after the copy, so the analysis and the phone have space to work.
    static let spareBytes: Int64 = 500_000_000

    /// - Parameter source: a URL from the Files picker (security-scoped: access is started and stopped here).
    nonisolated static func copy(_ source: URL, into folder: URL = FileManager.default.temporaryDirectory,
                                 availableBytes: Int64? = nil,
                                 progress: @Sendable (Double) -> Void = { _ in }) throws -> URL {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let coordinator = NSFileCoordinator()
        var coordinationError: NSError?
        var result: Result<URL, Error> = .failure(CameraImportError.unreadable)
        coordinator.coordinate(readingItemAt: source, options: .withoutChanges, error: &coordinationError) { readable in
            result = Result { try copyChunks(readable, originalName: source.lastPathComponent, into: folder,
                                             availableBytes: availableBytes, progress: progress) }
        }
        if coordinationError != nil { throw CameraImportError.unreadable }
        return try result.get()
    }

    nonisolated private static func copyChunks(_ source: URL, originalName: String, into folder: URL, availableBytes: Int64?,
                                               progress: @Sendable (Double) -> Void) throws -> URL {
        let fm = FileManager.default
        let total = Int64((try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        let free = availableBytes ?? freeSpace(at: folder)
        if let free, total + spareBytes > free {
            throw CameraImportError.notEnoughSpace(needed: total, available: free)
        }
        // Keep the original name inside a unique folder: the name is how the camera is recognised.
        let dir = folder.appendingPathComponent("camera-import-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(originalName)
        guard let input = try? FileHandle(forReadingFrom: source) else { throw CameraImportError.unreadable }
        defer { try? input.close() }
        fm.createFile(atPath: dest.path, contents: nil)
        let output = try FileHandle(forWritingTo: dest)
        defer { try? output.close() }
        var copied: Int64 = 0
        do {
            while true {
                if Task.isCancelled { throw CameraImportError.cancelled }
                let data = try autoreleasepool { try input.read(upToCount: chunkSize) } ?? Data()
                if data.isEmpty { break }
                try output.write(contentsOf: data)
                copied += Int64(data.count)
                if total > 0 { progress(min(1, Double(copied) / Double(total))) }
            }
        } catch {
            try? fm.removeItem(at: dir)
            throw (error as? CameraImportError) ?? .unreadable
        }
        progress(1)
        return dest
    }

    nonisolated static func freeSpace(at url: URL) -> Int64? {
        (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
    }
}

/// Camera Link settings (Me › Settings › Cameras) and what we remember between imports.
enum CameraLinkSettings {
    static let lookForNewClipsKey = "cameraLink.lookForNewClips"
    static let lastCheckKey = "cameraLink.lastCheck"
    static let slowMotionMemoryKey = "cameraLink.slowMotionAnswers"
    static let lastDJIModelKey = "cameraLink.lastDJIModel"

    static func lookForNewClips(in d: UserDefaults = DataLocation.defaults) -> Bool { d.bool(forKey: lookForNewClipsKey) }

    static func lastCheck(in d: UserDefaults = DataLocation.defaults) -> Date? { d.object(forKey: lastCheckKey) as? Date }
    static func setLastCheck(_ date: Date?, in d: UserDefaults = DataLocation.defaults) { d.set(date, forKey: lastCheckKey) }

    static func slowMotionMemory(in d: UserDefaults = DataLocation.defaults) -> SlowMotionMemory {
        d.data(forKey: slowMotionMemoryKey).flatMap { try? JSONDecoder().decode(SlowMotionMemory.self, from: $0) } ?? SlowMotionMemory()
    }
    static func setSlowMotionMemory(_ m: SlowMotionMemory, in d: UserDefaults = DataLocation.defaults) {
        d.set(try? JSONEncoder().encode(m), forKey: slowMotionMemoryKey)
    }

    /// The DJI model last recognised from a file's metadata, to name it on the import card
    /// (a DJI file name alone doesn't say which camera).
    static func lastDJIModel(in d: UserDefaults = DataLocation.defaults) -> CameraModel {
        d.string(forKey: lastDJIModelKey).flatMap(CameraModel.init(rawValue:)) ?? .djiCamera
    }
    static func noteRecognised(_ model: CameraModel, in d: UserDefaults = DataLocation.defaults) {
        guard model.isDJI, model != .djiCamera else { return }
        d.set(model.rawValue, forKey: lastDJIModelKey)
    }

    static let photosNote = "When you open the app, Crick Routes checks Photos for new videos whose file names come from an action camera (DJI or GoPro) and offers to analyse them. It reads only file names and dates. Choose \"Limit Access\" to share only some videos. Turn this off at any time."
    static let deniedNote = "Crick Routes can't see your Photos, so it can't spot new camera clips. You can still bring them in with Analyse › Import from camera. To allow it later: Settings › Apps › Crick Routes › Photos."
}
