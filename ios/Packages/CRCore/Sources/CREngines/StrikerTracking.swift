import Foundation
import CRContract

// Two-pass "striker crop" (docs/plans/2026-10-18-analysis-rescue.md, step A), the pure part.
//
// Body pose on the whole frame fails when the batter is small: in a 4K portrait match video
// filmed behind the bowler the striker is about 7 % of the frame height, so Vision's internal
// downscale leaves a few dozen pixels and nearer people (bowler, umpire) win. The Vision layer
// (`CRPoseVision`) therefore finds people about twice a second, this tracker picks and follows
// the striker, and pose runs on a padded crop around them. Everything here is Foundation-only
// so it is tested with synthetic boxes.

/// A rectangle in normalised coordinates of the upright frame: origin top-left, `y` down, 0...1.
public struct NormRect: Sendable, Equatable, Codable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var area: Double { max(0, width) * max(0, height) }
    /// Where the person stands: the middle of the box's bottom edge.
    public var foot: PoseVector { PoseVector(x: midX, y: maxY) }

    public func intersection(_ o: NormRect) -> NormRect? {
        let x0 = max(x, o.x), y0 = max(y, o.y), x1 = min(maxX, o.maxX), y1 = min(maxY, o.maxY)
        guard x1 > x0, y1 > y0 else { return nil }
        return NormRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// The part of the frame (0...1) this rectangle covers.
    public var clampedToFrame: NormRect {
        let x0 = clamp(x), y0 = clamp(y), x1 = clamp(maxX), y1 = clamp(maxY)
        return NormRect(x: x0, y: y0, width: max(0, x1 - x0), height: max(0, y1 - y0))
    }
}

/// Why the striker's body could not be measured in a frame. `nil` on a frame means visible.
public enum StrikerGap: String, Codable, Sendable, Equatable {
    /// Someone much nearer the camera (usually the bowler) covers the striker.
    case hidden
    /// The striker is smaller than `StrikerThresholds.minSourceHeightPixels` in the source video:
    /// even a crop doesn't give the pose model enough pixels.
    case tooSmall
    /// Nobody was found where the striker should be.
    case notFound
}

public struct StrikerThresholds: Sendable, Equatable {
    /// Below this many source pixels tall the striker is "too far from camera" (no pose is guessed).
    public var minSourceHeightPixels = 120.0
    /// Crop padding around the striker's box, as a share of the box height on every side
    /// (0.3 each way = 60 % taller), so the bat, a long stride and a raised backlift fit.
    public var cropPadding = 0.3
    /// The crop is at least this wide relative to its height (in pixels), so a sideways stride fits.
    public var cropMinAspect = 0.75
    /// Exponential smoothing of the tracked box between detections (weight of the new detection).
    public var smoothing = 0.6
    /// A detection is the same person if its foot is within this many striker heights of the track.
    public var trackGateHeights = 0.5
    /// …and its height is within this factor of the track's.
    public var sizeRatioLimit = 1.8
    /// Someone this many times taller than the striker is nearer the camera: a bowler, umpire or
    /// fielder running past. Never the striker, and the one who hides them.
    public var nearPersonRatio = 2.0
    /// A near person covering this share of the striker's box hides them.
    public var hiddenOverlap = 0.35
    /// The striker's usual spot learns only from sightings within this many heights of it…
    public var homeRadiusHeights = 0.35
    /// …at this rate per detection.
    public var homeLearningRate = 0.05
    /// A track this many heights further from home than someone else on it switches to them.
    public var homeSwitchHeights = 0.3
    /// A track not confirmed by a detection for this long is dropped and searched for again.
    public var maxCoastSeconds = 1.5
    /// Without a calibration, behind the bowler: the far end of the pitch is in this band of the
    /// frame's height (upper middle) and this horizontal band.
    public var farEndBandY: ClosedRange<Double> = 0.2...0.7
    public var farEndBandX: ClosedRange<Double> = 0.25...0.75
    /// Without a calibration, a striker at the far end is at most this tall (share of the frame).
    public var farEndMaxHeight = 0.25

