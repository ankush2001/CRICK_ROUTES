import AVFoundation
import CRBallVision
import CRContract
import CRDomain
import CREngines
import CRPoseVision
import ExpoModulesCore
import Foundation

public final class CrAnalysisModule: Module {
  private let coordinator = AnalysisCoordinator()
  private let exports = VideoExportCoordinator()
  public func definition() -> ModuleDefinition {
    let coordinator = self.coordinator
    let exports = self.exports
    Name("CrAnalysis")
    AsyncFunction("capabilities") { () -> String in
      #if targetEnvironment(simulator)
        return
          "{\"available\":false,\"platform\":\"ios\",\"measurements\":[],\"unavailable\":[\"POSE\",\"PITCH_LOCATION\",\"BALL_SPEED\"],\"live\":false,\"reason\":\"Use a real iPhone development build for Apple Vision analysis.\"}"
      #else
        return
          "{\"available\":true,\"platform\":\"ios\",\"measurements\":[\"POSE\",\"DELIVERY_SEGMENTATION\",\"PITCH_LOCATION\",\"BALL_SPEED\",\"LIVE_SPEED\"],\"unavailable\":[\"SHOT_CLASSIFICATION\",\"CONTACT_ANALYSIS\",\"OUTCOME\"],\"live\":true,\"reason\":\"On-device beta. Length and ranged speed need a stationary calibrated behind-bowler view. Native live capture requires motion sensors and a camera format at 120 fps or more; individual measurements can remain unavailable.\"}"
      #endif
    }
    AsyncFunction("exportVideo") { (id: String, uri: String, json: String) async throws -> String in
      try await exports.export(id, uri: uri, json: json)
    }
    AsyncFunction("cancelExport") { (id: String) async in await exports.cancel(id) }
    AsyncFunction("excludeVideoFromBackup") { (uri: String) throws in
      try NativeVideo.excludeFromBackup(uri)
    }
    AsyncFunction("readLegacyBackup") { (uri: String) throws -> String in
      try LegacyBackup.read(uri)
    }
    AsyncFunction("metadata") { (uri: String) async throws -> String in
      try await NativeVideo.metadataJSON(uri)
    }
    AsyncFunction("analyze") { (requestID: String, json: String) async throws -> String in
      try await coordinator.analyze(requestID, json: json)
    }
    AsyncFunction("cancel") { (requestID: String) async in
      await coordinator.cancel(requestID)
    }
    View(CrLiveCameraView.self) {
      Events("onBall", "onTrack", "onNotice", "onFinished")
      Prop("voiceEnabled") { (view: CrLiveCameraView, value: Bool) in
        Task { @MainActor in view.voiceEnabled = value }
      }
      AsyncFunction("configure") { (view: CrLiveCameraView, promise: Promise) in
        nonisolated(unsafe) let view = view
        promise.settle { try await view.configure() }
      }
      AsyncFunction("snapshot") { (view: CrLiveCameraView, promise: Promise) in
        nonisolated(unsafe) let view = view
        promise.settle { try await view.snapshot() }
      }
      AsyncFunction("calibrate") { (view: CrLiveCameraView, text: String, promise: Promise) in
        nonisolated(unsafe) let view = view
        promise.settle { try view.calibrate(text) }
      }
      AsyncFunction("start") { (view: CrLiveCameraView, text: String, promise: Promise) in
        nonisolated(unsafe) let view = view
        promise.settle { try view.start(text) }
      }
      AsyncFunction("stop") { (view: CrLiveCameraView, promise: Promise) in
        nonisolated(unsafe) let view = view
        promise.settle { try await view.stop() }
      }
      AsyncFunction("close") { (view: CrLiveCameraView, promise: Promise) in
        nonisolated(unsafe) let view = view
        promise.settle { await view.close() }
      }
    }
    OnAppEntersBackground {
      Task {
        await coordinator.cancelAll()
        await exports.cancelAll()
      }
    }
    OnDestroy {
      Task {
        await coordinator.cancelAll()
        await exports.cancelAll()
      }
    }
  }
}

// View functions resolve a Promise instead of returning: Expo's generic AsyncFunction cannot use the
// main-actor UIView conformance from its nonisolated definition(), which newer Swift rejects.
// Expo runs promise-style view functions on the main queue (ViewDefinitionBuilder.runOnQueue(.main)).
extension Promise {
  fileprivate func settle<T>(_ body: @escaping @MainActor () async throws -> T) {
    _ = MainActor.assumeIsolated {
      Task { @MainActor in
        do {
          let value = try await body()
          resolve(value is Void ? nil : value)
        } catch { reject(error) }
      }
    }
  }
}
