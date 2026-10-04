#if DEBUG
import SwiftUI
import CRContract
import CRDomain
import CREngines

/// Debug-only launch flags for the pitch map length UI tests (test launches only, `-uiTesting`):
/// - `-seedLengthSession`: saves the bundled length-only result (`session-ondevice-pose-ball`) as
///   one of the user's own sessions, so `-openSession ses_ondevice_pose_ball` shows the length strip.
/// - `-calibrationDemo` (with `-tab analyse`): opens the calibration screen on a drawn pitch whose
///   true tap positions are known (`demoTaps`), so a UI test can tap them.
enum CalibrationDebug {
    static let seededSessionID = "ses_ondevice_pose_ball"
    private static var didSeed = false

    static var demoRequested: Bool {
        DataLocation.isTestLaunch && ProcessInfo.processInfo.arguments.contains("-calibrationDemo")
    }

    static func seedIfAsked(store: LocalSessionStore) {
        guard !didSeed, DataLocation.isTestLaunch,
              ProcessInfo.processInfo.arguments.contains("-seedLengthSession") else { return }
        didSeed = true
        guard store.record(seededSessionID) == nil else { return }
        do {
            var result = try AnalysisResult.decode(from: BundledContract.fixture("session-ondevice-pose-ball"))
            result.input.cameraPosition = .behindBowler
            // No video file: the screen then plays the timeline without footage, as for a deleted video.
            let name = "\(seededSessionID).mov"
            try store.save(SessionRecord(
                id: seededSessionID, createdAt: .now,
                setup: SessionSetup(battingHand: .right, cameraPosition: .behindBowler),
                video: VideoMetadata(durationSeconds: result.input.durationSeconds, width: 1080, height: 1920, fps: 240, fileSizeBytes: 32_000),
                videoFileName: name, stage: .done, result: result))
        } catch {
            assertionFailure("seedLengthSession: \(error)")
        }
    }

    /// Where a camera 1.45 m up, 3.4 m behind the bowler's stumps sees the six points in a
    /// 1080 × 1920 portrait frame (the engine tests' `SyntheticPitch`), in tap order.
    nonisolated static let demoTaps: [ImagePoint] = [
        ImagePoint(0.49697, 0.75371), ImagePoint(0.16660, 0.68097), ImagePoint(0.83697, 0.68019),
        ImagePoint(0.50959, 0.51440), ImagePoint(0.43937, 0.51682), ImagePoint(0.57965, 0.51646),
    ]
    nonisolated static let demoSize = CGSize(width: 1080, height: 1920)

    static func demoModel() -> CalibrationModel {
        CalibrationModel(width: Int(demoSize.width), height: Int(demoSize.height), duration: 0,
                         frameSource: { _ in await MainActor.run { demoFrame() } })
    }

    /// A plain drawing of the pitch through the same camera: turf, the strip, creases and stumps.
    @MainActor static func demoFrame() -> UIImage {
        let truth = PitchTapSequence(points: demoTaps)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: demoSize, format: format).image { r in
            let c = r.cgContext
            UIColor(red: 0.16, green: 0.36, blue: 0.2, alpha: 1).setFill()
            c.fill(CGRect(origin: .zero, size: demoSize))
            func pt(_ x: Double, _ y: Double) -> CGPoint {
                let p = PitchOverlay.project(truth, x: x, y: y) ?? ImagePoint(0, 0)
                return CGPoint(x: p.u * demoSize.width, y: p.v * demoSize.height)
            }
            let edge = 1.525, far = PitchDimensions.stumpsToStumpsM
            c.setFillColor(UIColor(red: 0.72, green: 0.62, blue: 0.42, alpha: 1).cgColor)
            c.move(to: pt(-edge, -1.5)); c.addLine(to: pt(edge, -1.5)); c.addLine(to: pt(edge, far + 1.5)); c.addLine(to: pt(-edge, far + 1.5))
            c.closePath(); c.fillPath()
            c.setStrokeColor(UIColor.white.cgColor)
            let cr = PitchDimensions.creaseToStumpsM, h = PitchDimensions.returnCreaseHalfWidthM
            for (a, b, w) in [((-1.83, cr), (1.83, cr), 6.0), ((-1.83, far - cr), (1.83, far - cr), 3.0),
                              ((-h, 0.0), (h, 0.0), 4.0), ((-h, far), (h, far), 2.0),
                              ((-h, -1.2), (-h, cr), 5.0), ((h, -1.2), (h, cr), 5.0),
                              ((-h, far - cr), (-h, far + 1.2), 2.0), ((h, far - cr), (h, far + 1.2), 2.0)] {
                c.setLineWidth(w); c.move(to: pt(a.0, a.1)); c.addLine(to: pt(b.0, b.1)); c.strokePath()
            }
            // Stumps: three short uprights at each end, sized from the width of the crease there.
            c.setStrokeColor(UIColor(white: 0.95, alpha: 1).cgColor)
            for (y, scale) in [(0.0, 1.0), (far, 1.0)] {
                let span = pt(h, y).x - pt(-h, y).x
                for x in [-0.11, 0.0, 0.11] {
                    let base = pt(x, y)
                    c.setLineWidth(max(2, span * 0.012 * scale))
                    c.move(to: base); c.addLine(to: CGPoint(x: base.x, y: base.y - span * 0.27)); c.strokePath()
                }
            }
        }
    }
}
#endif
