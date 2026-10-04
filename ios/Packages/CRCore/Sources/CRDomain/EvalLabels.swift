import Foundation
import CRContract

// The evaluation set's label file (Cycle 2 #1, docs/ML.md §5). One file per clip, stored NEXT TO
// THE CLIP as `<clip>.labels.json` and never committed: only its schema
// (`ml/eval/labels.schema.json`) and a synthetic example live in git. Written by hand with
// `ml/eval/label.py`; read by `make eval`.
//
// Frames are numbered from presentation time: frame = round(seconds × clip.fps). Pixels are in the
// upright frame (portrait 1080 × 1920 for a phone held upright), like the calibration taps.

/// A human's answer for one field: a value, or "can't tell" (`CANT_TELL` in the file).
public enum EvalLabel<Value: Equatable & Sendable>: Equatable, Sendable {
    case value(Value)
    case cantTell

    public var value: Value? {
        if case .value(let v) = self { return v }
        return nil
    }
}

extension EvalLabel: Codable where Value: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .cantTell; return }
        if let s = try? c.decode(String.self), s == EvalLabelFile.cantTell { self = .cantTell; return }
        self = .value(try c.decode(Value.self))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .value(let v): try c.encode(v)
        case .cantTell: try c.encode(EvalLabelFile.cantTell)
        }
    }
}

/// The batter's first movement as a person labels it (no `ACROSS`: not reported by any engine yet).
public enum MovementLabel: String, Codable, Sendable, CaseIterable {
    case forward = "FORWARD", back = "BACK", none = "NONE"
}

public enum YesNoLabel: String, Codable, Sendable, CaseIterable {
    case yes = "YES", no = "NO"
}

public enum BalanceLabel: String, Codable, Sendable, CaseIterable {
    case balanced = "BALANCED", fallingAway = "FALLING_AWAY"
}

/// Where the ball bounced, in the clip's upright pixels: seen at a frame, not visible (a full toss,
/// or hidden by the batter), or can't tell.
public enum BounceLabel: Equatable, Sendable, Codable {
    case seen(frame: Int, u: Double, v: Double)
    case notVisible
    case cantTell

    private struct Seen: Codable { var frame: Int; var u: Double; var v: Double }

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) {
            switch s {
            case "NOT_VISIBLE": self = .notVisible
            case EvalLabelFile.cantTell: self = .cantTell
            default: throw DecodingError.dataCorruptedError(in: c, debugDescription: "bounce must be {frame,u,v}, NOT_VISIBLE or CANT_TELL")
            }
            return
        }
        if c.decodeNil() { self = .cantTell; return }
        let s = try c.decode(Seen.self)
        self = .seen(frame: s.frame, u: s.u, v: s.v)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .seen(let f, let u, let v): try c.encode(Seen(frame: f, u: u, v: v))
        case .notVisible: try c.encode("NOT_VISIBLE")
        case .cantTell: try c.encode(EvalLabelFile.cantTell)
        }
    }
}

/// One delivery as a person labelled it.
public struct LabelledDelivery: Codable, Sendable, Equatable {
    public var id: String
    public var releaseFrame: EvalLabel<Int>
    public var bounce: BounceLabel
    public var firstMovement: EvalLabel<MovementLabel>
    public var headMoved: EvalLabel<YesNoLabel>
    public var balanceAtContact: EvalLabel<BalanceLabel>
    /// The person's estimate of the length zone, until tape-mark ground truth exists (D5).
    public var lengthBand: EvalLabel<LengthZone>
    /// Ground truth from tape marks (validation day), metres from the batter's stumps. Nil until then.
    public var lengthM: Double?
    public var notes: String?

    public init(id: String, releaseFrame: EvalLabel<Int>, bounce: BounceLabel = .cantTell,
                firstMovement: EvalLabel<MovementLabel> = .cantTell, headMoved: EvalLabel<YesNoLabel> = .cantTell,
                balanceAtContact: EvalLabel<BalanceLabel> = .cantTell, lengthBand: EvalLabel<LengthZone> = .cantTell,
                lengthM: Double? = nil, notes: String? = nil) {
        self.id = id
        self.releaseFrame = releaseFrame
        self.bounce = bounce
        self.firstMovement = firstMovement
        self.headMoved = headMoved
        self.balanceAtContact = balanceAtContact
        self.lengthBand = lengthBand
        self.lengthM = lengthM
        self.notes = notes
    }

