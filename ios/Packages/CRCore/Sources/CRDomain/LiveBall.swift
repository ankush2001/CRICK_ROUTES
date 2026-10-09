import Foundation
import CRContract

// Live mode (docs/LIVE_SPEED.md): what is measured after each ball while the app records at
// 240 fps, the words the HUD and the voice use, and how a live ball is reconciled with the full
// analysis after recording (which stays authoritative). App-side only: nothing here is in the
// contract; the live log is kept next to the session for evaluation.

/// The ball being bowled, for the speed fit's drag (docs/SPEED.md §4). `nil` in a setup = not sure.
public enum BallType: String, Codable, Sendable, CaseIterable, Equatable {
    case leather = "LEATHER"
    case tennis = "TENNIS"

    public var title: String {
        switch self {
        case .leather: "Leather"
        case .tennis: "Tennis"
        }
    }
}

/// One stretch of a recording and the calibration in force for it. The phone can move during a
/// session; each recalibration starts a new segment, so the analysis after recording measures
/// every ball with the taps that were true when it was bowled.
public struct CalibrationSegment: Codable, Sendable, Equatable {
    /// Seconds into the video from which this calibration is in force (until the next segment).
    public var start: Double
    /// The both-ends taps. nil: the phone moved and wasn't recalibrated, so nothing in this
    /// stretch is measured (the result says so with `CAMERA_MOVING`).
    public var calibration: Calibration?
    /// Gravity when the taps were made: a unit vector in the upright picture's camera axes
    /// (x right, y down, z forward), from Core Motion. nil when unknown or not trusted.
    public var gravity: [Double]?

    public init(start: Double, calibration: Calibration?, gravity: [Double]? = nil) {
        self.start = start
        self.calibration = calibration
        self.gravity = gravity
    }

    /// Each segment with the time range it covers, in order (the last one runs to the end).
    public static func ranges(_ segments: [CalibrationSegment]) -> [(segment: CalibrationSegment, range: Range<Double>)] {
        let sorted = segments.sorted { $0.start < $1.start }
        return sorted.enumerated().map { i, s in
            let end = i + 1 < sorted.count ? sorted[i + 1].start : .infinity
            return (s, max(0, s.start)..<max(max(0, s.start), end))
        }
    }
}

extension SpeedGapReason: Codable {}

// MARK: - One live ball

/// What live mode measured for one ball, a moment after it bounced.
public struct LiveBallResult: Codable, Sendable, Equatable, Identifiable {
    public var id: Int { number }
    /// The live count of balls in this recording (1, 2, 3…). The full analysis may number them
    /// differently; reconciliation matches by release time.
    public var number: Int
    /// Seconds into the recording.
    public var release: Double
    public var bounce: Double?
    public var speedKph: Double?
    public var speedLowKph: Double?
    public var speedHighKph: Double?
    /// Capped like every unvalidated speed (`SpeedSummary.confidenceCap`).
    public var speedConfidence: Double?
    /// Why there is no speed (nil when there is one).
    public var speedGap: SpeedGapReason?
    public var lengthM: Double?
    public var lengthZone: LengthZone?
    public var lengthConfidence: Double?
    /// Recording time at which the result was ready (same clock as `release` and `bounce`).
    public var publishedAt: Double
    /// The newest video time the result needed (how much video after the bounce it waited for).
    public var analysedUpTo: Double?
    /// Index of the calibration segment it was measured with.
    public var segment: Int

    public init(number: Int, release: Double, bounce: Double? = nil, speedKph: Double? = nil, speedLowKph: Double? = nil,
                speedHighKph: Double? = nil, speedConfidence: Double? = nil, speedGap: SpeedGapReason? = nil,
                lengthM: Double? = nil, lengthZone: LengthZone? = nil, lengthConfidence: Double? = nil,
                publishedAt: Double, analysedUpTo: Double? = nil, segment: Int = 0) {
        self.analysedUpTo = analysedUpTo
        self.number = number
        self.release = release
        self.bounce = bounce
        self.speedKph = speedKph
        self.speedLowKph = speedLowKph
        self.speedHighKph = speedHighKph
        self.speedConfidence = speedConfidence.map { min($0, SpeedSummary.confidenceCap) }
        self.speedGap = speedGap
        self.lengthM = lengthM
        self.lengthZone = lengthZone
        self.lengthConfidence = lengthConfidence
        self.publishedAt = publishedAt
        self.segment = segment
    }

    /// A speed is only ever shown with its range.
    public var hasSpeed: Bool { speedKph != nil && speedLowKph != nil && speedHighKph != nil }

