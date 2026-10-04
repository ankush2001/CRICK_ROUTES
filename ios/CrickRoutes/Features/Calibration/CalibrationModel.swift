import Foundation
import Observation
import UIKit
import AVFoundation
import CRContract
import CRDomain
import CREngines

/// What the calibration step hands back to the analysis flow.
enum CalibrationOutcome: Equatable {
    /// Six taps the engine's fit accepted (normalised upright-frame points), and the frame size they were checked in.
    case calibrated(PitchTapSequence, width: Int, height: Int)
    /// The user skipped it: length will be "not measurable" with `NO_CALIBRATION`.
    case skipped

    /// The contract calibration for the analysis input (nil when skipped).
    func contractCalibration(battingHand: BattingHand) -> Calibration? {
        guard case .calibrated(let taps, let w, let h) = self else { return nil }
        let fitted = PitchTapCheck.check(taps, width: w, height: h)?.calibration
        return taps.contractCalibration(battingHand: battingHand, fitted: fitted)
    }
}

/// The tap-to-calibrate screen's state (docs/HOW_TO_RECORD.md §7): a still from the video, the
/// six taps in the engine's order, the live outline, and the engine's check. Owns no UI.
@Observable
final class CalibrationModel: Identifiable {
    /// Upright pixel size of the video; taps are checked at this size, like the engine does.
    let width: Int
    let height: Int
    let duration: Double

    private(set) var taps: PitchTapSequence
    /// The tap being dragged or nudged (the last one placed, by default).
    var selected: PitchTapTarget?
    /// Seconds into the video of the frame shown.
    private(set) var frameTime: Double
    private(set) var frame: UIImage?
    private(set) var frameError = false
    /// How many times a full set of taps failed the check (the screen offers skipping more firmly after that).
    private(set) var failedChecks = 0

    /// The check of a full set of taps (nil until all six are in).
    private(set) var check: PitchTapCheck?
    private(set) var overlay = PitchOverlay()

    @ObservationIgnored private let frameSource: (Double) async -> UIImage?

    init(width: Int, height: Int, duration: Double, taps: PitchTapSequence = PitchTapSequence(),
         startTime: Double? = nil, frameSource: @escaping (Double) async -> UIImage?) {
        self.width = max(width, 1)
        self.height = max(height, 1)
        self.duration = max(duration, 0)
        self.taps = taps
        self.frameTime = startTime ?? Self.earlyFrameTime(duration: duration)
        self.frameSource = frameSource
        refresh(countFailure: false)
    }

    /// A video file's frames, upright.
    convenience init(videoURL: URL, metadata: VideoMetadata, taps: PitchTapSequence = PitchTapSequence()) {
        self.init(width: metadata.width, height: metadata.height, duration: metadata.durationSeconds, taps: taps,
                  frameSource: { await CalibrationFrames.image(of: videoURL, at: $0) })
    }

    /// Early, but past the first moments (when a phone is often still being let go of).
    static func earlyFrameTime(duration: Double) -> Double { min(1.0, duration / 2) }

    // MARK: Frame

    func loadFrame() async {
        let image = await frameSource(frameTime)
        frame = image
        frameError = image == nil
    }

    func showFrame(at seconds: Double) async {
        frameTime = min(max(seconds, 0), duration)
        await loadFrame()
    }

    // MARK: Taps

    var next: PitchTapTarget? { taps.next }
    var isComplete: Bool { taps.isComplete }

    /// Places the next tap (normalised point). Returns the target it filled.
    @discardableResult
    func tap(at p: ImagePoint) -> PitchTapTarget? {
        guard let t = taps.add(p) else { return nil }
        selected = t
        refresh(countFailure: true)
        return t
    }

    func move(_ target: PitchTapTarget, to p: ImagePoint) {
        taps.move(target, to: p)
        selected = target
        refresh(countFailure: false)
    }

    /// Ends a drag: counts a still-failing check once per gesture, not per frame of the drag.
    func finishMove() { refresh(countFailure: true) }

    /// Moves the selected tap by whole pixels of the video frame (the nudge buttons).
    func nudge(dx: Double, dy: Double) {
        guard let t = selected, let p = taps.point(t) else { return }
        move(t, to: ImagePoint(p.u + dx / Double(width), p.v + dy / Double(height)))
        finishMove()
    }

    func undo() {
        taps.undo()
        selected = PitchTapTarget(rawValue: taps.points.count - 1)
        refresh(countFailure: false)
    }

    func reset() {
        taps.reset()
        selected = nil
        refresh(countFailure: false)
    }

    func swapCreaseEnds(farEnd: Bool) {
        taps.swapCreaseEnds(farEnd: farEnd)
        refresh(countFailure: false)
    }

    /// The tap nearest a normalised point, within `radius` (normalised, along the frame's width).
    func tapNear(_ p: ImagePoint, radius: Double, aspect: Double) -> PitchTapTarget? {
        var best: (PitchTapTarget, Double)?
        for t in PitchTapTarget.allCases {
            guard let q = taps.point(t) else { continue }
            let du = q.u - p.u, dv = (q.v - p.v) * aspect
            let d = (du * du + dv * dv).squareRoot()
            if d <= radius, d < (best?.1 ?? .infinity) { best = (t, d) }
        }
        return best?.0
    }

    // MARK: Result

    var isUsable: Bool { check?.isUsable == true }

    var outcome: CalibrationOutcome? {
        isUsable ? .calibrated(taps, width: width, height: height) : nil
    }

    private func refresh(countFailure: Bool) {
        let previous = check
        check = PitchTapCheck.check(taps, width: width, height: height)
        overlay = PitchOverlay.make(taps, fitted: check?.calibration)
        // Point the nudge buttons at a tap that looks wrong.
        if previous?.problem != check?.problem, case .suspectTaps(let t)? = check?.problem, let first = t.first { selected = first }
        if countFailure, let c = check, !c.isUsable, previous?.problem != c.problem || previous == nil || previous?.isUsable == true {
            failedChecks += 1
        }
    }
}

/// Stills from a video for the calibration screen, upright and big enough for the loupe.
enum CalibrationFrames {
    nonisolated static func image(of url: URL, at seconds: Double) async -> UIImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 2048, height: 2048)
        let tolerance = CMTime(value: 1, timescale: 60)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance
        guard let image = try? await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image else { return nil }
        return UIImage(cgImage: image)
    }
}