    enum CodingKeys: String, CodingKey {
        case id, releaseFrame, bounce, firstMovement, headMoved, balanceAtContact, lengthBand, lengthM, notes
    }

    /// A field that's missing is "can't tell", so a half-labelled file still reads.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        releaseFrame = try c.decodeIfPresent(EvalLabel<Int>.self, forKey: .releaseFrame) ?? .cantTell
        bounce = try c.decodeIfPresent(BounceLabel.self, forKey: .bounce) ?? .cantTell
        firstMovement = try c.decodeIfPresent(EvalLabel<MovementLabel>.self, forKey: .firstMovement) ?? .cantTell
        headMoved = try c.decodeIfPresent(EvalLabel<YesNoLabel>.self, forKey: .headMoved) ?? .cantTell
        balanceAtContact = try c.decodeIfPresent(EvalLabel<BalanceLabel>.self, forKey: .balanceAtContact) ?? .cantTell
        lengthBand = try c.decodeIfPresent(EvalLabel<LengthZone>.self, forKey: .lengthBand) ?? .cantTell
        lengthM = try c.decodeIfPresent(Double.self, forKey: .lengthM)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
    }
}

/// A clip's labels: what the clip is, how it was filmed, its calibration taps and its deliveries.
public struct EvalLabelFile: Codable, Sendable, Equatable {
    public static let schemaID = "crickroutes.eval-labels"
    /// The label version this code reads. A newer file is refused rather than half-read.
    public static let supportedVersion = 1
    public static let cantTell = "CANT_TELL"

    public struct Clip: Codable, Sendable, Equatable {
        public var file: String
        public var fps: Double
        public var width: Int
        public var height: Int

        public init(file: String, fps: Double, width: Int, height: Int) {
            self.file = file
            self.fps = fps
            self.width = width
            self.height = height
        }
    }

    public struct Setup: Codable, Sendable, Equatable {
        public var cameraPosition: CameraPosition
        public var battingHand: BattingHand
        public var bowlerType: BowlerType
        public var captureProfile: CaptureProfile
        public var mode: SessionMode

        public init(cameraPosition: CameraPosition, battingHand: BattingHand, bowlerType: BowlerType,
                    captureProfile: CaptureProfile = .tripodNets, mode: SessionMode = .nets) {
            self.cameraPosition = cameraPosition
            self.battingHand = battingHand
            self.bowlerType = bowlerType
            self.captureProfile = captureProfile
            self.mode = mode
        }
    }

    /// Both-ends calibration taps in upright pixels, used from `fromSeconds` until the next
    /// segment (a phone that moved between balls needs a new set).
    public struct CalibrationSegment: Codable, Sendable, Equatable {
        public enum Tap: String, CaseIterable, Sendable {
            case nearStumps, nearCreaseLeft, nearCreaseRight, farStumps, farCreaseLeft, farCreaseRight, nearStumpsTop, farStumpsTop
        }

        public var fromSeconds: Double
        public var taps: [String: [Double]]
        public var note: String?

        public init(fromSeconds: Double, taps: [Tap: (Double, Double)], note: String? = nil) {
            self.fromSeconds = fromSeconds
            self.taps = Dictionary(uniqueKeysWithValues: taps.map { ($0.key.rawValue, [$0.value.0, $0.value.1]) })
            self.note = note
        }

        public func point(_ t: Tap) -> (u: Double, v: Double)? {
            guard let p = taps[t.rawValue], p.count == 2 else { return nil }
            return (p[0], p[1])
        }

