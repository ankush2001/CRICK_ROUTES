import Foundation
import CRContract

// Speed gun mode (Cycle 3 #5, docs/LIVE_SPEED.md §10): live mode for a bowler. The phone stands
// behind the bowler's stumps; after each ball the HUD shows one big ranged speed, the over count,
// the spell's median and fastest and a tiny trend, and (on by default here only) a voice says it.
// After stopping, the spell summary is reconciled with the full analysis, which is authoritative.
//
// Maya's honest-speed rules (INTEGRATION.md §3) hold everywhere in this file: never a speed
// without its range; "clearly faster" only when two ranges don't overlap; "fastest" only within
// this bowler's spell; "not measured" said as plainly as a number; a live value the full analysis
// changes is replaced and marked "updated". App-side only: nothing here is in the contract.

/// A speed with its likely (95 %) range. The only way this file shows or says a speed.
public struct SpeedEstimate: Codable, Sendable, Equatable {
    public var kph: Double
    public var lowKph: Double
    public var highKph: Double

    public init(kph: Double, lowKph: Double, highKph: Double) {
        self.kph = kph
        self.lowKph = lowKph
        self.highKph = highKph
    }

    /// nil unless the estimate and both ends of its range are there: a speed without its range is not a speed.
    public init?(kph: Double?, low: Double?, high: Double?) {
        guard let kph, let low, let high else { return nil }
        self.init(kph: kph, lowKph: low, highKph: high)
    }

    public init?(_ r: LiveBallResult) {
        guard r.hasSpeed else { return nil }
        self.init(kph: r.speedKph, low: r.speedLowKph, high: r.speedHighKph)
    }

    /// "≈ 112 km/h · 104–120".
    public var text: String { SpeedSummary.text(kph: kph, low: lowKph, high: highKph) }
    /// "About 112 kilometres per hour, likely between 104 and 120".
    public var spoken: String { SpeedSummary.spoken(kph: kph, low: lowKph, high: highKph) }
    /// "≈ 112" (the HUD's big line; the range is always on the line under it).
    public var approx: String { "≈ \(whole(kph))" }
    /// "104–120".
    public var range: String { "\(whole(lowKph))–\(whole(highKph))" }

    func whole(_ v: Double) -> Int { Int(v.rounded()) }
}

/// How one speed compares with another when each is a likely range. Only ranges that don't
/// overlap make one ball "clearly" faster or slower (Maya's rule 3); touching ranges overlap.
public enum SpeedComparison: Sendable, Equatable {
    case clearlyFaster
    case clearlySlower
    case noClearDifference

    /// `a` against `b`.
    public static func compare(_ a: SpeedEstimate, to b: SpeedEstimate) -> SpeedComparison {
        if a.lowKph > b.highKph { return .clearlyFaster }
        if a.highKph < b.lowKph { return .clearlySlower }
        return .noClearDifference
    }
}

// MARK: - The HUD

/// What the speed gun HUD shows after each ball, from live mode's results so far. Every speed is
/// a range; the trend and the comparison only say "clearly" when the ranges allow it.
public struct SpeedGunHUD: Sendable, Equatable {
    /// How many recent balls the trend shows.
    public static let trendLength = 6

    public struct TrendPoint: Sendable, Equatable, Identifiable {
        public var id: Int { number }
        public var number: Int
        public var speed: SpeedEstimate?
        public var gap: SpeedGapReason?
    }

    /// A median or fastest line: the speed with its range, how many measured balls it's from,
    /// and (fastest) which ball.
    public struct Stat: Sendable, Equatable {
        public var speed: SpeedEstimate
        public var sampleSize: Int
        public var ball: Int?
    }

    /// The newest ball (the big line).
    public var latest: LiveBallResult?
    /// Balls live mode saw: each result, and each delivery it skipped (warm phone, fell behind).
    public var ballsSeen: Int
    public var measuredCount: Int
    public var median: Stat?
    public var fastest: Stat?
    /// The last `trendLength` balls, oldest first.
    public var trend: [TrendPoint]

