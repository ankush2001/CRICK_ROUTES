import Foundation
import AVFoundation
import CRContract
import CRDomain
import CREngines
import CRPoseVision
import CRBallVision

private struct BridgeRequest: Decodable, Sendable {
    let sessionId: String
    let videoUri: String
    let mode: SessionMode
    let battingHand: BattingHand
    let captureProfile: CaptureProfile
    let cameraPosition: CameraPosition
    let bowlers: [Bowler]
    let calibration: Calibration?
    let slowMotionFactor: Double
    let ballType: BallType?
}
private enum BridgeError: LocalizedError {
    case invalidInput(String)
    var errorDescription: String? { switch self { case .invalidInput(let text): text } }
}

enum NativeVideo {
    static func excludeFromBackup(_ uri: String) throws {
        let url = try localURL(uri).standardizedFileURL
        guard var directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("Videos", isDirectory: true) else {
            throw BridgeError.invalidInput("The private video directory is unavailable.")
        }
        directory = directory.standardizedFileURL
        guard url.path.hasPrefix(directory.path + "/") else {
            throw BridgeError.invalidInput("Only videos stored by this app can change backup policy.")
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
    }

    static func localURL(_ uri: String) throws -> URL {
        guard let url = URL(string: uri), url.isFileURL,
              FileManager.default.isReadableFile(atPath: url.path) else {
            throw BridgeError.invalidInput("The local video cannot be read. Import it again.")
        }
        return url
    }
    static func metadata(_ uri: String) async throws -> (VideoMetadata, Bool) {
        let url = try localURL(uri)
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw BridgeError.invalidInput("This file has no video track.")
        }
        let (size, transform, fps) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let duration = try await asset.load(.duration).seconds
        let upright = size.applying(transform)
        let width = Int(abs(upright.width).rounded()), height = Int(abs(upright.height).rounded())
        guard duration.isFinite, duration > 0, fps.isFinite, fps > 0, width > 0, height > 0 else {
            throw BridgeError.invalidInput("Video dimensions, frame rate or duration are unreadable.")
        }
        let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        let audio = !(try await asset.loadTracks(withMediaType: .audio)).isEmpty
        return (VideoMetadata(durationSeconds: duration, width: width, height: height, fps: Double(fps), fileSizeBytes: Int64(bytes)), audio)
    }
    static func metadataJSON(_ uri: String) async throws -> String {
        let (m, audio) = try await metadata(uri)
        let data = try JSONSerialization.data(withJSONObject: ["durationSeconds":m.durationSeconds,"width":m.width,"height":m.height,"fps":m.fps,"fileSizeBytes":m.fileSizeBytes,"hasVideoTrack":m.hasVideoTrack,"hasAudio":audio])
        return String(decoding: data, as: UTF8.self)
    }
}

actor AnalysisCoordinator {
    private var jobs: [String: Task<String, Error>] = [:]
    private var cancelled = Set<String>()
    func cancel(_ id: String) { if let task = jobs[id] { task.cancel() } else { cancelled.insert(id) } }
    func cancelAll() { jobs.values.forEach { $0.cancel() } }
    func analyze(_ id: String, json: String) async throws -> String {
        guard jobs[id] == nil else { throw BridgeError.invalidInput("Analysis is already running.") }
        if cancelled.remove(id) != nil { throw CancellationError() }
        let task = Task { try await Self.run(json) }
        jobs[id] = task
        defer { jobs[id] = nil; cancelled.remove(id) }
        return try await task.value
    }
    static func run(_ json: String) async throws -> String {
        let request = try JSONDecoder().decode(BridgeRequest.self, from: Data(json.utf8))
        guard request.slowMotionFactor.isFinite, (1...16).contains(request.slowMotionFactor), !request.sessionId.isEmpty else {
            throw BridgeError.invalidInput("Invalid session or slow-motion factor.")
        }
        let url = try NativeVideo.localURL(request.videoUri)
        let (video, _) = try await NativeVideo.metadata(request.videoUri)
        guard video.durationSeconds >= 20, video.durationSeconds <= 5400 else {
            throw BridgeError.invalidInput("Choose a video between 20 seconds and 90 minutes.")
        }
        try Task.checkCancellation()
        var context = AnalysisContext(sessionId: request.sessionId, mode: request.mode, battingHand: request.battingHand,
                                      captureProfile: request.captureProfile, cameraPosition: request.cameraPosition,
                                      bowlers: request.bowlers, calibration: request.calibration, video: video)
        context.ballType = request.ballType
        let factor = request.slowMotionFactor
        context.video?.durationSeconds /= factor
        context.video?.fps *= factor
        let engine = OnDeviceAnalyticsEngine(poseSource: BridgeSlowMotionPoseSource(base: VisionPoseSource(), factor: factor),
                                              ballSource: BridgeSlowMotionBallSource(base: AVBallFrameSource(), factor: factor))
        let job = try await engine.submit(videoURL: url, context: context)
        for try await _ in engine.progress(of: job) { try Task.checkCancellation() }
        try Task.checkCancellation()
        var result = try await engine.result(of: job)
        // Every playback timestamp stays in FILE seconds, including conformed slow-motion clips.
        if factor > 1 {
            func fileTime(_ t: Double) -> Double { (t * factor * 1000).rounded() / 1000 }
            result.input.durationSeconds = fileTime(result.input.durationSeconds)
            result.input.fps = video.fps
            result.deliveries = result.deliveries.map { item in
                var d = item
                d.timing.start = fileTime(d.timing.start); d.timing.end = fileTime(d.timing.end)
                d.timing.release = d.timing.release.map(fileTime); d.timing.bounce = d.timing.bounce.map(fileTime)
                d.timing.contact = d.timing.contact.map(fileTime)
                return d
            }
        }
        return String(decoding: try AnalysisResult.makeEncoder().encode(result), as: UTF8.self)
    }
}
