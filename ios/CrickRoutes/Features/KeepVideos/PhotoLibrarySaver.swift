import Foundation
import Photos
import UIKit

// "Keep your videos": copies a session's video into the Photos library. The app's own copy is
// never moved or deleted. Access is add-only: Crick Routes can add to Photos but never read it.

/// What the user allowed for adding to Photos.
enum PhotoAddAccess: Equatable {
    case allowed, denied, restricted
}

/// Adds videos to the Photos library. `SystemPhotoLibrarySaver` in the app; `FakePhotoLibrarySaver`
/// under test launches and in unit tests, so tests never touch the real library.
protocol PhotoLibrarySaving: AnyObject {
    /// The current add-only access, asking the user first if they haven't been asked yet.
    func requestAddAccess() async -> PhotoAddAccess
    /// Adds a **copy** of the video at `url` to Photos. Never moves or deletes the file.
    func addVideo(at url: URL) async throws
}

/// Why a video couldn't be saved to Photos, in words a player understands.
enum SaveToPhotosError: Error, Equatable {
    case denied
    case restricted
    /// `needed` and `free` are bytes, when known.
    case notEnoughSpace(needed: Int64?, free: Int64?)
    case missingVideo
    case unsupported
    case failed

    /// Maps anything the Photos framework or the file system throws to one of the cases above.
    init(_ error: Error) {
        if let mine = error as? SaveToPhotosError { self = mine; return }
        let ns = error as NSError
        switch (ns.domain, ns.code) {
        case (PHPhotosErrorDomain, PHPhotosError.Code.accessUserDenied.rawValue): self = .denied
        case (PHPhotosErrorDomain, PHPhotosError.Code.accessRestricted.rawValue): self = .restricted
        case (PHPhotosErrorDomain, PHPhotosError.Code.notEnoughSpace.rawValue),
             (NSCocoaErrorDomain, NSFileWriteOutOfSpaceError),
             (NSPOSIXErrorDomain, Int(ENOSPC)):
            self = .notEnoughSpace(needed: nil, free: nil)
        case (PHPhotosErrorDomain, PHPhotosError.Code.invalidResource.rawValue): self = .unsupported
        case (PHPhotosErrorDomain, PHPhotosError.Code.missingResource.rawValue),
             (NSCocoaErrorDomain, NSFileNoSuchFileError),
             (NSCocoaErrorDomain, NSFileReadNoSuchFileError):
            self = .missingVideo
        default: self = .failed
        }
    }

    var title: String {
        switch self {
        case .denied: "Photos access is off"
        case .restricted: "Photos is restricted"
        case .notEnoughSpace: "Not enough space"
        case .missingVideo: "No video to save"
        case .unsupported: "Photos can't take this video"
        case .failed: "Couldn't save to Photos"
        }
    }

    var message: String {
        let safe = "Your video is still safe in the app."
        switch self {
        case .denied:
            return "Crick Routes isn't allowed to add videos to Photos. To allow it, open Settings › Apps › Crick Routes › Photos and choose Add Photos Only. \(safe)"
        case .restricted:
            return "Adding to Photos is turned off on this phone, for example by Screen Time. \(safe) You can export the session to Files instead."
        case .notEnoughSpace(let needed, let free):
            let amounts: String = switch (needed, free) {
            case let (needed?, free?): " Saving this video needs about \(Self.bytes(needed)) free, and there's \(Self.bytes(free))."
            case let (needed?, nil): " Saving this video needs about \(Self.bytes(needed)) free."
            default: ""
            }
            return "There isn't enough space on this phone.\(amounts) Free up space in Settings › General › iPhone Storage, then try again. \(safe)"
        case .missingVideo:
            return "This session's video file isn't on this phone any more, so there's nothing to save."
        case .unsupported:
            return "Photos doesn't accept this video's format. \(safe) Export the session instead: the video is included."
        case .failed:
            return "Something went wrong while saving to Photos. \(safe) Try again."
        }
    }

    /// Whether "Open Settings" helps.
    var offersSettings: Bool { self == .denied }

    static func bytes(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
}

/// Checks the file, access and free space, then hands the video to a `PhotoLibrarySaving`.
struct SaveToPhotos {
    let saver: any PhotoLibrarySaving
    /// Free bytes on the phone. Injected so tests can simulate a full phone.
    var freeSpace: () -> Int64? = SaveToPhotos.deviceFreeSpace
    /// Headroom kept on top of the video's size, because Photos copies the file into its library.
    static let headroom: Int64 = 200 * 1_000_000

    func save(videoAt url: URL) async throws(SaveToPhotosError) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { throw .missingVideo }
        let size = Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)

        switch await saver.requestAddAccess() {
        case .allowed: break
        case .denied: throw .denied
        case .restricted: throw .restricted
        }

        if let free = freeSpace(), free < size + Self.headroom {
            throw .notEnoughSpace(needed: size + Self.headroom, free: free)
        }

        do {
            try await saver.addVideo(at: url)
        } catch {
            throw SaveToPhotosError(error)
        }
    }

    nonisolated static func deviceFreeSpace() -> Int64? {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        return try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage
    }
}

/// The real Photos library, with add-only access.
final class SystemPhotoLibrarySaver: PhotoLibrarySaving {
    func requestAddAccess() async -> PhotoAddAccess {
        var status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if status == .notDetermined {
            status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        }
        switch status {
        case .authorized, .limited: return .allowed
        case .restricted: return .restricted
        default: return .denied
        }
    }

    func addVideo(at url: URL) async throws {
        guard UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(url.path) else { throw SaveToPhotosError.unsupported }
        try await PHPhotoLibrary.shared().performChanges(Self.changes(for: url))
    }

    /// Copies, never moves: `shouldMoveFile` stays false so the app keeps its own file.
    nonisolated private static func changes(for url: URL) -> @Sendable () -> Void {
        {
            let options = PHAssetResourceCreationOptions()
            options.shouldMoveFile = false
            PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: options)
        }
    }
}

/// Stands in for Photos in unit tests and test launches (`-uiTesting`). Records what it was asked
/// to save; never touches the library. `-fakePhotos denied|restricted|noSpace` picks an outcome.
final class FakePhotoLibrarySaver: PhotoLibrarySaving {
    enum Outcome: String { case allowed, denied, restricted, noSpace }

    var outcome: Outcome
    private(set) var saved: [URL] = []
    private(set) var accessRequests = 0

    init(outcome: Outcome = .allowed) { self.outcome = outcome }

    func requestAddAccess() async -> PhotoAddAccess {
        accessRequests += 1
        switch outcome {
        case .denied: return .denied
        case .restricted: return .restricted
        case .allowed, .noSpace: return .allowed
        }
    }

    func addVideo(at url: URL) async throws {
        if outcome == .noSpace { throw NSError(domain: PHPhotosErrorDomain, code: PHPhotosError.Code.notEnoughSpace.rawValue) }
        guard FileManager.default.fileExists(atPath: url.path) else { throw CocoaError(.fileNoSuchFile) }
        saved.append(url)
    }
}

enum PhotoSavers {
    /// The saver the app uses: the fake under test launches (DEBUG only), else the real library.
    static let shared: any PhotoLibrarySaving = {
        #if DEBUG
        if DataLocation.isTestLaunch {
            let args = ProcessInfo.processInfo.arguments
            let raw = args.firstIndex(of: "-fakePhotos").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
            return FakePhotoLibrarySaver(outcome: raw.flatMap(FakePhotoLibrarySaver.Outcome.init(rawValue:)) ?? .allowed)
        }
        #endif
        return SystemPhotoLibrarySaver()
    }()
}
