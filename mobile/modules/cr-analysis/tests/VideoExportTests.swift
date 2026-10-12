@preconcurrency import AVFoundation
import CoreVideo
import Foundation
import Testing

@testable import CrAnalysisPipeline

@Suite struct VideoExportTests {
  @Test func rejectsOutOfOrderAndOutOfRangeWindows() throws {
    #expect(throws: VideoExportError.self) {
      try VideoExporter.validate(
        [VideoCut(start: 2, end: 3), VideoCut(start: 1, end: 2)], duration: 4)
    }
    #expect(throws: VideoExportError.self) {
      try VideoExporter.validate([VideoCut(start: 0, end: 5)], duration: 4)
    }
    #expect(throws: VideoExportError.self) { try VideoExporter.validate([], duration: 4) }
  }
  @Test func composesActualVideoAndPreservesOriginal() async throws {
    let source = FileManager.default.temporaryDirectory.appendingPathComponent(
      "cr-export-test-\(UUID().uuidString).mov")
    defer { try? FileManager.default.removeItem(at: source) }
    try await makeVideo(source)
    let original = try Data(contentsOf: source)
    let result = try await VideoExporter.run(
      uri: source.absoluteString, json: "[{\"start\":0.2,\"end\":0.7},{\"start\":1.8,\"end\":2.3}]")
    let payload = try #require(
      JSONSerialization.jsonObject(with: Data(result.utf8)) as? [String: Any])
    let outputString = try #require(payload["uri"] as? String)
    let output = try #require(URL(string: outputString))
    defer { try? FileManager.default.removeItem(at: output) }
    #expect(abs((payload["durationSeconds"] as? Double ?? 0) - 1) < 0.1)
    #expect((payload["fileSizeBytes"] as? Int ?? 0) > 0)
    #expect(try Data(contentsOf: source) == original)
    #expect(output != source)
  }
  private func makeVideo(_ url: URL) async throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let input = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64,
      ])
    let adapter = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64,
      ])
    writer.add(input)
    #expect(writer.startWriting())
    writer.startSession(atSourceTime: .zero)
    for frame in 0..<90 {
      var tries = 0
      while !input.isReadyForMoreMediaData && tries < 10000 {
        try await Task.sleep(nanoseconds: 1_000_000)
        tries += 1
      }
      #expect(input.isReadyForMoreMediaData)
      var buffer: CVPixelBuffer?
      #expect(
        CVPixelBufferCreate(kCFAllocatorDefault, 64, 64, kCVPixelFormatType_32BGRA, nil, &buffer)
          == kCVReturnSuccess)
      let pixel = try #require(buffer)
      CVPixelBufferLockBaseAddress(pixel, [])
      if let address = CVPixelBufferGetBaseAddress(pixel) {
        memset(address, Int32(frame * 2), CVPixelBufferGetBytesPerRow(pixel) * 64)
      }
      CVPixelBufferUnlockBaseAddress(pixel, [])
      #expect(
        adapter.append(pixel, withPresentationTime: CMTime(value: Int64(frame), timescale: 30)))
    }
    writer.endSession(atSourceTime: CMTime(seconds: 3, preferredTimescale: 30))
    input.markAsFinished()
    await writer.finishWriting()
    #expect(writer.status == .completed)
  }
}
