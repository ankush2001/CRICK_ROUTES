import Foundation
import CRContract

// The taps the calibration screen collects (docs/HOW_TO_RECORD.md §7), in the order it asks for
// them, plus everything the screen needs from the engine's `PitchCalibration`: the contract
// calibration to hand the engine, a check of the taps that names the one that looks wrong, and the
// pitch outline projected from the taps so far. Pure, so it is tested with the engine's own maths.
//
// Points are normalised (0...1) in the upright video frame, u to the right and v down, so the
// screen can show the frame at any size. The fit works in pixels of the upright frame.

/// One point the user taps, in the order they are asked for: the end nearest the phone (the
/// bowler's end) first, where the stumps are biggest, then the far (batter's) end.
public enum PitchTapTarget: Int, CaseIterable, Sendable, Codable {
    case nearStumps, nearCreaseLeft, nearCreaseRight, farStumps, farCreaseLeft, farCreaseRight

    /// The 1-based number shown to the user.
    public var number: Int { rawValue + 1 }
    public var isFarEnd: Bool { rawValue >= 3 }

    /// Where this point is on the ground, in the engine's view frame (metres; origin at the
    /// bowler's middle stump, +y down the pitch, +x to the right as the camera sees it).
    var ground: (x: Double, y: Double) {
        let far = PitchDimensions.stumpsToStumpsM, c = PitchDimensions.creaseToStumpsM, h = PitchDimensions.returnCreaseHalfWidthM
        switch self {
        case .nearStumps: return (0, 0)
        case .nearCreaseLeft: return (-h, c)
        case .nearCreaseRight: return (h, c)
        case .farStumps: return (0, far)
        case .farCreaseLeft: return (-h, far - c)
        case .farCreaseRight: return (h, far - c)
        }
    }
}

/// The user's taps so far, in `PitchTapTarget` order.
public struct PitchTapSequence: Sendable, Equatable, Codable {
    /// Normalised upright-frame points, one per target in order.
    public private(set) var points: [ImagePoint] = []

    public init(points: [ImagePoint] = []) {
        self.points = Array(points.prefix(PitchTapTarget.allCases.count))
    }

    /// The point the screen asks for next, or nil when all six are in.
    public var next: PitchTapTarget? { PitchTapTarget(rawValue: points.count) }
    public var isComplete: Bool { next == nil }

    public func point(_ target: PitchTapTarget) -> ImagePoint? {
        target.rawValue < points.count ? points[target.rawValue] : nil
    }

    /// Adds the next tap (clamped into the frame). Ignored once all six are in.
    @discardableResult
    public mutating func add(_ p: ImagePoint) -> PitchTapTarget? {
        guard let target = next else { return nil }
        points.append(Self.clamped(p))
        return target
    }

    /// Moves a tap that's already in (dragging it, or the nudge buttons).
    public mutating func move(_ target: PitchTapTarget, to p: ImagePoint) {
        guard target.rawValue < points.count else { return }
        points[target.rawValue] = Self.clamped(p)
    }

    /// Swaps the left and right crease ends at one end (the fix the check offers when they look swapped).
    public mutating func swapCreaseEnds(farEnd: Bool) {
        let (l, r) = farEnd ? (PitchTapTarget.farCreaseLeft, PitchTapTarget.farCreaseRight) : (.nearCreaseLeft, .nearCreaseRight)
        guard r.rawValue < points.count else { return }
        points.swapAt(l.rawValue, r.rawValue)
    }

    public mutating func undo() { if !points.isEmpty { points.removeLast() } }
    public mutating func reset() { points = [] }

    static func clamped(_ p: ImagePoint) -> ImagePoint {
        ImagePoint(min(max(p.u, 0), 1), min(max(p.v, 0), 1))
    }

