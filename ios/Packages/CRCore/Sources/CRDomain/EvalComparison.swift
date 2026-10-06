import Foundation
import CRContract

/// The metrics the evaluation set measures. Raw values are the ids in `accuracy.v1.json`.
public enum AccuracyMetricID: String, Codable, Sendable, CaseIterable {
    /// Labelled deliveries the engine found (recall).
    case deliveriesFound = "deliveries_found"
    /// Engine deliveries that match a labelled one (precision).
    case deliveryPrecision = "delivery_precision"
    case releaseFrame = "release_frame"
    /// Bounce seen vs not seen.
    case bounceFound = "bounce_found"
    case bounceFrame = "bounce_frame"
    /// Engine length vs the length of the person's bounce point through the same calibration:
    /// the tracker's error on its own, without the calibration's.
    case bouncePointLength = "bounce_point_length_m"
    case lengthBand = "length_band"
    /// Engine length vs tape-mark ground truth (validation day, D5).
    case lengthTape = "length_m_tape"
    case firstMovement = "first_movement"
    case headStability = "head_stability"
    case balance = "balance"
    /// Engine speed vs a radar gun (km/h). No labels carry a radar reading yet: "no ground truth".
    case ballSpeed = "ball_speed_kph"

    public var title: String {
        switch self {
        case .deliveriesFound: "Deliveries found"
        case .deliveryPrecision: "Deliveries that were real"
        case .releaseFrame: "Release frame"
        case .bounceFound: "Bounce seen or not"
        case .bounceFrame: "Bounce frame"
        case .bouncePointLength: "Length from the bounce point"
        case .lengthBand: "Length zone"
        case .lengthTape: "Length against tape marks"
        case .firstMovement: "First movement"
        case .headStability: "Head stability"
        case .balance: "Balance at contact"
        case .ballSpeed: "Ball speed against a radar gun"
        }
    }

    /// Errors within this are counted as agreeing (frames, or metres).
    public var tolerance: Double? {
        switch self {
        case .releaseFrame, .bounceFrame: 2
        case .bouncePointLength, .lengthTape: 0.5
        case .ballSpeed: 5
        default: nil
        }
    }

    public var unit: String? {
        switch self {
        case .releaseFrame, .bounceFrame: "frames"
        case .bouncePointLength, .lengthTape: "m"
        case .ballSpeed: "km/h"
        default: nil
        }
    }
}

/// Counts for one metric over the labelled deliveries.
public struct EvalTally: Sendable, Equatable {
    /// Deliveries the metric applies to.
    public var labelled = 0
    /// Both sides gave a value.
    public var compared = 0
    public var agreed = 0
    public var labelCantTell = 0
    public var engineNotMeasurable = 0
    /// Signed errors (engine − person), for error metrics.
    public var errors: [Double] = []
    /// Of `compared`, how many came from clips filmed from behind the bowler (pose metrics only).
    public var behindBowler = 0

    public init() {}

    mutating func merge(_ o: EvalTally) {
        behindBowler += o.behindBowler
        labelled += o.labelled; compared += o.compared; agreed += o.agreed
        labelCantTell += o.labelCantTell; engineNotMeasurable += o.engineNotMeasurable; errors += o.errors
    }
}

/// The engine's output for a labelled clip compared with the person's labels.
public struct EvalComparison: Sendable {
    /// Above this a 0–1 pose value counts as good (head still, balanced): the skill metrics' 0.75.
    public static let goodAtLeast = 0.75
    /// An engine delivery matches a labelled one when its release is this close (seconds).
    public static let releaseMatchSeconds = 0.5

    public struct Row: Sendable {
        public var labelId: String
        public var engineId: String?
        public var notes: [String] = []
    }

    public var tallies: [AccuracyMetricID: EvalTally] = [:]
    public var rows: [Row] = []
    public var clips = 0
    public var labelledDeliveries = 0

    public init() {}

    public mutating func merge(_ o: EvalComparison) {
        for (k, v) in o.tallies { tallies[k, default: EvalTally()].merge(v) }
        rows += o.rows
        clips += o.clips
        labelledDeliveries += o.labelledDeliveries
    }

    /// One engine run over part of a clip: its result counts only for deliveries in `range` (the
    /// calibration segment it ran with).
    public struct Run: Sendable {
        public var range: Range<Double>
        public var result: AnalysisResult
        public init(range: Range<Double>, result: AnalysisResult) { self.range = range; self.result = result }
    }

