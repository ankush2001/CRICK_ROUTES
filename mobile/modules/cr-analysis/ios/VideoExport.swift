@preconcurrency import AVFoundation
import Foundation

struct VideoCut: Codable, Sendable {
  let start: Double
  let end: Double
}
enum VideoExportError: LocalizedError {
  case invalid(String)
  var errorDescription: String? {
    switch self {
    case .invalid(let message): message
    }
  }
}
actor VideoExportCoordinator {
  private var jobs: [String: Task<String, Error>] = [:]
  private var cancelled = Set<String>()
  func cancel(_ id: String) {
    if let job = jobs[id] {
      job.cancel()
    } else {
      cancelled.insert(id)
      if cancelled.count > 100, let first = cancelled.first { cancelled.remove(first) }
    }
  }
  func cancelAll() { jobs.values.forEach { $0.cancel() } }
  func export(_ id: String, uri: String, json: String) async throws -> String {
    if cancelled.remove(id) != nil { throw CancellationError() }
    guard jobs[id] == nil else { throw VideoExportError.invalid("This export is already running.") }
    let task = Task { try await VideoExporter.run(uri: uri, json: json) }
    jobs[id] = task
    defer { jobs[id] = nil }
    return try await task.value
  }
}
private final class ExportSessionBox: @unchecked Sendable {
  let session: AVAssetExportSession
  init(_ session: AVAssetExportSession) { self.session = session }
}
enum VideoExporter {
  static func validate(_ cuts: [VideoCut], duration: Double) throws {
    guard !cuts.isEmpty, cuts.count <= 1000, duration.isFinite, duration > 0 else {
      throw VideoExportError.invalid("Choose between 1 and 1,000 delivery windows.")
    }
    var previous = 0.0
    for c in cuts {
      guard c.start.isFinite, c.end.isFinite, c.start >= previous, c.end > c.start,
        c.end <= duration + 0.02
      else {
        throw VideoExportError.invalid(
          "Delivery windows must be ordered, non-overlapping and inside the video.")
      }
      previous = c.end
    }
  }
  static func run(uri: String, json: String) async throws -> String {
    let input = try NativeVideo.localURL(uri)
    let asset = AVURLAsset(url: input)
    let cuts = try JSONDecoder().decode([VideoCut].self, from: Data(json.utf8))
    let duration = try await asset.load(.duration).seconds
    try validate(cuts, duration: duration)
    try Task.checkCancellation()
    let composition = AVMutableComposition()
    guard let video = try await asset.loadTracks(withMediaType: .video).first,
      let target = composition.addMutableTrack(
        withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
    else { throw VideoExportError.invalid("This video has no playable video track.") }
    target.preferredTransform = try await video.load(.preferredTransform)
    let audio = try await asset.loadTracks(withMediaType: .audio).first
    let audioTarget = audio.flatMap { _ in
      composition.addMutableTrack(
        withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
    }
    let audioRange = try await audio?.load(.timeRange)
    var cursor = CMTime.zero
    for cut in cuts {
      try Task.checkCancellation()
      let range = CMTimeRange(
        start: CMTime(seconds: cut.start, preferredTimescale: 60000),
        end: CMTime(seconds: min(duration, cut.end), preferredTimescale: 60000))
      try target.insertTimeRange(range, of: video, at: cursor)
      if let audio, let audioTarget, let audioRange {
        let overlap = CMTimeRangeGetIntersection(range, otherRange: audioRange)
        if overlap.duration.seconds > 0 {
          try audioTarget.insertTimeRange(
            overlap, of: audio, at: cursor + overlap.start - range.start)
        }
      }
      cursor = cursor + range.duration
    }
    guard
      let session = AVAssetExportSession(
        asset: composition, presetName: AVAssetExportPresetHighestQuality)
    else { throw VideoExportError.invalid("This device cannot export this video format.") }
    let output = FileManager.default.temporaryDirectory.appendingPathComponent(
      "cr-deliveries-\(UUID().uuidString).mp4")
    let box = ExportSessionBox(session)
    do {
      try await withTaskCancellationHandler(
        operation: { try await session.export(to: output, as: .mp4) },
        onCancel: { box.session.cancelExport() })
      try Task.checkCancellation()
      let bytes = try output.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
      let actual = try await AVURLAsset(url: output).load(.duration).seconds
      guard bytes > 0, actual.isFinite, actual > 0,
        abs(actual - cursor.seconds) < max(0.15, Double(cuts.count) * 0.04)
      else {
        throw VideoExportError.invalid("The exported video did not match its delivery windows.")
      }
      return String(
        decoding: try JSONSerialization.data(withJSONObject: [
          "uri": output.absoluteString, "durationSeconds": actual, "fileSizeBytes": bytes,
        ]), as: UTF8.self)
    } catch {
      try? FileManager.default.removeItem(at: output)
      throw error
    }
  }
}