    public init(results: [LiveBallResult], skipped: Int = 0) {
        let balls = results.sorted { $0.number < $1.number }
        latest = balls.last
        ballsSeen = balls.count + max(0, skipped)
        let summary = LiveBallSummary(balls)
        measuredCount = summary.measuredCount
        median = summary.median.map { Stat(speed: SpeedEstimate(kph: $0.kph, lowKph: $0.lowKph, highKph: $0.highKph), sampleSize: $0.sampleSize, ball: nil) }
        fastest = summary.fastest.map { Stat(speed: SpeedEstimate(kph: $0.kph, lowKph: $0.lowKph, highKph: $0.highKph), sampleSize: $0.sampleSize, ball: $0.number) }
        trend = balls.suffix(Self.trendLength).map { r in
            TrendPoint(number: r.number, speed: SpeedEstimate(r), gap: r.hasSpeed ? nil : (r.speedGap ?? .notMeasured))
        }
    }

    // MARK: The big line

    public var latestSpeed: SpeedEstimate? { latest.flatMap(SpeedEstimate.init) }

    /// "≈ 112": the biggest text on the screen, always with `rangeLine` under or beside it.
    public var bigLine: String? { latestSpeed?.approx }

    /// "km/h · 104–120 · Beta": read with `bigLine`, it is "≈ 112 km/h · 104–120 · Beta".
    public var rangeLine: String? { latestSpeed.map { "km/h · \($0.range) · Beta" } }

    /// The whole line as one string, for a glance: "≈ 112 km/h · 104–120 · Beta", or "Not measured".
    public var headline: String {
        guard let s = latestSpeed else { return "Not measured" }
        return "\(s.text) · Beta"
    }

    /// A ball with no speed: the reason and fix in one line ("Bounce not seen: raise the phone").
    public var missLine: String? { latest.flatMap(LiveBallText.fix) }

    /// "Ball 4 · Good length".
    public var ballLine: String? {
        guard let r = latest else { return nil }
        guard let zone = r.lengthZone else { return "Ball \(r.number)" }
        return "Ball \(r.number) · \(LiveBallText.zoneTitle(zone))"
    }

    /// VoiceOver for the big block.
    public var accessibility: String? { latest.map(LiveBallText.accessibility) }

    // MARK: Under it

    /// "Over 2 · ball 3" (the balls live mode saw; it can't tell a wide or a no-ball).
    public var overText: String? { Self.overText(ballsSeen) }

    public static func overText(_ balls: Int) -> String? {
        guard balls > 0 else { return nil }
        return "Over \((balls - 1) / 6 + 1) · ball \((balls - 1) % 6 + 1)"
    }

    /// "Median ≈ 108 km/h · 101–115 · 3 balls".
    public var medianText: String? {
        median.map { "Median \($0.speed.text) · \(Self.balls($0.sampleSize))" }
    }

    /// "Fastest ≈ 116 km/h · 108–124 · ball 2".
    public var fastestText: String? {
        fastest.map { "Fastest \($0.speed.text) · ball \($0.ball ?? 0)" }
    }

    public var medianAccessibility: String? {
        median.map { "Spell median over \(Self.balls($0.sampleSize)): \($0.speed.spoken)" }
    }

    public var fastestAccessibility: String? {
        fastest.map { "Fastest this spell, ball \($0.ball ?? 0) of \(Self.balls($0.sampleSize)) measured: \($0.speed.spoken)" }
    }

    // MARK: Trend

    /// The newest measured ball in the trend against the oldest measured one; nil with fewer than two.
    public var trendComparison: (comparison: SpeedComparison, newer: Int, older: Int)? {
        let measured = trend.filter { $0.speed != nil }
        guard let first = measured.first, let last = measured.last, first.number != last.number,
              let a = last.speed, let b = first.speed else { return nil }
        return (SpeedComparison.compare(a, to: b), last.number, first.number)
    }

