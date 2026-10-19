import AVFoundation
import CRBallVision
import CRContract
import CRDomain
import CREngines
import CRPoseVision
import Foundation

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
  let capture: CaptureInfo?
  let calibrationSegments: [CalibrationSegment]?
}
private enum BridgeError: LocalizedError {
  case invalidInput(String)
  var errorDescription: String? {
    switch self {
    case .invalidInput(let text): text
    }
  }
}

enum NativeVideo {
  static func excludeFromBackup(_ uri: String) throws {
    let url = try localURL(uri).standardizedFileURL
    guard
      var directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
        .appendingPathComponent("Videos", isDirectory: true)
    else {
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
      FileManager.default.isReadableFile(atPath: url.path)
    else {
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
    let (size, transform, fps) = try await track.load(
      .naturalSize, .preferredTransform, .nominalFrameRate)
    let duration = try await asset.load(.duration).seconds
    let upright = size.applying(transform)
    let width = Int(abs(upright.width).rounded())
    let height = Int(abs(upright.height).rounded())
    guard duration.isFinite, duration > 0, fps.isFinite, fps > 0, width > 0, height > 0 else {
      throw BridgeError.invalidInput("Video dimensions, frame rate or duration are unreadable.")
    }
    let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    let audio = !(try await asset.loadTracks(withMediaType: .audio)).isEmpty
    return (
      VideoMetadata(
        durationSeconds: duration, width: width, height: height, fps: Double(fps),
        fileSizeBytes: Int64(bytes)), audio
    )
  }
  static func metadataJSON(_ uri: String) async throws -> String {
    let (m, audio) = try await metadata(uri)
    let url = try localURL(uri)
    let asset = AVURLAsset(url: try localURL(uri))
    var values: [String: Any] = [
      "durationSeconds": m.durationSeconds, "width": m.width, "height": m.height, "fps": m.fps,
      "fileSizeBytes": m.fileSizeBytes, "hasVideoTrack": m.hasVideoTrack, "hasAudio": audio,
      "fileName": url.lastPathComponent,
    ]
    values["hasTimedMetadataTrack"] =
      !((try? await asset.loadTracks(withMediaType: .metadata)) ?? []).isEmpty
    var other: [String] = []
    for item in (try? await asset.load(.metadata)) ?? [] {
      guard let text = try? await item.load(.stringValue), !text.isEmpty else { continue }
      let key = item.commonKey
      let id = item.identifier?.rawValue.lowercased() ?? ""
      if key == .commonKeyMake || id.hasSuffix("make") || id.hasSuffix("%a9mak") {
        values["make"] = values["make"] ?? String(text.prefix(200))
      } else if key == .commonKeyModel || id.hasSuffix("model") || id.hasSuffix("%a9mod") {
        values["model"] = values["model"] ?? String(text.prefix(200))
      } else if key == .commonKeySoftware || id.hasSuffix("software") || id.hasSuffix("%a9swr") {
        values["software"] = values["software"] ?? String(text.prefix(200))
      } else if other.count < 40
        && (["lens", "fov", "capture", "frame", "encoder"].contains(where: id.contains)
          || ["fps", "dewarp", "linear", "fisheye", "wide"].contains(
            where: text.lowercased().contains))
      {
        other.append(String(text.prefix(200)))
      }
    }
    values["otherMetadata"] = other
    return String(decoding: try JSONSerialization.data(withJSONObject: values), as: UTF8.self)
  }

}

actor AnalysisCoordinator {
  private var jobs: [String: Task<String, Error>] = [:]
  private var cancelled = Set<String>()
  func cancel(_ id: String) {
    if let task = jobs[id] { task.cancel() } else { cancelled.insert(id) }
  }
  func cancelAll() { jobs.values.forEach { $0.cancel() } }
  func analyze(_ id: String, json: String) async throws -> String {
    guard jobs[id] == nil else { throw BridgeError.invalidInput("Analysis is already running.") }
    if cancelled.remove(id) != nil { throw CancellationError() }
    let task = Task { try await Self.run(json) }
    jobs[id] = task
    defer {
      jobs[id] = nil
      cancelled.remove(id)
    }
    return try await task.value
  }
  static func run(_ json: String) async throws -> String {
    let request = try JSONDecoder().decode(BridgeRequest.self, from: Data(json.utf8))
    guard request.slowMotionFactor.isFinite, (1...16).contains(request.slowMotionFactor),
      !request.sessionId.isEmpty
    else {
      throw BridgeError.invalidInput("Invalid session or slow-motion factor.")
    }
    let url = try NativeVideo.localURL(request.videoUri)
    let (video, _) = try await NativeVideo.metadata(request.videoUri)
    guard video.durationSeconds >= 20, video.durationSeconds <= 5400 else {
      throw BridgeError.invalidInput("Choose a video between 20 seconds and 90 minutes.")
    }
    try Task.checkCancellation()
    var context = AnalysisContext(
      sessionId: request.sessionId, mode: request.mode, battingHand: request.battingHand,
      captureProfile: request.captureProfile, cameraPosition: request.cameraPosition,
      bowlers: request.bowlers, calibration: request.calibration, video: video)
    context.ballType = request.ballType
    context.calibrationSegments = request.calibrationSegments ?? []
    context.capture = CaptureInfo(
      source: request.capture?.source ?? .importedFile,
      cameraModel: request.capture?.cameraModel,
      recordedFps: video.fps * request.slowMotionFactor,
      fileFps: video.fps, lensMode: request.capture?.lensMode)
    // The merged authoritative engine converts to real time and back exactly once.
    let engine = OnDeviceAnalyticsEngine(
      poseSource: VisionPoseSource(mode: poseMode(request)), ballSource: AVBallFrameSource())
    let job = try await engine.submit(videoURL: url, context: context)
    for try await _ in engine.progress(of: job) { try Task.checkCancellation() }
    try Task.checkCancellation()
    let result = try await engine.result(of: job)
    return String(decoding: try AnalysisResult.makeEncoder().encode(result), as: UTF8.self)
  }

  /// Behind the bowler the striker is small and the bowler walks through the picture, so body pose
  /// runs on a crop around the striker (measured on the founder's 4K match video: the striker was
  /// found in 82 % of sampled frames instead of under 1 %). Side-on and behind-the-batter keep the
  /// full-frame path until the crop has been measured on those videos.
  private static func poseMode(_ request: BridgeRequest) -> VisionPoseSource.Mode {
    guard request.cameraPosition == .behindBowler else { return .fullFrame }
    return .strikerCrop(
      StrikerHint.make(cameraPosition: request.cameraPosition, calibration: request.calibration))
  }
}