    public init() {}
    public static let standard = StrikerThresholds()
}

/// Where the striker should be standing, from the user's setup.
public struct StrikerHint: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        /// A calibration gives the batting crease: the striker's feet are near `foot`, within `scale`.
        case calibrated(foot: PoseVector, scale: Double)
        /// Behind the bowler, no calibration: the person standing in the upper-middle of the frame,
        /// nearest the camera among the people at the far end (the keeper stands further back).
        case farEnd
        /// Side-on (or unknown): the batter is usually the biggest person near the centre.
        case nearCentre
    }
    public var kind: Kind

    public init(kind: Kind) { self.kind = kind }

    /// The hint for a session's setup. `calibration.imagePoints` are normalised top-left points:
    /// batting stumps, bowling stumps, then (optionally) the batting crease's off and leg ends.
    public static func make(cameraPosition: CameraPosition, calibration: Calibration?) -> StrikerHint {
        if let pts = calibration?.imagePoints, pts.count >= 2, pts[0].count >= 2, pts[1].count >= 2 {
            let stumps = PoseVector(x: pts[0][0], y: pts[0][1])
            let bowling = PoseVector(x: pts[1][0], y: pts[1][1])
            // The striker stands at the popping crease, 1.22 m in front of the stumps on a 20.12 m
            // pitch: about 6 % of the way towards the bowler's stumps in the image.
            var foot = stumps + (bowling - stumps) * 0.06
            if pts.count >= 4, pts[2].count >= 2, pts[3].count >= 2 {
                let mid = PoseVector(x: (pts[2][0] + pts[3][0]) / 2, y: (pts[2][1] + pts[3][1]) / 2)
                foot = PoseVector(x: (foot.x + mid.x) / 2, y: (foot.y + mid.y) / 2)
            }
            let scale = max(0.04, (bowling - stumps).length * 0.12)
            return StrikerHint(kind: .calibrated(foot: foot, scale: scale))
        }
        switch cameraPosition {
        case .behindBowler: return StrikerHint(kind: .farEnd)
        default: return StrikerHint(kind: .nearCentre)
        }
    }
}

/// One person box from the detector.
public struct PersonBox: Sendable, Equatable {
    public var rect: NormRect
    public var confidence: Double

    public init(rect: NormRect, confidence: Double = 1) {
        self.rect = rect
        self.confidence = confidence
    }
}

/// The tracker's answer for one detection pass: the striker's (smoothed) box, or why there is none.
public struct StrikerObservation: Sendable, Equatable {
    public var box: NormRect?
    public var gap: StrikerGap?

    public init(box: NormRect?, gap: StrikerGap?) {
        self.box = box
        self.gap = gap
    }
}

/// Picks the striker among the detected people and follows them between detections.
public struct StrikerTracker: Sendable {
    public let hint: StrikerHint
    public let thresholds: StrikerThresholds
    /// Source frame height in pixels (upright), for the "too far" rule.
    public let frameHeightPixels: Double
    /// Upright width ÷ height, so distances are compared in the same units both ways.
    public let aspect: Double

    public private(set) var track: NormRect?
    /// Other people of the striker's size seen near them at the last detection (the keeper, a
    /// slip). A detection closer to one of them than to the track is them, not the striker: the
    /// keeper standing a step away is the usual wrong pick when the striker bends or is covered.
    public private(set) var neighbours: [NormRect] = []
    /// Where the striker usually stands (feet), learned slowly from confirmed sightings. The
    /// striker comes back to the crease for every ball, so this is how a lost track is picked up
    /// again on the right person, and how a track that slid onto the keeper is corrected.
    public private(set) var home: PoseVector?
    private var lastConfirmed: Double = -.infinity