    /// "Ball 6 clearly faster than ball 1", or "No clear change over the last 6 balls" when the
    /// ranges overlap. "Clearly" is only ever said when they don't.
    public var trendText: String? {
        guard let t = trendComparison else { return nil }
        switch t.comparison {
        case .clearlyFaster: return "Ball \(t.newer) clearly faster than ball \(t.older)"
        case .clearlySlower: return "Ball \(t.newer) clearly slower than ball \(t.older)"
        case .noClearDifference: return "No clear change over the last \(Self.balls(trend.count))"
        }
    }

    /// VoiceOver for the trend: each ball's range, then the comparison.
    public var trendAccessibility: String {
        let parts = trend.map { p -> String in
            if let s = p.speed { return "ball \(p.number) \(s.whole(s.kph)), \(s.whole(s.lowKph)) to \(s.whole(s.highKph))" }
            return "ball \(p.number) not measured"
        }
        let head = "Last \(Self.balls(trend.count)): " + parts.joined(separator: "; ") + "."
        return trendText.map { "\(head) \($0)." } ?? head
    }

    static func balls(_ n: Int) -> String { n == 1 ? "1 ball" : "\(n) balls" }
}

// MARK: - The voice

/// What the speed gun says after each ball: always "about" and the range (full) or "about" alone
/// (short); a ball with no speed is "not measured" and why. Never a record, never a comparison.
/// The synthesiser reads numbers in the phone's own language.
public enum SpeedGunVoice {
    public enum Style: String, Codable, Sendable, CaseIterable, Equatable {
        /// "Ball 4: about 112, between 104 and 120."
        case full
        /// "About 112."
        case short

        public var title: String {
            switch self {
            case .full: "With the range"
            case .short: "Short"
            }
        }
    }

    /// Said once when recording starts (with the voice on): speeds are beta estimates.
    public static let intro = "Speed gun on. Speeds are beta estimates, each with a likely range."

    public static func callout(_ r: LiveBallResult, style: Style) -> String {
        guard let s = SpeedEstimate(r) else {
            let why = "not measured: \(spokenReason(r.speedGap ?? .notMeasured))."
            switch style {
            case .full: return "Ball \(r.number): \(why)"
            case .short: return why.prefix(1).uppercased() + why.dropFirst()
            }
        }
        switch style {
        case .full: return "Ball \(r.number): about \(s.whole(s.kph)), between \(s.whole(s.lowKph)) and \(s.whole(s.highKph))."
        case .short: return "About \(s.whole(s.kph))."
        }
    }

    /// The reason in a few spoken words ("bounce not seen").
    public static func spokenReason(_ reason: SpeedGapReason) -> String {
        switch reason {
        case .bounceNotFound: "bounce not seen"
        case .ballOutOfFrame: "ball left the picture"
        case .tooFewFrames: "too few frames"
        case .fitFailed: "flight not clear"
        case .rangeTooWide: "range too wide"
        case .noCalibration: "not calibrated"
        case .calibrationFailed: "calibration didn't fit"
        case .lowFPS: "frame rate too low"
        case .phoneMoved: "phone moved"
        case .ballNotFound, .notMeasured: "ball not seen"
        }
    }
}

// MARK: - The spell

/// One spell from the speed gun: every ball with its speed (as a range) or why it has none, the
/// median and the fastest with their sample sizes. Before the full analysis has checked it, the
/// balls are live mode's; afterwards they are the full analysis's (authoritative), each marked
/// confirmed, updated (with what was shown live), measured after recording, or, for a live ball
/// the full analysis didn't find, not confirmed (and not counted). Saved in the session's live log.
public struct SpeedGunSpell: Codable, Sendable, Equatable {
    public enum Check: String, Codable, Sendable, Equatable {
        /// Shown live; the full analysis hasn't checked it (yet, or can't: simulated or failed).
        case live
        /// The full analysis agrees with what was shown live.
        case confirmed
        /// The full analysis changed the speed (out of the live range, or measured on one side only).
        case updated
        /// Found by the full analysis only (live mode skipped or missed it).
        case afterRecording
        /// Shown live, but the full analysis found no such ball: not counted.
        case notConfirmed
    }