    /// The engine's taps in pixels of a `width` × `height` upright frame (nil until all six are in).
    public func pitchTaps(width: Int, height: Int) -> PitchTaps? {
        guard isComplete else { return nil }
        func px(_ t: PitchTapTarget) -> ImagePoint { ImagePoint(points[t.rawValue].u * Double(width), points[t.rawValue].v * Double(height)) }
        return PitchTaps(bowlerStumpsBase: px(.nearStumps), bowlerCreaseLeft: px(.nearCreaseLeft), bowlerCreaseRight: px(.nearCreaseRight),
                         batterStumpsBase: px(.farStumps), batterCreaseLeft: px(.farCreaseLeft), batterCreaseRight: px(.farCreaseRight))
    }

    /// The contract calibration (`TAP_STUMPS_BOTH_ENDS`) for the analysis input. The contract
    /// stores crease ends by off and leg side: from behind the bowler a right-hander's off side is
    /// on the left (the same rule `PitchTaps.from` reads back). The homography comes from the fit
    /// when there is one; the engine refits from the points either way.
    public func contractCalibration(battingHand: BattingHand, fitted: PitchCalibration?) -> Calibration? {
        guard isComplete else { return nil }
        func n(_ t: PitchTapTarget) -> [Double] { [points[t.rawValue].u, points[t.rawValue].v] }
        let offIsLeft = battingHand != .left
        let batOff = offIsLeft ? n(.farCreaseLeft) : n(.farCreaseRight)
        let batLeg = offIsLeft ? n(.farCreaseRight) : n(.farCreaseLeft)
        let bowlOff = offIsLeft ? n(.nearCreaseLeft) : n(.nearCreaseRight)
        let bowlLeg = offIsLeft ? n(.nearCreaseRight) : n(.nearCreaseLeft)
        let identity: [Double] = [1, 0, 0, 0, 1, 0, 0, 0, 1]
        return Calibration(method: .tapStumpsBothEnds,
                           imagePoints: [n(.farStumps), n(.nearStumps), batOff, batLeg],
                           homography: fitted?.camera.contractHomography(battingHand: battingHand) ?? identity,
                           extraImagePoints: [bowlOff, bowlLeg])
    }
}

// MARK: - Checking the taps

/// The result of checking a full set of taps against the engine's calibration.
public struct PitchTapCheck: Sendable {
    public enum Problem: Sendable, Equatable {
        /// The left and right ends of one popping crease look swapped.
        case creaseEndsSwapped(farEnd: Bool)
        /// The far stumps were tapped lower in the picture than the near ones (ends swapped).
        case endsSwapped
        /// One tap doesn't line up with the other five (two when either could explain it).
        case suspectTaps([PitchTapTarget])
        /// The taps don't fit a pitch seen from behind the bowler, and no single tap explains it.
        case poorFit
    }

    /// The fitted calibration, when the engine accepts the taps.
    public var calibration: PitchCalibration?
    public var problem: Problem?
    /// Taps the fit accepts but that the other five place somewhere else: a hint to check them,
    /// not a failure (a near-end slip can hide inside an acceptable fit).
    public var looseTaps: [PitchTapTarget] = []

    public var isUsable: Bool { calibration != nil && problem == nil }

    /// Above this overall fit error (pixels) the check looks for one tap to blame. A careful tap
    /// in the magnifier is within about 2 px (`PitchCalibration.tapSigmaPx`).
    static let looseFitPx = 2.5
    /// Without the wrong tap the other five must fit within this (pixels)...
    static let restFitPx = 3.0
    /// ...and put the wrong tap at least this far (pixels) from where it was tapped.
    static let missPx = 10.0

    /// Checks complete taps in a `width` × `height` upright frame with the same fit (and the same
    /// 8 px limit) the engine uses, so a set that passes here passes in the analysis.
    public static func check(_ taps: PitchTapSequence, width: Int, height: Int, maxRmsPx: Double = 8) -> PitchTapCheck? {
        guard let px = taps.pitchTaps(width: width, height: height) else { return nil }
        // Order mistakes first: they're the commonest and the easiest to explain.
        if px.batterStumpsBase.v >= px.bowlerStumpsBase.v { return PitchTapCheck(problem: .endsSwapped) }
        if px.bowlerCreaseLeft.u >= px.bowlerCreaseRight.u { return PitchTapCheck(problem: .creaseEndsSwapped(farEnd: false)) }
        if px.batterCreaseLeft.u >= px.batterCreaseRight.u { return PitchTapCheck(problem: .creaseEndsSwapped(farEnd: true)) }

        if let cal = try? PitchCalibration.fit(px, width: width, height: height, maxRmsPx: maxRmsPx) {
            let loose = cal.rmsErrorPx > looseFitPx ? blame(px, width: width, height: height) : []
            return PitchTapCheck(calibration: cal, looseTaps: loose)
        }
        let suspects = blame(px, width: width, height: height)
        return PitchTapCheck(problem: suspects.isEmpty ? .poorFit : .suspectTaps(suspects))
    }

