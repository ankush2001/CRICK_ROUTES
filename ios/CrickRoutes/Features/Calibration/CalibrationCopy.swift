import Foundation
import CRDomain
import CREngines

/// Every word on the calibration screen and the length strip, in one place so it's unit-tested
/// (and easy for Maya to review). Plain language; no accuracy promises.
enum CalibrationCopy {
    static let title = "Calibrate the pitch"
    static let intro = "Tap six points on a still from your video so the app knows where the pitch is. It takes about 20 seconds."
    static let frameHint = "Pick a moment where both sets of stumps are clear and nobody is standing in front of them."
    static let needsSight = "This step needs you to see the stumps in the picture. If you can't, ask someone to tap them for you, or skip it: the batting analysis still works, and length will say \"not measurable\"."
    static let frameAccessibility = "Still from your video. Calibration needs sight: someone has to find the stumps in the picture. You can skip calibration below."
    static let skip = "Skip calibration"
    static let skipDetail = "Length will say \"not measurable\" for this video. Batting analysis still runs."
    static let use = "Use these taps and analyse"
    static let dontMove = "Recorded with the phone still? Each video is calibrated once, so the phone must not move while it records."

    /// The short name of each point, for lists and VoiceOver.
    static func name(_ t: PitchTapTarget) -> String {
        switch t {
        case .nearStumps: "Near stumps, bottom of the middle stump"
        case .nearCreaseLeft: "Near crease, left end"
        case .nearCreaseRight: "Near crease, right end"
        case .farStumps: "Far stumps, bottom of the middle stump"
        case .farCreaseLeft: "Far crease, left end"
        case .farCreaseRight: "Far crease, right end"
        }
    }

    /// What to tap next.
    static func instruction(_ t: PitchTapTarget) -> String {
        switch t {
        case .nearStumps: "Tap the bottom of the middle stump at the end nearest the phone (the bowler's end)."
        case .nearCreaseLeft: "Tap the left end of the popping crease at the near end, where it meets the return crease."
        case .nearCreaseRight: "Now the right end of the same crease."
        case .farStumps: "Tap the bottom of the middle stump at the far end (the batter's end)."
        case .farCreaseLeft: "Tap the left end of the popping crease at the far end."
        case .farCreaseRight: "Last one: the right end of the far crease."
        }
    }

    static func progress(_ taps: PitchTapSequence) -> String {
        taps.isComplete ? "All 6 points tapped" : "Point \(taps.points.count + 1) of 6"
    }

    /// The check's verdict, in one or two sentences. Nil while taps are still going in.
    static func verdict(_ check: PitchTapCheck?) -> String? {
        guard let check else { return nil }
        if let problem = check.problem { return Self.problem(problem) }
        if !check.looseTaps.isEmpty {
            return "The taps fit, but \(list(check.looseTaps)) may be a little off. Check \(check.looseTaps.count == 1 ? "it" : "them") in the magnifier, or carry on."
        }
        return "The taps fit the pitch."
    }

    /// The heading once all six points are in.
    static let checkOutline = "Check the outline sits on the painted creases. Drag or fine-tune any point that's off."

    static func problem(_ p: PitchTapCheck.Problem) -> String {
        switch p {
        case .creaseEndsSwapped(let far):
            let (a, b) = far ? (5, 6) : (2, 3)
            return "Points \(a) and \(b) look swapped: point \(a) is the left end of the \(far ? "far" : "near") crease. Swap them, or drag each one to its end."
        case .endsSwapped:
            return "The far stumps (point 4) are lower in the picture than the near stumps (point 1). Start with the end nearest the phone: start again."
        case .suspectTaps(let t):
            return "\(list(t).prefix(1).uppercased() + list(t).dropFirst()) doesn't line up with the other points. Drag it to the exact spot in the magnifier, or undo it."
        case .poorFit:
            return "These taps don't fit a pitch seen from behind the bowler. Check each point in the magnifier, try a frame where both ends are clearer, or skip calibration."
        }
    }

    /// "point 5 (far crease, left end)" or "point 1 or point 2".
    static func list(_ t: [PitchTapTarget]) -> String {
        if t.count == 1, let one = t.first { return "point \(one.number) (\(name(one).lowercased()))" }
        return t.map { "point \($0.number)" }.joined(separator: " or ")
    }

    static let failedTwice = "Still not fitting? You can skip calibration: everything else in the analysis works without it."

    // MARK: Length strip

    static let stripTitle = "Length"
    static let lineNotMeasured = "Line (left to right) isn't measured yet, so each ball is drawn across the whole pitch."
    static let validation = "Length accuracy isn't checked against real bounce marks yet: it needs a validation day at the nets. \"How accurate is this?\" will show the results when it's done."

    /// The §9 wording for why a ball has no length.
    static func reason(_ r: LengthGapReason) -> String {
        switch r {
        case .bounceNotFound: "Bounce not found"
        case .ballOutOfFrame: "Ball left the picture"
        case .calibrationUncertain: "Calibration too uncertain here"
        case .noCalibration: "Camera not calibrated"
        case .calibrationFailed: "Stumps not visible"
        case .lowFPS: "Frame rate too low"
        case .ballNotFound: "Ball not found"
        case .phoneMoved: "Phone moved"
        case .notMeasured: "Not measured"
        }
    }

    /// What to do next time (HOW_TO_RECORD.md §9).
    static func fix(_ r: LengthGapReason) -> String {
        switch r {
        case .bounceNotFound: "Make sure the whole pitch is in view, and raise the phone. Full balls and yorkers are often hidden by the batter."
        case .ballOutOfFrame: "Keep the whole pitch in view; raise the phone or move it back."
        case .calibrationUncertain: "A higher phone and clear taps on both sets of stumps help."
        case .noCalibration: "Do the calibration step after recording: tap the stumps and creases at both ends."
        case .calibrationFailed: "Re-frame so both ends are in, keep the phone still, and tap them again."
        case .lowFPS: "Record at 240 fps, and import the original file (messaging apps lower the frame rate)."
        case .ballNotFound: "More light; a white or pink ball at night; check the lens is clean and not behind net mesh."
        case .phoneMoved: "Weigh the tripod down, and recalibrate in live mode as soon as it says the phone moved."
        case .notMeasured: "Keep the phone still behind the bowler with the whole pitch in view."
        }
    }

    /// "Ball 3", "Balls 6, 7 and 9".
    static func balls(_ indices: [Int]) -> String {
        guard let last = indices.last else { return "" }
        if indices.count == 1 { return "Ball \(last)" }
        return "Balls " + indices.dropLast().map(String.init).joined(separator: ", ") + " and \(last)"
    }

    static func metres(_ m: Double) -> String { String(format: "%.1f m", m) }
}
