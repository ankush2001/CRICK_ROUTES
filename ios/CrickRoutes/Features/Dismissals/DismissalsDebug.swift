#if DEBUG
import Foundation
import CRContract
import CRDomain

/// Debug-only launch flag for the "Why I got out" UI test (Cycle 1 #19):
/// `-seedNetClipFor <playerID>` saves one analysed net session (a copy of a bundled simulated
/// example, no video file) with that player picked under "Who's batting?", so the player has a
/// net clip to link. Test launches only (`-uiTesting`, or the app hosting unit tests).
enum DismissalsDebug {
    static let seededSessionID = "ses_uitest_netclip"
    @MainActor private static var didRun = false

    @MainActor
    static func seedIfAsked(env: AppEnvironment) async {
        let args = ProcessInfo.processInfo.arguments
        guard !didRun, DataLocation.isTestLaunch, let i = args.firstIndex(of: "-seedNetClipFor"), i + 1 < args.count else { return }
        didRun = true
        guard env.store.record(seededSessionID) == nil else { return }
        do {
            guard let demo = try await env.sessions.sessions().first(where: { $0.isDemo && $0.deliveryCount > 0 }) else { return }
            var result = try await env.sessions.result(for: demo.id)
            result.sessionId = seededSessionID
            var setup = SessionSetup(battingHand: .right)
            setup.batterID = args[i + 1]
            try env.store.save(SessionRecord(
                id: seededSessionID, createdAt: .now, setup: setup,
                video: VideoMetadata(durationSeconds: result.input.durationSeconds, width: 1920, height: 1080, fps: 60, fileSizeBytes: 0),
                videoFileName: "\(seededSessionID).mov", stage: .done, result: result))
        } catch {
            assertionFailure("seedNetClipFor: \(error)")
        }
    }
}
#endif