    public struct Ball: Codable, Sendable, Equatable, Identifiable {
        public var id: String
        /// The ball's number in the spell: the full analysis's once checked, else live mode's.
        public var number: Int
        /// The number shown live (nil: not shown live).
        public var liveNumber: Int?
        public var speed: SpeedEstimate?
        /// What was shown live, kept when the full analysis changed it.
        public var liveSpeed: SpeedEstimate?
        public var confidence: Double?
        /// Why there is no speed (nil with one).
        public var gap: SpeedGapReason?
        public var check: Check

        public init(id: String, number: Int, liveNumber: Int?, speed: SpeedEstimate?, liveSpeed: SpeedEstimate? = nil,
                    confidence: Double? = nil, gap: SpeedGapReason?, check: Check) {
            self.id = id
            self.number = number
            self.liveNumber = liveNumber
            self.speed = speed
            self.liveSpeed = liveSpeed
            self.confidence = confidence.map { min($0, SpeedSummary.confidenceCap) }
            self.gap = speed == nil ? (gap ?? .notMeasured) : nil
            self.check = check
        }

        /// Counted in the spell's numbers (everything but a live ball the full analysis didn't find).
        public var counts: Bool { check != .notConfirmed }
    }

    /// The median (typical range, as `SpeedSummary`) or the fastest ball (its own range).
    public struct Stat: Sendable, Equatable {
        public var speed: SpeedEstimate
        public var sampleSize: Int
        public var ball: Int?
        /// The median: the mean of its balls' confidences; the fastest: its own (capped).
        public var confidence: Double
        /// The median's level from its sample size and confidence (as `SpeedSummary`).
        public var level: ConfidenceLevel
    }

    public var recordedAt: Date
    public var bowlerName: String?
    /// The roster player who bowled (a `PlayerID` raw string), until contract 1.4 links session
    /// bowlers to players (`context.bowlers[].playerId`, Cycle 3 item 2).
    public var bowlerPlayerID: String?
    public var ballType: BallType?
    public var balls: [Ball]
    /// The full analysis checked these balls (it finished, measured, on this phone).
    public var isReconciled: Bool
    /// Deliveries live mode didn't look at (warm phone, fell behind); the full analysis measures them.
    public var skippedLive: Int
    public var savedAt: Date?

    public init(recordedAt: Date, bowlerName: String? = nil, bowlerPlayerID: String? = nil, ballType: BallType? = nil,
                balls: [Ball], isReconciled: Bool, skippedLive: Int = 0, savedAt: Date? = nil) {
        self.recordedAt = recordedAt
        self.bowlerName = bowlerName
        self.bowlerPlayerID = bowlerPlayerID
        self.ballType = ballType
        self.balls = balls
        self.isReconciled = isReconciled
        self.skippedLive = skippedLive
        self.savedAt = savedAt
    }

    // MARK: Making one

    /// The spell as shown live, before the full analysis has checked it.
    public static func live(_ results: [LiveBallResult], skipped: Int = 0, recordedAt: Date, bowlerName: String? = nil,
                            bowlerPlayerID: String? = nil, ballType: BallType? = nil) -> SpeedGunSpell {
        let balls = results.sorted { $0.number < $1.number }.map { r in
            Ball(id: "live-\(r.number)", number: r.number, liveNumber: r.number, speed: SpeedEstimate(r),
                 confidence: r.speedConfidence, gap: r.speedGap, check: .live)
        }
        return SpeedGunSpell(recordedAt: recordedAt, bowlerName: bowlerName, bowlerPlayerID: bowlerPlayerID, ballType: ballType,
                             balls: balls, isReconciled: false, skippedLive: skipped)
    }