    /// Seconds from the bounce to the result (nil without a bounce).
    public var latency: Double? { bounce.map { publishedAt - $0 } }
}

/// Live analysis didn't look at a delivery (the recording has it; the analysis after recording measures it).
public enum LiveSkipReason: String, Codable, Sendable, Equatable {
    /// The analysis fell behind the camera (or ran short of memory) and dropped that window.
    case fellBehind
    /// The phone is warm: live results for every other ball only.
    case warm
}

public struct LiveSkip: Codable, Sendable, Equatable {
    public var time: Double
    public var reason: LiveSkipReason
    public init(time: Double, reason: LiveSkipReason) { self.time = time; self.reason = reason }
}

// MARK: - Words (HUD, VoiceOver, voice)

/// Everything live mode says about a ball, in one place so it's tested (docs/DESIGN.md "Live mode").
/// The speed is never a bare number: "≈ 112 km/h · 104–120", always with "Beta".
public enum LiveBallText {
    /// "Ball 4 · ≈ 112 km/h · 104–120 · Beta", or "Ball 5 · Speed not measurable".
    public static func headline(_ r: LiveBallResult) -> String {
        if let s = speed(r) { return "Ball \(r.number) · \(s) · Beta" }
        return "Ball \(r.number) · Speed not measurable"
    }

    /// "≈ 112 km/h · 104–120" (nil without a speed and its range).
    public static func speed(_ r: LiveBallResult) -> String? {
        guard let k = r.speedKph, let lo = r.speedLowKph, let hi = r.speedHighKph else { return nil }
        return SpeedSummary.text(kph: k, low: lo, high: hi)
    }

    /// The length line: "Good length · 6.2 m", "Length not measurable" when the bounce wasn't placed.
    public static func length(_ r: LiveBallResult) -> String {
        guard let m = r.lengthM else { return "Length not measurable" }
        let metres = String(format: "%.1f m", m)
        return r.lengthZone.map { "\(zoneTitle($0)) · \(metres)" } ?? metres
    }

    /// One line with the reason and the fix, for a ball with no speed: "Bounce not seen: raise the phone".
    public static func fix(_ r: LiveBallResult) -> String? {
        guard !r.hasSpeed else { return nil }
        return shortFix(r.speedGap ?? .notMeasured)
    }

    public static func shortFix(_ reason: SpeedGapReason) -> String {
        switch reason {
        case .bounceNotFound: "Bounce not seen: raise the phone"
        case .ballOutOfFrame: "Ball left the picture: keep the whole pitch in view"
        case .tooFewFrames: "Too few frames: keep the bowler's hand in view"
        case .fitFailed: "Flight not clear: keep the phone still, in good light"
        case .rangeTooWide: "Range too wide: raise the phone and tap carefully"
        case .noCalibration: "Not calibrated: tap Calibrate"
        case .calibrationFailed: "Calibration didn't fit: recalibrate"
        case .lowFPS: "Frame rate too low: record at 240 fps"
        case .phoneMoved: "Phone moved: recalibrate"
        case .ballNotFound, .notMeasured: "Not measured: keep the ball in view to the bounce"
        }
    }

    /// VoiceOver for the card: "Ball 4: about 112 kilometres per hour, likely between 104 and 120.
    /// Good length, 6.2 metres. Beta: not checked against a radar gun yet."
    public static func accessibility(_ r: LiveBallResult) -> String {
        var parts: [String] = []
        if let k = r.speedKph, let lo = r.speedLowKph, let hi = r.speedHighKph {
            parts.append("Ball \(r.number): \(SpeedSummary.spoken(kph: k, low: lo, high: hi)).")
        } else {
            parts.append("Ball \(r.number): speed not measurable. \(shortFix(r.speedGap ?? .notMeasured)).")
        }
        if let m = r.lengthM {
            let metres = String(format: "%.1f metres", m)
            parts.append((r.lengthZone.map { "\(zoneTitle($0)), \(metres)." }) ?? "Length \(metres).")
        } else {
            parts.append("Length not measurable.")
        }
        if r.hasSpeed { parts.append("Beta: not checked against a radar gun yet.") }
        return parts.joined(separator: " ")
    }

    /// What the optional voice says (short, for the nets): "Ball 4, about 112", "Ball 5, no speed".
    /// The synthesiser reads the number in the phone's own language ("one hundred and twelve").
    public static func callout(_ r: LiveBallResult) -> String {
        if let k = r.speedKph, r.hasSpeed { return "Ball \(r.number), about \(Int(k.rounded()))" }
        return "Ball \(r.number), no speed"
    }

