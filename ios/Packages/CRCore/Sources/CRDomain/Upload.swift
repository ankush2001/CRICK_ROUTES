import Foundation

public struct UploadProgress: Sendable, Equatable {
    public enum Phase: Sendable, Equatable { case preparing, uploading, finalizing, done }
    public var phase: Phase
    public var bytesSent: Int64
    public var totalBytes: Int64

    public init(phase: Phase, bytesSent: Int64, totalBytes: Int64) {
        self.phase = phase
        self.bytesSent = bytesSent
        self.totalBytes = totalBytes
    }

    public var fraction: Double { totalBytes > 0 ? min(1, Double(bytesSent) / Double(totalBytes)) : 0 }
}

public enum UploadError: Error, Equatable, Sendable {
    case networkUnavailable
    case fileMissing
    case rejected(reason: String)

    public var message: String {
        switch self {
        case .networkUnavailable: "You're offline or the connection dropped. Your video is safe on this phone — retry when you're connected."
        case .fileMissing: "The video file is no longer on this phone. Pick it again."
        case .rejected(let reason): reason
        }
    }
}

/// Moves a local video to wherever the analytics engine reads it from.
/// V1: simulated. Later: resumable, presigned upload to private storage.
public protocol VideoUploader: Sendable {
    /// Streams progress; finishes after `.done`. Cancel by cancelling the consuming task.
    func upload(fileURL: URL, sessionId: String) -> AsyncThrowingStream<UploadProgress, Error>
}