    /// Compares one clip. `lengthOfBounce(seconds, u, v)` maps the person's bounce pixel to metres
    /// from the batter's stumps through the calibration in force then (nil when it can't).
    public static func compare(labels: EvalLabelFile, runs: [Run], zones: ZoneClassifier?,
                               lengthOfBounce: (Double, Double, Double) -> Double? = { _, _, _ in nil }) -> EvalComparison {
        var out = EvalComparison()
        out.clips = 1
        out.labelledDeliveries = labels.deliveries.count
        let fps = labels.clip.fps
        func tally(_ id: AccuracyMetricID, _ body: (inout EvalTally) -> Void) { body(&out.tallies[id, default: EvalTally()]) }

        // Engine deliveries, each tagged with the run it came from (by the run's time range).
        struct Candidate { var run: Int; var delivery: Delivery; var time: Double }
        var candidates: [Candidate] = []
        for (i, run) in runs.enumerated() {
            for d in run.result.deliveries where run.range.contains(d.timing.release ?? d.timing.start) {
                candidates.append(Candidate(run: i, delivery: d, time: d.timing.release ?? d.timing.start))
            }
        }
        var used = Set<Int>()

        for label in labels.deliveries {
            var row = Row(labelId: label.id)
            tally(.deliveriesFound) { $0.labelled += 1 }
            guard let releaseFrame = label.releaseFrame.value else {
                tally(.deliveriesFound) { $0.labelCantTell += 1 }
                out.rows.append(row)
                continue
            }
            let t = labels.seconds(releaseFrame)
            let runIndex = runs.firstIndex { $0.range.contains(t) }
            // The closest engine release within 0.5 s; else a pose-only delivery whose window holds the release.
            let match = candidates.indices.filter { !used.contains($0) && candidates[$0].run == runIndex }
                .compactMap { i -> (Int, Double)? in
                    let d = candidates[i].delivery
                    if let r = d.timing.release { return abs(r - t) <= releaseMatchSeconds ? (i, abs(r - t)) : nil }
                    return d.timing.start <= t && t <= d.timing.end ? (i, releaseMatchSeconds) : nil
                }
                .min { $0.1 < $1.1 }?.0
            tally(.deliveriesFound) { $0.compared += 1; if match != nil { $0.agreed += 1 } }
            let d = match.map { candidates[$0].delivery }
            if let m = match { used.insert(m) }
            row.engineId = d?.id
            let ballRan = runIndex.map { runs[$0].result.engine.capabilities.contains(.pitchLocation) } ?? false

            // Release.
            tally(.releaseFrame) { tl in
                tl.labelled += 1
                guard let r = d?.timing.release else { tl.engineNotMeasurable += 1; return }
                record(&tl, .releaseFrame, error: r * fps - Double(releaseFrame))
                row.notes.append(String(format: "release %+.1f frames", r * fps - Double(releaseFrame)))
            }

            // Bounce seen or not, its frame, and the length of the person's bounce point.
            tally(.bounceFound) { tl in
                tl.labelled += 1
                if label.bounce == .cantTell { tl.labelCantTell += 1; return }
                guard let d, ballRan else { tl.engineNotMeasurable += 1; return }
                let seen = { if case .seen = label.bounce { true } else { false } }()
                tl.compared += 1
                if seen == (d.timing.bounce != nil) { tl.agreed += 1 }
            }
            if case .seen(let bf, let u, let v) = label.bounce {
                tally(.bounceFrame) { tl in
                    tl.labelled += 1
                    guard let b = d?.timing.bounce else { tl.engineNotMeasurable += 1; return }
                    record(&tl, .bounceFrame, error: b * fps - Double(bf))
                    row.notes.append(String(format: "bounce %+.1f frames", b * fps - Double(bf)))
                }
                tally(.bouncePointLength) { tl in
                    tl.labelled += 1
                    guard let engine = d?.ball?.lengthM?.value, let person = lengthOfBounce(labels.seconds(bf), u, v) else {
                        tl.engineNotMeasurable += 1; return
                    }
                    record(&tl, .bouncePointLength, error: engine - person)
                    row.notes.append(String(format: "length %.2f m vs %.2f m at the person's bounce point", engine, person))
                }
            } else if label.bounce == .cantTell {
                tally(.bounceFrame) { $0.labelled += 1; $0.labelCantTell += 1 }
                tally(.bouncePointLength) { $0.labelled += 1; $0.labelCantTell += 1 }
            }

            // Length zone (the person's estimate) and tape-mark length (ground truth, when it exists).
            let engineZone = d?.ball?.lengthM.flatMap { m in
                zones?.config(for: labels.setup.bowlerType).lengthZone(for: PitchPoint(x: 0, y: m.value))
            }
            compareValue(&out, .lengthBand, label.lengthBand.value, engineZone, labelKnown: label.lengthBand != .cantTell)
            if let tape = label.lengthM {
                tally(.lengthTape) { tl in
                    tl.labelled += 1
                    guard let engine = d?.ball?.lengthM?.value else { tl.engineNotMeasurable += 1; return }
                    record(&tl, .lengthTape, error: engine - tape)
                }
            }

            // Pose. From behind the bowler the engine follows the largest person, often the bowler or
            // the non-striker (BALL_TRACKING.md §10a), so those comparisons are flagged.
            let poseIDs: [AccuracyMetricID] = [.firstMovement, .headStability, .balance]
            let comparedBefore = poseIDs.map { out.tallies[$0]?.compared ?? 0 }
            defer {
                if labels.setup.cameraPosition == .behindBowler {
                    for (id, before) in zip(poseIDs, comparedBefore) {
                        out.tallies[id, default: EvalTally()].behindBowler += (out.tallies[id]?.compared ?? 0) - before
                    }
                }
            }
            // nil: not measurable; .some(nil): a value no label can match (ACROSS).
            let movement: MovementLabel?? = movementLabel(d?.movement?.initial?.value)
            compareCategory(&out, .firstMovement, label.firstMovement.value, movement, labelKnown: label.firstMovement != .cantTell)
            let still: YesNoLabel? = d?.movement?.headStability.map { $0.value >= goodAtLeast ? .no : .yes }
            compareValue(&out, .headStability, label.headMoved.value, still, labelKnown: label.headMoved != .cantTell)
            let balance: BalanceLabel? = d?.movement?.balanceAtContact.map { $0.value >= goodAtLeast ? .balanced : .fallingAway }
            compareValue(&out, .balance, label.balanceAtContact.value, balance, labelKnown: label.balanceAtContact != .cantTell)
            out.rows.append(row)
        }

        // Precision: every engine delivery inside the runs' ranges.
        tally(.deliveryPrecision) { tl in
            tl.labelled = candidates.count
            tl.compared = candidates.count
            tl.agreed = used.count
        }
        return out
    }

