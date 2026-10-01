import Foundation
import CRContract

/// How far the ball went: inside the 30-yard circle, beyond it, or to the rope.
public enum ShotDistance: String, Codable, Sendable, CaseIterable {
    case inner, outer, boundary
}

/// The stroke played. Unknown values (from a newer app) decode as `.other`: a shot is an
/// annotation, never part of the score, so it must not stop a match from loading.
public enum StrokeType: String, Codable, Sendable, CaseIterable {
    case drive, cut, pull, hook, flick, glance, sweep, reverseSweep, loft, defence, edge, other

    public init(from decoder: Decoder) throws {
        self = StrokeType(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other
    }
}

/// Where a ball went, in the **batter frame**: `angleDeg` 0 is straight back past the bowler,
/// positive is the off side, negative the leg side, ±180 straight behind the keeper. The same
/// numbers mean the same place for right- and left-handers; only the drawing is mirrored.
///
/// JSON: `{"angleDeg": 35, "distance": "outer", "type": "drive"}` (`type` may be null).
public struct ShotPlacement: Codable, Sendable, Hashable {
    /// Whole degrees in -179...180.
    public var angleDeg: Int
    public var distance: ShotDistance
    public var type: StrokeType?

    public init(angleDeg: Int, distance: ShotDistance, type: StrokeType? = nil) {
        self.angleDeg = Self.normalize(angleDeg)
        self.distance = distance
        self.type = type
    }

    /// From a (possibly fractional or out-of-range) angle, rounded to whole degrees.
    public init(angle: Double, distance: ShotDistance, type: StrokeType? = nil) {
        self.init(angleDeg: Int(angle.rounded()), distance: distance, type: type)
    }

    /// Wraps any angle into -179...180.
    public static func normalize(_ angle: Int) -> Int {
        var a = angle % 360
        if a > 180 { a -= 360 }
        if a <= -180 { a += 360 }
        return a
    }

    public var region: ShotRegion { ShotRegion(angleDeg: angleDeg) }
    public var isOffSide: Bool { angleDeg > 0 && angleDeg < 180 }

    // MARK: Drawing frame (mirroring)

    /// The angle as drawn on a field seen from behind the batter (straight up the screen,
    /// positive = to the right). A right-hander's off side is on the right; a left-hander's
    /// is mirrored onto the left. Unknown hand draws as a right-hander.
    public static func viewAngle(batterAngle: Double, hand: BattingHand?) -> Double {
        hand == .left ? -batterAngle : batterAngle
    }

    /// Inverse of `viewAngle` (the mirror is its own inverse): a tap on the drawing back to
    /// the batter frame.
    public static func batterAngle(viewAngle: Double, hand: BattingHand?) -> Double {
        hand == .left ? -viewAngle : viewAngle
    }

    public func viewAngle(for hand: BattingHand?) -> Double {
        Self.viewAngle(batterAngle: Double(angleDeg), hand: hand)
    }

    // MARK: Codable (every key written; `type` may be omitted or null)

    private enum CodingKeys: String, CodingKey { case angleDeg, distance, type }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try c.decode(Double.self, forKey: .angleDeg)
        guard raw.isFinite else {
            throw DecodingError.dataCorruptedError(forKey: .angleDeg, in: c, debugDescription: "angleDeg must be a number")
        }
        angleDeg = Self.normalize(Int(raw.rounded()))
        distance = try c.decode(ShotDistance.self, forKey: .distance)
        type = try c.decodeIfPresent(StrokeType.self, forKey: .type)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(angleDeg, forKey: .angleDeg)
        try c.encode(distance, forKey: .distance)
        try c.encode(type, forKey: .type)
    }
}

/// The named fielding regions of a wagon wheel, by batter-frame angle. Order runs clockwise
/// for a right-hander seen from behind the batter, starting straight.
public enum ShotRegion: String, Codable, Sendable, CaseIterable, Comparable {
    case straight, midOff, cover, point, thirdMan, fineLeg, squareLeg, midWicket, midOn

    /// Batter-frame angle range `[lower, upper)`; fine leg and third man meet behind the keeper.
    public var range: ClosedRange<Double> {
        switch self {
        case .straight: -15...15
        case .midOff: 15...40
        case .cover: 40...75
        case .point: 75...110
        case .thirdMan: 110...180
        case .fineLeg: -180 ... -125
        case .squareLeg: -125 ... -75
        case .midWicket: -75 ... -40
        case .midOn: -40 ... -15
        }
    }

    /// Where a region pick (e.g. from the VoiceOver list) puts the ball.
    public var centreAngle: Int {
        switch self {
        case .straight: 0
        case .midOff: 28
        case .cover: 58
        case .point: 92
        case .thirdMan: 140
        case .fineLeg: -150
        case .squareLeg: -100
        case .midWicket: -58
        case .midOn: -28
        }
    }

    public init(angleDeg: Int) {
        let a = Double(ShotPlacement.normalize(angleDeg))
        // Half-open ranges so each angle has exactly one region; 180 belongs to third man.
        if a == 180 { self = .thirdMan; return }
        self = Self.allCases.first { $0.range.lowerBound <= a && a < $0.range.upperBound } ?? .thirdMan
    }