    /// Fits the camera to five taps at a time. The tap whose removal leaves the other five fitting
    /// within tap noise, while they put it well away from where it was tapped, is the wrong one.
    /// Returns that tap, or the two best when both explain the misfit equally, or none.
    static func blame(_ taps: PitchTaps, width: Int, height: Int) -> [PitchTapTarget] {
        // `correspondences` lists the bowler's end first, then the batter's: the same order as the targets.
        let pairs = Array(taps.correspondences.prefix(6))
        var found: [(target: PitchTapTarget, rms: Double)] = []
        for target in PitchTapTarget.allCases {
            let rest = pairs.enumerated().filter { $0.offset != target.rawValue }.map(\.element)
            guard let cam = fitCamera(rest, width: width, height: height), cam.heightM > 0.2, cam.centre.y < 1.0 else { continue }
            let rms = PitchCalibration.rmsError(cam, rest)
            let (img, world) = pairs[target.rawValue]
            let (q, depth) = cam.project(world)
            let miss = depth > 0 ? ((q.u - img.u) * (q.u - img.u) + (q.v - img.v) * (q.v - img.v)).squareRoot() : .infinity
            if rms <= restFitPx, miss >= missPx { found.append((target, rms)) }
        }
        found.sort { $0.rms < $1.rms }
        guard let best = found.first else { return [] }
        if found.count > 1, found[1].rms <= 2 * best.rms + 0.5 { return [best.target, found[1].target] }
        return [best.target]
    }

    /// The engine's homography → camera → refinement, on any set of ground taps.
    static func fitCamera(_ pairs: [(ImagePoint, Vec3)], width: Int, height: Int) -> PitchCamera? {
        guard let h = PitchCalibration.homography(pairs.map { ($0.1.x, $0.1.y) }, pairs.map(\.0)) else { return nil }
        let longSide = Double(max(width, height))
        var starts = [0.67 * longSide]
        if let f = PitchCalibration.focalFromHomography(h, width: width, height: height), f > 0.3 * longSide, f < 3 * longSide {
            starts.append(f)
        }
        var best: (PitchCamera, Double)?
        for f0 in starts {
            guard let cam0 = PitchCalibration.decompose(h, focalPx: f0, width: width, height: height) else { continue }
            let (cam, cost, _) = PitchCalibration.refine(cam0, pairs, gravity: nil, fixedFocal: false)
            if best == nil || cost < best!.1 { best = (cam, cost) }
        }
        return best?.0
    }
}

// MARK: - The live overlay

/// The pitch outline the calibration screen draws over the frame as the taps go in, so a bad tap
/// shows straight away: the outline bends away from the real creases.
public struct PitchOverlay: Sendable, Equatable {
    /// Straight segments in normalised upright-frame coordinates.
    public var segments: [Segment]
    /// Where the taps not made yet should go, once four or more taps fix the ground plane.
    public var expected: [PitchTapTarget: ImagePoint]

    public init(segments: [Segment] = [], expected: [PitchTapTarget: ImagePoint] = [:]) {
        self.segments = segments
        self.expected = expected
    }

    public struct Segment: Sendable, Equatable {
        public var from: ImagePoint
        public var to: ImagePoint
        public var kind: Kind
        public enum Kind: Sendable, Equatable { case crease, edge, stumpLine }
    }