    public init(hint: StrikerHint, frameWidthPixels: Double, frameHeightPixels: Double,
                thresholds: StrikerThresholds = .standard) {
        self.hint = hint
        self.thresholds = thresholds
        self.frameHeightPixels = max(1, frameHeightPixels)
        self.aspect = frameHeightPixels > 0 ? frameWidthPixels / frameHeightPixels : 1
    }

    /// Feeds one detection pass: everyone found in the frame at `time`.
    public mutating func update(_ people: [PersonBox], time: Double) -> StrikerObservation {
        let t = thresholds
        if track != nil, time - lastConfirmed > t.maxCoastSeconds { track = nil; neighbours = [] }

        var picked = track.map { follow($0, among: people) } ?? acquire(among: people)
        if let p = picked, let better = atHome(instead: p, among: people) {
            picked = better
            track = nil   // a different person: jump, don't smooth
        }
        if let p = picked {
            let h = p.rect.height
            neighbours = people.filter { o in
                o != p && o.rect.height <= t.sizeRatioLimit * h && o.rect.height >= h / t.sizeRatioLimit
                    && distance(o.rect.foot, p.rect.foot) <= 3 * h
            }.map(\.rect)
            let new = p.rect
            if let old = track {
                let a = t.smoothing
                track = NormRect(x: old.x + (new.x - old.x) * a, y: old.y + (new.y - old.y) * a,
                                 width: old.width + (new.width - old.width) * a,
                                 height: old.height + (new.height - old.height) * a)
            } else {
                track = new
            }
            lastConfirmed = time
            if let h = home {
                // Only while standing near home, so walks between balls don't drag it away.
                if distance(new.foot, h) <= t.homeRadiusHeights * new.height {
                    home = h + (new.foot - h) * t.homeLearningRate
                }
            } else {
                home = new.foot
            }
            if new.height * frameHeightPixels < t.minSourceHeightPixels {
                return StrikerObservation(box: track, gap: .tooSmall)
            }
            return StrikerObservation(box: track, gap: nil)
        }

        // Not seen this pass. Hidden if someone near the camera covers where the striker was.
        guard let track else { return StrikerObservation(box: nil, gap: .notFound) }
        return StrikerObservation(box: track, gap: covering(track, people) ? .hidden : .notFound)
    }

    /// Moves the track to where the pose model just found the striker (between detections), so a
    /// stride or a walk doesn't leave the crop behind. `rect` is the confident joints' extent.
    public mutating func refine(with rect: NormRect) {
        guard let track, rect.height > 0.4 * track.height, rect.height < 1.5 * track.height else { return }
        let a = thresholds.smoothing * 0.5
        // Joints stop short of the crown and the soles, so only the centre moves, not the size.
        self.track = NormRect(x: track.x + (rect.midX - track.midX) * a, y: track.y + (rect.midY - track.midY) * a,
                              width: track.width, height: track.height)
    }

    // MARK: Picking

    func isNear(_ p: PersonBox, reference height: Double) -> Bool {
        p.rect.height >= thresholds.nearPersonRatio * height
    }

    func follow(_ track: NormRect, among people: [PersonBox]) -> PersonBox? {
        let t = thresholds
        return people.filter { p in
            let ratio = p.rect.height / max(track.height, 1e-6)
            guard ratio <= t.sizeRatioLimit, ratio >= 1 / t.sizeRatioLimit else { return false }
            return distance(p.rect.foot, track.foot) <= t.trackGateHeights * track.height
                && !isNeighbour(p.rect, track: track)
        }.min { distance($0.rect.foot, track.foot) < distance($1.rect.foot, track.foot) }
    }

    /// True when `rect` is nearer one of the striker's neighbours than the striker's track.
    public func isNeighbour(_ rect: NormRect, track: NormRect) -> Bool {
        let c = PoseVector(x: rect.midX, y: rect.midY)
        let own = distance(c, PoseVector(x: track.midX, y: track.midY))
        return neighbours.contains { distance(c, PoseVector(x: $0.midX, y: $0.midY)) < own }
    }

