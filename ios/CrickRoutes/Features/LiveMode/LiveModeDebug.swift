#if DEBUG
import Foundation
import CRDomain
import CREngines

/// `-liveDemo` (test launches only, with `-tab analyse`): opens live mode without a camera,
/// calibrated on the drawn pitch of `CalibrationDebug`, recording, with three balls arriving
/// as they would from the pipeline, so a UI test can check the HUD (`LiveModeUITests`).
enum LiveModeDebug {
    static var demoRequested: Bool {
        DataLocation.isTestLaunch && ProcessInfo.processInfo.arguments.contains("-liveDemo")
    }

    static let demoBalls: [LiveBallResult] = [
        LiveBallResult(number: 1, release: 12.1, bounce: 12.5, speedKph: 104.3, speedLowKph: 96.2, speedHighKph: 112.5,
                       speedConfidence: 0.7, lengthM: 6.4, lengthZone: .good, lengthConfidence: 0.7, publishedAt: 12.6),
        LiveBallResult(number: 2, release: 41.0, speedGap: .bounceNotFound, publishedAt: 41.9),
        LiveBallResult(number: 3, release: 70.2, bounce: 70.6, speedKph: 112.4, speedLowKph: 104.2, speedHighKph: 120.1,
                       speedConfidence: 0.7, lengthM: 7.6, lengthZone: .backOfLength, lengthConfidence: 0.7, publishedAt: 70.7),
    ]

    /// Calibrates on the drawn pitch and feeds the demo balls.
    @MainActor static func run(_ model: LiveModeModel) async {
        _ = model.finishCalibration(.calibrated(PitchTapSequence(points: CalibrationDebug.demoTaps),
                                                width: Int(CalibrationDebug.demoSize.width), height: Int(CalibrationDebug.demoSize.height)))
        _ = model.recordingStarted(fps: 240, format: "1080p · 240 fps (demo)", clock: { 0 })
        for b in demoBalls {
            try? await Task.sleep(for: .milliseconds(600))
            model.handle(.ball(b))
        }
    }
}
#endif
