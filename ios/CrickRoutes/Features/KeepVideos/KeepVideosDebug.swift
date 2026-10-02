#if DEBUG
import Foundation
import CRContract
import CRDomain

/// Debug-only launch flag for the "Keep your videos" UI test:
/// `-seedVideoSession` saves one session with a small stand-in video file, so My videos has a
/// row to save to Photos. Test launches only (`-uiTesting`), where the fake Photos saver is used.
enum KeepVideosDebug {
    static let seededSessionID = "ses_uitest_video"
    private static var didRun = false

    static func seedIfAsked(store: LocalSessionStore) {
        guard !didRun, DataLocation.isTestLaunch,
              ProcessInfo.processInfo.arguments.contains("-seedVideoSession") else { return }
        didRun = true
        guard store.record(seededSessionID) == nil else { return }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("\(seededSessionID).mov")
        do {
            try Data(repeating: 7, count: 64_000).write(to: tmp)
            let name = try store.adoptVideo(at: tmp, sessionId: seededSessionID)
            try store.save(SessionRecord(
                id: seededSessionID, createdAt: .now, setup: SessionSetup(battingHand: .right),
                video: VideoMetadata(durationSeconds: 20, width: 1920, height: 1080, fps: 240, fileSizeBytes: 64_000),
                videoFileName: name, stage: .done, result: nil))
        } catch {
            assertionFailure("seedVideoSession: \(error)")
        }
    }
}
#endif