        /// The contract calibration (`TAP_STUMPS_BOTH_ENDS`, normalised points) the engine reads,
        /// laid out as `PitchTapSequence.contractCalibration` does, plus the stump tops when tapped.
        /// The homography is a placeholder: the engine refits from the points.
        public func contractCalibration(width: Int, height: Int, battingHand: BattingHand) -> Calibration? {
            func n(_ t: Tap) -> [Double]? { point(t).map { [$0.u / Double(width), $0.v / Double(height)] } }
            guard let farStumps = n(.farStumps), let nearStumps = n(.nearStumps),
                  let farL = n(.farCreaseLeft), let farR = n(.farCreaseRight),
                  let nearL = n(.nearCreaseLeft), let nearR = n(.nearCreaseRight) else { return nil }
            let offIsLeft = battingHand != .left
            var extra = [offIsLeft ? nearL : nearR, offIsLeft ? nearR : nearL]
            if let farTop = n(.farStumpsTop), let nearTop = n(.nearStumpsTop) { extra += [farTop, nearTop] }
            return Calibration(method: .tapStumpsBothEnds,
                               imagePoints: [farStumps, nearStumps, offIsLeft ? farL : farR, offIsLeft ? farR : farL],
                               homography: [1, 0, 0, 0, 1, 0, 0, 0, 1], extraImagePoints: extra)
        }
    }

    public struct Labelling: Codable, Sendable, Equatable {
        /// Who labelled: "founder", "Nia (agent), first pass", …
        public var by: String
        public var date: String
        public var reviewedByFounder: Bool
        /// Whether the labeller had not seen any engine output for this clip first.
        public var blind: Bool
        public var notes: String?

        public init(by: String, date: String, reviewedByFounder: Bool, blind: Bool, notes: String? = nil) {
            self.by = by
            self.date = date
            self.reviewedByFounder = reviewedByFounder
            self.blind = blind
            self.notes = notes
        }
    }

    public var schema: String
    public var version: Int
    public var clip: Clip
    public var setup: Setup
    public var calibrations: [CalibrationSegment]
    public var labelling: Labelling
    public var deliveries: [LabelledDelivery]

    public init(clip: Clip, setup: Setup, calibrations: [CalibrationSegment] = [], labelling: Labelling,
                deliveries: [LabelledDelivery]) {
        self.schema = Self.schemaID
        self.version = Self.supportedVersion
        self.clip = clip
        self.setup = setup
        self.calibrations = calibrations
        self.labelling = labelling
        self.deliveries = deliveries
    }

    public enum ReadError: Error, Equatable {
        case notALabelFile(String?)
        case unsupportedVersion(Int)
    }

    /// Reads a label file, refusing anything that isn't one or is newer than this code understands.
    public static func decode(_ data: Data) throws -> EvalLabelFile {
        struct Header: Decodable { var schema: String?; var version: Int? }
        let header = try JSONDecoder().decode(Header.self, from: data)
        guard header.schema == schemaID else { throw ReadError.notALabelFile(header.schema) }
        guard let v = header.version, v <= supportedVersion, v >= 1 else { throw ReadError.unsupportedVersion(header.version ?? 0) }
        return try JSONDecoder().decode(EvalLabelFile.self, from: data)
    }

    public func encoded() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try e.encode(self)
    }

    /// Seconds for a frame number of this clip.
    public func seconds(_ frame: Int) -> Double { Double(frame) / clip.fps }

    /// The calibration in force at `seconds` (the last segment starting at or before it).
    public func calibrationSegment(at seconds: Double) -> CalibrationSegment? {
        calibrations.filter { $0.fromSeconds <= seconds }.max { $0.fromSeconds < $1.fromSeconds }
            ?? calibrations.min { $0.fromSeconds < $1.fromSeconds }
    }

    /// Time ranges of the calibration segments, in order, covering the whole clip.
    public var calibrationRanges: [(segment: CalibrationSegment, range: Range<Double>)] {
        let sorted = calibrations.sorted { $0.fromSeconds < $1.fromSeconds }
        return sorted.enumerated().map { i, s in
            (s, (i == 0 ? 0 : s.fromSeconds)..<(i + 1 < sorted.count ? sorted[i + 1].fromSeconds : .infinity))
        }
    }

    /// The engine's view of how this clip was filmed.
    public func analysisContext(sessionId: String, calibration: Calibration?) -> AnalysisContext {
        AnalysisContext(sessionId: sessionId, mode: setup.mode, battingHand: setup.battingHand,
                        captureProfile: setup.captureProfile, cameraPosition: setup.cameraPosition,
                        bowlers: [Bowler(id: "bwl_1", type: setup.bowlerType)], calibration: calibration)
    }
}
