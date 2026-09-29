import Foundation
import CRDomain

/// Pretends to upload: reads the file size, reports realistic chunked progress at a simulated
/// bandwidth, and can inject a network failure part-way. Never sends data anywhere.
public struct SimulatedVideoUploader: VideoUploader {
    public var bytesPerSecond: Double
    public var tick: Duration
    /// Fail with `.networkUnavailable` once this fraction has been sent (nil = never).
    public var failAtFraction: Double?
    /// Upper bound so demos with large files don't take minutes.
    public var maxDuration: Double

    public init(bytesPerSecond: Double = 12_000_000, tick: Duration = .milliseconds(100),
                failAtFraction: Double? = nil, maxDuration: Double = 6) {
        self.bytesPerSecond = bytesPerSecond
        self.tick = tick
        self.failAtFraction = failAtFraction
        self.maxDuration = maxDuration
    }

    public func upload(fileURL: URL, sessionId: String) -> AsyncThrowingStream<UploadProgress, Error> {
        let config = self
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard let size = (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? NSNumber)?.int64Value else {
                        throw UploadError.fileMissing
                    }
                    continuation.yield(UploadProgress(phase: .preparing, bytesSent: 0, totalBytes: size))
                    try await Task.sleep(for: config.tick)

                    let tickSeconds = Double(config.tick.components.attoseconds) / 1e18 + Double(config.tick.components.seconds)
                    let duration = min(Double(size) / config.bytesPerSecond, config.maxDuration)
                    let steps = max(1, Int((duration / tickSeconds).rounded(.up)))
                    for step in 1...steps {
                        try await Task.sleep(for: config.tick)
                        let sent = size * Int64(step) / Int64(steps)
                        if let fail = config.failAtFraction, Double(sent) / Double(max(size, 1)) >= fail {
                            throw UploadError.networkUnavailable
                        }
                        continuation.yield(UploadProgress(phase: .uploading, bytesSent: sent, totalBytes: size))
                    }
                    continuation.yield(UploadProgress(phase: .finalizing, bytesSent: size, totalBytes: size))
                    try await Task.sleep(for: config.tick)
                    continuation.yield(UploadProgress(phase: .done, bytesSent: size, totalBytes: size))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