    public var title: String {
        switch self {
        case .straight: "Straight"
        case .midOff: "Mid-off"
        case .cover: "Cover"
        case .point: "Point"
        case .thirdMan: "Third man"
        case .fineLeg: "Fine leg"
        case .squareLeg: "Square leg"
        case .midWicket: "Mid-wicket"
        case .midOn: "Mid-on"
        }
    }

    public var isOffSide: Bool {
        switch self {
        case .midOff, .cover, .point, .thirdMan: true
        default: false
        }
    }

    /// The stroke most often played into this region, preselected in the field-map sheet.
    public var defaultShot: StrokeType {
        switch self {
        case .straight, .midOff, .cover, .midOn: .drive
        case .point, .thirdMan: .cut
        case .fineLeg: .glance
        case .squareLeg: .pull
        case .midWicket: .flick
        }
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
    }
}

// MARK: - Shots in a match

/// A ball with a recorded placement, with who faced it (derived by replaying the events).
public struct PlacedShot: Sendable, Hashable {
    public var matchID: String
    /// 0-based innings index.
    public var innings: Int
    public var batter: PlayerID
    public var bowler: PlayerID?
    /// Runs off the bat (`batRuns`).
    public var runs: Int
    public var isBoundary: Bool
    public var shot: ShotPlacement

    public init(matchID: String, innings: Int, batter: PlayerID, bowler: PlayerID?, runs: Int, isBoundary: Bool, shot: ShotPlacement) {
        self.matchID = matchID
        self.innings = innings
        self.batter = batter
        self.bowler = bowler
        self.runs = runs
        self.isBoundary = isBoundary
        self.shot = shot
    }
}

extension Match {
    /// Sets (or clears) the placement of the ball at `eventIndex`. A placement never changes
    /// the score, so no replay is needed. Returns `false` (and changes nothing) unless that
    /// event is a delivery the striker could have hit: not a wide and not a retirement.
    ///
    /// On a corrected ball the placement is stored on the latest correction of it (the ball
    /// as it stands), since that is the ball replay uses.
    @discardableResult
    public mutating func setShot(_ shot: ShotPlacement?, forEventAt eventIndex: Int) -> Bool {
        guard events.indices.contains(eventIndex), case let .ball(recorded) = events[eventIndex],
              !recorded.isRetirement else { return false }
        if let c = events.indices.last(where: { i in
            if case let .correction(c) = events[i], c.edit.target == eventIndex { return true }
            return false
        }), case var .correction(correction) = events[c], case .ball(let target, var ball, let striker, let bowler, let newBatter) = correction.edit {
            guard ball.extra != .wide else { return false }
            ball.shot = shot
            correction.edit = .ball(target: target, ball: ball, striker: striker, bowler: bowler, newBatter: newBatter)
            replaceEvent(at: c, with: .correction(correction))
            return true
        }
        guard recorded.extra != .wide else { return false }
        var ball = recorded
        ball.shot = shot
        replaceEvent(at: eventIndex, with: .ball(ball))
        return true
    }

    /// Every ball with a placement (after corrections), with the striker who faced it. Replay
    /// stops quietly at the first illegal event (like `CareerStats`, which skips matches that
    /// don't replay).
    public func placedShots() -> [PlacedShot] {
        deliveries().compactMap { d in
            guard let shot = d.ball.shot, !d.ball.isRetirement else { return nil }
            return PlacedShot(matchID: id, innings: d.innings, batter: d.striker, bowler: d.bowler,
                              runs: d.ball.batRuns, isBoundary: d.ball.isBoundary, shot: shot)
        }
    }
}

/// Runs and shot counts per region: a wagon wheel as numbers (and its VoiceOver summary).
public struct ShotZones: Sendable, Hashable {
    public struct Zone: Sendable, Hashable {
        public var region: ShotRegion
        public var shots: Int
        public var runs: Int
        public var fours: Int
        public var sixes: Int
    }

    /// Every region, in `ShotRegion` order (zero rows included).
    public var zones: [Zone]
    public var totalShots: Int { zones.reduce(0) { $0 + $1.shots } }
    public var totalRuns: Int { zones.reduce(0) { $0 + $1.runs } }

    public init(_ shots: [PlacedShot]) {
        var byRegion: [ShotRegion: Zone] = [:]
        for r in ShotRegion.allCases { byRegion[r] = Zone(region: r, shots: 0, runs: 0, fours: 0, sixes: 0) }
        for s in shots {
            let r = s.shot.region
            byRegion[r]!.shots += 1
            byRegion[r]!.runs += s.runs
            if s.isBoundary && s.runs == 4 { byRegion[r]!.fours += 1 }
            if s.isBoundary && s.runs == 6 { byRegion[r]!.sixes += 1 }
        }
        zones = ShotRegion.allCases.map { byRegion[$0]! }
    }

    /// Share of runs scored on the off side (nil with no runs).
    public var offSideShare: Double? {
        let runs = totalRuns
        guard runs > 0 else { return nil }
        return Double(zones.filter { $0.region.isOffSide }.reduce(0) { $0 + $1.runs }) / Double(runs)
    }

    /// Regions with runs, most runs first (ties keep region order).
    public var ranked: [Zone] {
        zones.enumerated().filter { $0.element.runs > 0 }
            .sorted { $0.element.runs != $1.element.runs ? $0.element.runs > $1.element.runs : $0.offset < $1.offset }
            .map(\.element)
    }
}