    /// A delivery live analysis didn't look at.
    public static func skipped(_ s: LiveSkip) -> String {
        switch s.reason {
        case .fellBehind: "Live check skipped that ball: it will be measured after recording"
        case .warm: "Phone is warm: that ball will be measured after recording"
        }
    }

    public static func zoneTitle(_ z: LengthZone) -> String {
        switch z {
        case .yorker: "Yorker"
        case .full: "Full"
        case .good: "Good length"
        case .backOfLength: "Back of length"
        case .short: "Short"
        }
    }
}

// MARK: - The running list

/// The balls so far in live mode: the last few, the median and the fastest (speeds only with
/// their ranges, as `SpeedSummary`).
public struct LiveBallSummary: Sendable, Equatable {
    public struct Line: Sendable, Equatable {
        public var kph: Double
        public var lowKph: Double
        public var highKph: Double
        public var number: Int?
        public var sampleSize: Int
    }

    public var balls: [LiveBallResult]
    public var measuredCount: Int
    public var median: Line?
    public var fastest: Line?

    public init(_ results: [LiveBallResult]) {
        balls = results.sorted { $0.number < $1.number }
        let measured = balls.filter(\.hasSpeed)
        measuredCount = measured.count
        if let m = LengthStrip.medianOf(measured.compactMap(\.speedKph)),
           let half = LengthStrip.medianOf(measured.compactMap { r in r.speedHighKph.flatMap { hi in r.speedLowKph.map { (hi - $0) / 2 } } }) {
            median = Line(kph: m, lowKph: m - half, highKph: m + half, number: nil, sampleSize: measured.count)
        }
        if let f = measured.max(by: { ($0.speedKph ?? 0) < ($1.speedKph ?? 0) }), let k = f.speedKph,
           let lo = f.speedLowKph, let hi = f.speedHighKph {
            fastest = Line(kph: k, lowKph: lo, highKph: hi, number: f.number, sampleSize: measured.count)
        }
    }

    /// The last `n` balls, newest first.
    public func recent(_ n: Int = 5) -> [LiveBallResult] { Array(balls.suffix(n).reversed()) }

    /// "Median ≈ 108 km/h · 101–115 · 3 balls".
    public var medianText: String? {
        median.map { "Median \(SpeedSummary.text(kph: $0.kph, low: $0.lowKph, high: $0.highKph)) · \($0.sampleSize) \($0.sampleSize == 1 ? "ball" : "balls")" }
    }

    /// "Fastest ≈ 116 km/h · 108–124 · Ball 2".
    public var fastestText: String? {
        fastest.map { "Fastest \(SpeedSummary.text(kph: $0.kph, low: $0.lowKph, high: $0.highKph)) · Ball \($0.number ?? 0)" }
    }

    public var medianAccessibility: String? {
        median.map { "Median over \($0.sampleSize) \($0.sampleSize == 1 ? "ball" : "balls"): \(SpeedSummary.spoken(kph: $0.kph, low: $0.lowKph, high: $0.highKph))" }
    }

    public var fastestAccessibility: String? {
        fastest.map { "Fastest, ball \($0.number ?? 0): \(SpeedSummary.spoken(kph: $0.kph, low: $0.lowKph, high: $0.highKph))" }
    }
}

// MARK: - Reconciliation with the full analysis

/// Live balls against the analysis after recording, which is authoritative. A ball is "updated
/// after full analysis" when its speed moved outside the live range, it gained or lost a speed,
/// or its length zone changed; a live ball the full analysis doesn't have is "not confirmed".
public struct LiveReconciliation: Sendable, Equatable {
    public enum Change: Sendable, Equatable {
        /// The full analysis's speed is outside the range shown live.
        case speed(liveKph: Double, postKph: Double, postLowKph: Double, postHighKph: Double)
        /// Measured after recording, not live.
        case speedNowMeasured(postKph: Double, postLowKph: Double, postHighKph: Double)
        /// Shown live, not measurable after recording.
        case speedNowNotMeasurable(SpeedGapReason?)
        case zone(live: LengthZone?, post: LengthZone?)
    }

    public struct Row: Sendable, Equatable, Identifiable {
        public var id: Int { live.number }
        public var live: LiveBallResult
        /// The matching delivery after recording, if any.
        public var deliveryId: String?
        public var postIndex: Int?
        public var changes: [Change]
        public var isUpdated: Bool { deliveryId == nil || !changes.isEmpty }
        public var isConfirmed: Bool { deliveryId != nil }
    }