    /// Someone else standing on the striker's usual spot while `p` is clearly off it: the track
    /// slid onto a neighbour (or re-acquired the wrong person) and the striker is back.
    func atHome(instead p: PersonBox, among people: [PersonBox]) -> PersonBox? {
        guard let home else { return nil }
        let t = thresholds, h = p.rect.height
        let mine = distance(p.rect.foot, home)
        guard mine > t.homeSwitchHeights * h else { return nil }
        return people.filter { o in
            o != p && o.rect.height <= t.sizeRatioLimit * h && o.rect.height >= h / t.sizeRatioLimit
                && distance(o.rect.foot, home) <= t.homeRadiusHeights * o.rect.height
                && distance(o.rect.foot, home) + t.homeSwitchHeights * h < mine
        }.min { distance($0.rect.foot, home) < distance($1.rect.foot, home) }
    }

    func acquire(among people: [PersonBox]) -> PersonBox? {
        let t = thresholds
        if let home {
            let near = people.filter { distance($0.rect.foot, home) <= t.homeRadiusHeights * 3 * $0.rect.height }
            if let best = near.min(by: { distance($0.rect.foot, home) < distance($1.rect.foot, home) }) { return best }
        }
        switch hint.kind {
        case .calibrated(let foot, let scale):
            // Nearest the batting crease. Someone much taller than the others there is nearer the
            // camera (the bowler running in), whose feet can't be at the far crease.
            let near = people.filter { distance($0.rect.foot, foot) <= max(scale, 1.5 * $0.rect.height) }
            let typical = median(near.map(\.rect.height)) ?? 0
            return near.filter { !isNear($0, reference: typical) }
                .min { distance($0.rect.foot, foot) < distance($1.rect.foot, foot) }
        case .farEnd:
            let far = people.filter { p in
                t.farEndBandY.contains(p.rect.foot.y) && t.farEndBandX.contains(p.rect.midX) && p.rect.height <= t.farEndMaxHeight
            }
            // The far end's people (striker, keeper, a slip): the striker stands at the popping
            // crease, in front of the keeper, so lowest in the image of the group nearest the middle.
            guard let central = far.min(by: { abs($0.rect.midX - 0.5) < abs($1.rect.midX - 0.5) }) else { return nil }
            let group = far.filter { abs($0.rect.maxY - central.rect.maxY) <= central.rect.height
                && abs($0.rect.midX - central.rect.midX) * aspect <= 1.5 * central.rect.height }
            return group.max { $0.rect.maxY < $1.rect.maxY }
        case .nearCentre:
            return people.max { ($0.rect.height - 0.5 * abs($0.rect.midX - 0.5)) < ($1.rect.height - 0.5 * abs($1.rect.midX - 0.5)) }
        }
    }

    func covering(_ track: NormRect, _ people: [PersonBox]) -> Bool {
        people.contains { p in
            guard isNear(p, reference: track.height), let i = p.rect.intersection(track) else { return false }
            return i.area >= thresholds.hiddenOverlap * track.area
        }
    }

    /// Distance in isotropic units (normalised height).
    func distance(_ a: PoseVector, _ b: PoseVector) -> Double {
        let dx = (a.x - b.x) * aspect, dy = a.y - b.y
        return (dx * dx + dy * dy).squareRoot()
    }
}

/// The crop pose runs on, and the mapping of its joints back to the whole frame.
public enum StrikerCrop {
    /// The padded region around the striker's box, in normalised top-left frame coordinates.
    public static func region(around box: NormRect, frameWidthPixels: Double, frameHeightPixels: Double,
                              thresholds t: StrikerThresholds = .standard) -> NormRect {
        let pad = t.cropPadding * box.height
        let height = box.height + 2 * pad
        let aspect = frameHeightPixels > 0 ? frameWidthPixels / frameHeightPixels : 1
        // Width in pixels at least `cropMinAspect` × the height in pixels.
        let width = max(box.width + 2 * pad / aspect, t.cropMinAspect * height / aspect)
        var r = NormRect(x: box.midX - width / 2, y: box.midY - height / 2, width: width, height: height)
        // Slide back inside the frame before clipping, so a striker at an edge keeps a full crop.
        if r.x < 0 { r.x = 0 }
        if r.maxX > 1 { r.x = max(0, 1 - r.width) }
        if r.y < 0 { r.y = 0 }
        if r.maxY > 1 { r.y = max(0, 1 - r.height) }
        return r.clampedToFrame
    }