    /// The spell checked against the full analysis, whose balls and speeds are the ones kept. nil
    /// when the result can't check anything: simulated (example deliveries), or no ball pass.
    public static func reconciled(live results: [LiveBallResult], skipped: Int = 0, post result: AnalysisResult,
                                  zones: ZoneClassifier?, recordedAt: Date, bowlerName: String? = nil,
                                  bowlerPlayerID: String? = nil, ballType: BallType? = nil) -> SpeedGunSpell? {
        guard !result.engine.isSimulated, let speeds = SpeedSummary.make(result: result) else { return nil }
        let rec = LiveReconciliation.make(live: results, post: result, zones: zones)
        let deliveries = result.deliveries.filter { $0.reviewState != .rejected }.sorted { $0.index < $1.index }
        var balls: [Ball] = []
        for d in deliveries {
            let reading = speeds.reading(for: d.id)
            let speed = reading.map { SpeedEstimate(kph: $0.kph, lowKph: $0.lowKph, highKph: $0.highKph) }
            let gap = speed == nil ? (speeds.reason(for: d.id) ?? .notMeasured) : nil
            guard let row = rec.rows.first(where: { $0.deliveryId == d.id }) else {
                balls.append(Ball(id: d.id, number: d.index, liveNumber: nil, speed: speed, confidence: reading?.confidence,
                                  gap: gap, check: .afterRecording))
                continue
            }
            let speedChanged = row.changes.contains { c in
                switch c {
                case .speed, .speedNowMeasured, .speedNowNotMeasurable: true
                case .zone: false
                }
            }
            balls.append(Ball(id: d.id, number: d.index, liveNumber: row.live.number, speed: speed,
                              liveSpeed: speedChanged ? SpeedEstimate(row.live) : nil, confidence: reading?.confidence,
                              gap: gap, check: speedChanged ? .updated : .confirmed))
        }
        for row in rec.rows where !row.isConfirmed {
            balls.append(Ball(id: "live-\(row.live.number)", number: row.live.number, liveNumber: row.live.number,
                              speed: SpeedEstimate(row.live), confidence: row.live.speedConfidence, gap: row.live.speedGap,
                              check: .notConfirmed))
        }
        return SpeedGunSpell(recordedAt: recordedAt, bowlerName: bowlerName, bowlerPlayerID: bowlerPlayerID, ballType: ballType,
                             balls: balls, isReconciled: true, skippedLive: skipped)
    }

    // MARK: Numbers

    /// The balls that count, in order.
    public var counted: [Ball] { balls.filter(\.counts) }
    public var measured: [Ball] { counted.filter { $0.speed != nil } }
    public var ballCount: Int { isReconciled ? counted.count : counted.count + skippedLive }

    /// The median over measured balls, with a typical range: the median of each ball's half-width
    /// (the balls share most of their error, so it doesn't shrink with more balls; as `SpeedSummary`).
    public var median: Stat? {
        let m = measured.compactMap(\.speed)
        guard let k = LengthStrip.medianOf(m.map(\.kph)), let half = LengthStrip.medianOf(m.map { ($0.highKph - $0.lowKph) / 2 }) else { return nil }
        let c = meanConfidence(measured)
        return Stat(speed: SpeedEstimate(kph: round1(k), lowKph: round1(k - half), highKph: round1(k + half)),
                    sampleSize: m.count, ball: nil, confidence: c, level: .from(sampleSize: m.count, meanConfidence: c))
    }

    /// The fastest measured ball by its estimate (only within this spell), with its own range.
    public var fastest: Stat? {
        guard let f = measured.max(by: { ($0.speed?.kph ?? 0) < ($1.speed?.kph ?? 0) }), let s = f.speed else { return nil }
        let c = meanConfidence([f])
        return Stat(speed: s, sampleSize: measured.count, ball: f.number, confidence: c, level: .from(sampleSize: 1, meanConfidence: c))
    }