    /// nil: not measurable; `.some(nil)`: a value no label can match (`ACROSS`).
    static func movementLabel(_ m: InitialMovement?) -> MovementLabel?? {
        switch m {
        case .forward?: return .some(.forward)
        case .back?: return .some(.back)
        case .none?: return .some(MovementLabel.none)
        case .across?: return .some(Optional<MovementLabel>.none)
        case .unknown?, nil: return Optional<MovementLabel?>.none
        }
    }

    private static func record(_ tl: inout EvalTally, _ id: AccuracyMetricID, error: Double) {
        tl.compared += 1
        tl.errors.append((error * 100).rounded() / 100)
        if let tol = id.tolerance, abs(error) <= tol { tl.agreed += 1 }
    }

    /// `engine` is nil when not measurable; `.some(nil)` is a value no label matches.
    private static func compareCategory<V: Equatable>(_ out: inout EvalComparison, _ id: AccuracyMetricID,
                                                      _ person: V?, _ engine: V??, labelKnown: Bool) {
        var tl = out.tallies[id, default: EvalTally()]
        tl.labelled += 1
        if !labelKnown {
            tl.labelCantTell += 1
        } else if let engine {
            tl.compared += 1
            if let engine, engine == person { tl.agreed += 1 }
        } else {
            tl.engineNotMeasurable += 1
        }
        out.tallies[id] = tl
    }

    private static func compareValue<V: Equatable>(_ out: inout EvalComparison, _ id: AccuracyMetricID,
                                                   _ person: V?, _ engine: V?, labelKnown: Bool) {
        compareCategory(&out, id, person, engine.map { Optional($0) }, labelKnown: labelKnown)
    }
}