    /// Ground lines drawn (view-frame metres): the popping creases and the stump lines at both ends,
    /// the return creases, and the pitch's edges.
    static let lines: [((Double, Double), (Double, Double), Segment.Kind)] = {
        let far = PitchDimensions.stumpsToStumpsM, c = PitchDimensions.creaseToStumpsM, h = PitchDimensions.returnCreaseHalfWidthM
        let edge = 1.525   // the pitch is 3.05 m wide
        return [
            ((-h, c), (h, c), .crease), ((-h, far - c), (h, far - c), .crease),
            ((-h, 0), (h, 0), .stumpLine), ((-h, far), (h, far), .stumpLine),
            ((-h, -0.3), (-h, c + 0.3), .crease), ((h, -0.3), (h, c + 0.3), .crease),
            ((-h, far - c - 0.3), (-h, far + 0.3), .crease), ((h, far - c - 0.3), (h, far + 0.3), .crease),
            ((-edge, -0.3), (-edge, far + 0.3), .edge), ((edge, -0.3), (edge, far + 0.3), .edge),
        ]
    }()

    /// The outline for the taps so far. Before four taps only the near crease (once both its ends
    /// are in) is drawn; from four taps a ground-plane homography projects the whole pitch; with
    /// all six and a fitted calibration, the engine's camera does.
    public static func make(_ taps: PitchTapSequence, fitted: PitchCalibration? = nil) -> PitchOverlay {
        var out = PitchOverlay(segments: [], expected: [:])
        if let cal = fitted {
            let w = Double(cal.camera.width), h = Double(cal.camera.height)
            let m = cal.camera.groundHomography
            out.fill(using: m, scaleU: 1 / w, scaleV: 1 / h, taps: taps)
            return out
        }
        let tapped = PitchTapTarget.allCases.prefix(taps.points.count)
        guard tapped.count >= 4 else {
            if let l = taps.point(.nearCreaseLeft), let r = taps.point(.nearCreaseRight) {
                out.segments.append(Segment(from: l, to: r, kind: .crease))
            }
            return out
        }
        guard let m = PitchCalibration.homography(tapped.map(\.ground), tapped.map { taps.points[$0.rawValue] }) else { return out }
        out.fill(using: m, scaleU: 1, scaleV: 1, taps: taps)
        return out
    }

    private mutating func fill(using m: Mat3, scaleU: Double, scaleV: Double, taps: PitchTapSequence) {
        // The plane's horizon: points must project with the same sign as the near stumps (in front of the camera).
        let sign = (m * Vec3(0, 0, 1)).z >= 0 ? 1.0 : -1.0
        func project(_ p: (Double, Double)) -> ImagePoint? {
            let q = m * Vec3(p.0, p.1, 1)
            guard q.z * sign > 1e-9 else { return nil }
            return ImagePoint(q.x / q.z * scaleU, q.y / q.z * scaleV)
        }
        for (a, b, kind) in Self.lines {
            if let p = project(a), let q = project(b) { segments.append(Segment(from: p, to: q, kind: kind)) }
        }
        for target in PitchTapTarget.allCases where target.rawValue >= taps.points.count {
            if let p = project(target.ground) { expected[target] = p }
        }
    }

    /// The image point (normalised) of a ground point in view-frame metres under this overlay's
    /// projection; for tests and the debug frame.
    public static func project(_ taps: PitchTapSequence, x: Double, y: Double, fitted: PitchCalibration? = nil) -> ImagePoint? {
        let m: Mat3, su: Double, sv: Double
        if let cal = fitted {
            m = cal.camera.groundHomography; su = 1 / Double(cal.camera.width); sv = 1 / Double(cal.camera.height)
        } else {
            let tapped = PitchTapTarget.allCases.prefix(taps.points.count)
            guard tapped.count >= 4,
                  let h = PitchCalibration.homography(tapped.map(\.ground), tapped.map { taps.points[$0.rawValue] }) else { return nil }
            m = h; su = 1; sv = 1
        }
        let q = m * Vec3(x, y, 1)
        guard abs(q.z) > 1e-12 else { return nil }
        return ImagePoint(q.x / q.z * su, q.y / q.z * sv)
    }
}