    /// Counted balls with no speed, grouped by reason in the order the reasons first appear.
    public var notMeasured: [(reason: SpeedGapReason, balls: [Int])] {
        var out: [(reason: SpeedGapReason, balls: [Int])] = []
        for b in counted where b.speed == nil {
            let reason = b.gap ?? .notMeasured
            if let i = out.firstIndex(where: { $0.reason == reason }) { out[i].balls.append(b.number) }
            else { out.append((reason, [b.number])) }
        }
        return out
    }

    public var updated: [Ball] { balls.filter { $0.check == .updated } }
    public var notConfirmed: [Ball] { balls.filter { $0.check == .notConfirmed } }
    public var afterRecording: [Ball] { balls.filter { $0.check == .afterRecording } }
    /// Live balls the full analysis agreed with.
    public var confirmedCount: Int { balls.filter { $0.check == .confirmed }.count }
    /// Balls that were shown live.
    public var shownLiveCount: Int { balls.filter { $0.liveNumber != nil }.count }

    // MARK: Words

    /// "12 balls · 2 overs", "8 balls · 1.2 overs".
    public var sizeText: String {
        let n = ballCount
        let overs = n % 6 == 0 ? (n / 6 == 1 ? "1 over" : "\(n / 6) overs") : "\(n / 6).\(n % 6) overs"
        return "\(n == 1 ? "1 ball" : "\(n) balls") · \(overs)"
    }

    /// "Median ≈ 108 km/h · 101–115 · 9 measured balls".
    public var medianText: String? {
        median.map { "Median \($0.speed.text) · \($0.sampleSize) measured \($0.sampleSize == 1 ? "ball" : "balls")" }
    }

    /// "Fastest ≈ 121 km/h · 113–129 · ball 7 · 9 measured balls".
    public var fastestText: String? {
        fastest.map { "Fastest \($0.speed.text) · ball \($0.ball ?? 0) · \($0.sampleSize) measured \($0.sampleSize == 1 ? "ball" : "balls")" }
    }

    /// How the full analysis compared, in one line.
    public var checkText: String {
        guard isReconciled else { return "Live values: the full analysis hasn't checked them." }
        let shown = shownLiveCount
        var parts = ["\(confirmedCount) of \(shown) live \(shown == 1 ? "ball" : "balls") confirmed"]
        if !updated.isEmpty { parts.append("\(updated.count) updated") }
        if !afterRecording.isEmpty { parts.append("\(afterRecording.count) measured after recording") }
        if !notConfirmed.isEmpty { parts.append("\(notConfirmed.count) not confirmed (not counted)") }
        return "Checked with the full analysis: " + parts.joined(separator: ", ") + "."
    }

    /// One ball's line: "Ball 4 · ≈ 118 km/h · 110–126", "Ball 3 · Not measured".
    public static func line(_ b: Ball) -> String {
        "Ball \(b.number) · " + (b.speed?.text ?? "Not measured")
    }

    /// What changed for an updated ball: "updated after full analysis (live ≈ 112 · 104–120)".
    public static func note(_ b: Ball) -> String? {
        switch b.check {
        case .updated:
            return "Updated after full analysis (live " + (b.liveSpeed.map { "\($0.approx) · \($0.range)" } ?? "not measured") + ")"
        case .afterRecording: return "Measured after recording"
        case .notConfirmed: return "Not confirmed by the full analysis: not counted"
        case .live, .confirmed: return nil
        }
    }

    private func meanConfidence(_ balls: [Ball]) -> Double {
        let c = balls.compactMap(\.confidence)
        return c.isEmpty ? 0 : c.reduce(0, +) / Double(c.count)
    }

    private func round1(_ v: Double) -> Double { (v * 10).rounded() / 10 }
}