    /// A point the pose model reported normalised to `region` with Vision's bottom-left origin,
    /// as a top-left normalised point of the whole frame.
    public static func toFrame(regionX u: Double, regionY v: Double, region r: NormRect) -> PoseVector {
        PoseVector(x: r.x + u * r.width, y: r.y + (1 - v) * r.height)
    }

    /// The region as Vision's `regionOfInterest` (normalised, bottom-left origin).
    public static func visionRect(_ r: NormRect) -> NormRect {
        NormRect(x: r.x, y: 1 - r.maxY, width: r.width, height: r.height)
    }

    /// Where to look for the striker when nobody is being followed: overlapping square-ish tiles
    /// (in pixels) about a third of the frame's long side, so a 7 %-tall batter is about a fifth
    /// of a tile, which the pose model handles well. Measured on the founder's 4K match video:
    /// Vision's person detector on the whole frame misses people that small entirely.
    public static func searchTiles(hint: StrikerHint, frameWidthPixels w: Double, frameHeightPixels h: Double,
                                   thresholds t: StrikerThresholds = .standard) -> [NormRect] {
        guard w > 0, h > 0 else { return [NormRect(x: 0, y: 0, width: 1, height: 1)] }
        let side = max(w, h) / 3.5                      // tile side, pixels
        let tw = min(1, side / w), th = min(1, side / h)  // normalised
        let area: NormRect
        switch hint.kind {
        case .calibrated(let foot, let scale):
            // Around the batting crease: the striker's whole body is above their feet.
            let half = max(scale, th)
            area = NormRect(x: foot.x - half * h / w, y: foot.y - 1.6 * half, width: 2 * half * h / w, height: 2.2 * half)
        case .farEnd:
            area = NormRect(x: t.farEndBandX.lowerBound - 0.1, y: t.farEndBandY.lowerBound - 0.1,
                            width: t.farEndBandX.upperBound - t.farEndBandX.lowerBound + 0.2,
                            height: t.farEndBandY.upperBound - t.farEndBandY.lowerBound + 0.1)
        case .nearCentre:
            area = NormRect(x: 0, y: 0, width: 1, height: 1)
        }
        let a = area.clampedToFrame
        // Tile starts along one axis: overlapping by at least half a tile, evenly spread.
        func starts(_ lo: Double, _ len: Double, _ tile: Double) -> [Double] {
            guard len > tile + 1e-9 else { return [max(0, min(lo + len / 2 - tile / 2, 1 - tile))] }
            let n = Int(((len - tile) / (tile * 0.5)).rounded(.up)) + 1
            return (0..<n).map { i in lo + (len - tile) * Double(i) / Double(n - 1) }
        }
        return starts(a.y, a.height, th).flatMap { y in
            starts(a.x, a.width, tw).map { x in NormRect(x: x, y: y, width: tw, height: th).clampedToFrame }
        }
    }

    /// A person's whole-body box from their confident joints' extent: joints stop short of the
    /// top of the head and the soles, so the box grows a little up and down.
    public static func personBox(jointExtent e: NormRect, frameWidthPixels w: Double, frameHeightPixels h: Double) -> NormRect {
        let height = e.height * 1.13
        let width = max(e.width, 0.3 * height * h / max(w, 1))
        return NormRect(x: e.midX - width / 2, y: e.y - e.height * 0.08, width: width, height: height)
    }
}
