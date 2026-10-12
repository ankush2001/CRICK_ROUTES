import ExpoModulesCore
import Foundation
import AVFoundation
import CRContract
import CRDomain
import CREngines
import CRPoseVision
import CRBallVision

public final class CrAnalysisModule: Module {
    private let coordinator = AnalysisCoordinator()
    public func definition() -> ModuleDefinition {
        let coordinator = self.coordinator
        Name("CrAnalysis")
        AsyncFunction("capabilities") { () -> String in
            #if targetEnvironment(simulator)
            return "{\"available\":false,\"platform\":\"ios\",\"measurements\":[],\"unavailable\":[\"POSE\",\"PITCH_LOCATION\",\"BALL_SPEED\"],\"live\":false,\"reason\":\"Use a real iPhone development build for Apple Vision analysis.\"}"
            #else
            return "{\"available\":true,\"platform\":\"ios\",\"measurements\":[\"POSE\",\"DELIVERY_SEGMENTATION\",\"PITCH_LOCATION\",\"BALL_SPEED\"],\"unavailable\":[\"SHOT_CLASSIFICATION\",\"CONTACT_ANALYSIS\",\"OUTCOME\",\"LIVE_SPEED\"],\"live\":false,\"reason\":\"On-device beta. Length and ranged speed require a still behind-bowler video and both-end pitch taps; individual measurements can remain unavailable. Live speed is not yet connected to the Expo camera.\"}"
            #endif
        }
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
        OnAppEntersBackground { Task { await coordinator.cancelAll() } }
        OnDestroy { Task { await coordinator.cancelAll() } }
    }
}