    public var rows: [Row]
    /// Deliveries with a release that live mode never showed (skipped, missed, or found by pose).
    public var postOnlyBallCount: Int

    public var updated: [Row] { rows.filter(\.isUpdated) }

    /// Live and full-analysis releases closer than this are the same ball.
    public static let matchSeconds = 0.25

    public init(rows: [Row], postOnlyBallCount: Int) { self.rows = rows; self.postOnlyBallCount = postOnlyBallCount }

    /// - Parameter zones: the session's zone configs, to put the full analysis's lengths in zones
    ///   the way the length strip does (the contract keeps metres, not zones).
    public static func make(live: [LiveBallResult], post result: AnalysisResult, zones: ZoneClassifier?) -> LiveReconciliation {
        let deliveries = result.deliveries.filter { $0.reviewState != .rejected && $0.timing.release != nil }
        let speeds = SpeedSummary.make(result: result)
        var used = Set<String>()
        var rows: [Row] = []
        for l in live.sorted(by: { $0.release < $1.release }) {
            let match = deliveries.filter { !used.contains($0.id) && abs(($0.timing.release ?? -99) - l.release) <= matchSeconds }
                .min { abs(($0.timing.release ?? 0) - l.release) < abs(($1.timing.release ?? 0) - l.release) }
            guard let d = match else {
                rows.append(Row(live: l, deliveryId: nil, postIndex: nil, changes: []))
                continue
            }
            used.insert(d.id)
            var changes: [Change] = []
            let postReading = speeds?.reading(for: d.id)
            switch (l.hasSpeed, postReading) {
            case (true, let p?):
                if let lo = l.speedLowKph, let hi = l.speedHighKph, let k = l.speedKph, !(lo...hi).contains(p.kph) {
                    changes.append(.speed(liveKph: k, postKph: p.kph, postLowKph: p.lowKph, postHighKph: p.highKph))
                }
            case (true, nil):
                changes.append(.speedNowNotMeasurable(speeds?.reason(for: d.id)))
            case (false, let p?):
                changes.append(.speedNowMeasured(postKph: p.kph, postLowKph: p.lowKph, postHighKph: p.highKph))
            case (false, nil):
                break
            }
            let postZone = zone(of: d, result: result, zones: zones)
            if l.lengthZone != postZone, l.lengthZone != nil || postZone != nil {
                changes.append(.zone(live: l.lengthZone, post: postZone))
            }
            rows.append(Row(live: l, deliveryId: d.id, postIndex: d.index, changes: changes))
        }
        return LiveReconciliation(rows: rows, postOnlyBallCount: deliveries.count - used.count)
    }

    /// The zone the full analysis gives a delivery's length (the bowler's pace or spin bands, as the length strip).
    static func zone(of d: Delivery, result: AnalysisResult, zones: ZoneClassifier?) -> LengthZone? {
        guard let m = d.ball?.lengthM?.value, let zones else { return nil }
        let bowler = d.bowlerId.flatMap { id in result.context.bowlers.first { $0.id == id } }
            ?? (result.context.bowlers.count == 1 ? result.context.bowlers[0] : nil)
        return zones.config(for: bowler?.type).length.first { $0.contains(m) }?.zone
    }

    /// One line for an updated ball, e.g. "Ball 4 → Ball 5 after full analysis: ≈ 118 km/h · 110–126 (live ≈ 112)".
    public static func text(_ row: Row) -> String {
        let name = row.postIndex.map { $0 == row.live.number ? "Ball \($0)" : "Ball \(row.live.number) → Ball \($0)" } ?? "Ball \(row.live.number)"
        guard row.isConfirmed else { return "\(name): not confirmed by the full analysis" }
        guard !row.changes.isEmpty else { return "\(name): confirmed by the full analysis" }
        let parts = row.changes.map { c -> String in
            switch c {
            case .speed(let live, let k, let lo, let hi):
                return "\(SpeedSummary.text(kph: k, low: lo, high: hi)) (live ≈ \(Int(live.rounded())))"
            case .speedNowMeasured(let k, let lo, let hi):
                return "\(SpeedSummary.text(kph: k, low: lo, high: hi)) (not measured live)"
            case .speedNowNotMeasurable(let reason):
                return "speed not measurable" + (reason.map { " (\($0.warningText.components(separatedBy: ",").first ?? ""))" } ?? "")
            case .zone(let live, let post):
                return "\(post.map(LiveBallText.zoneTitle) ?? "length not measurable") (live \(live.map(LiveBallText.zoneTitle) ?? "none"))"
            }
        }
        return "\(name) updated after full analysis: " + parts.joined(separator: "; ")
    }
}
