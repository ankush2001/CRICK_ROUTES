import Foundation
import CRContract

/// Mirror of `contract/config/accuracy.v1.json` (schema `contract/schema/accuracy.schema.json`):
/// how often each on-device metric agreed with a person, on how many labelled balls, with a 95%
/// interval. Written by `make eval` (aggregates only: no video, frames or labels), read by the
/// app's "How accurate is this?" card. Confidence caps are not derived from it: raising them is a
/// board decision (docs/ML.md §5).
public struct AccuracyReport: Codable, Sendable, Equatable {
    public static let configName = "accuracy.v1"
    /// Below this many compared balls a result is called a small sample (the proposed bar, ML.md §5).
    public static let smallSampleBelow = 40

    public struct Engine: Codable, Sendable, Equatable {
        public var id: String
        public var version: String
        public init(id: String, version: String) { self.id = id; self.version = version }
    }

    public struct Sample: Codable, Sendable, Equatable {
        public var clips: Int
        public var labelledDeliveries: Int
        /// Short, for the card: "one founder clip".
        public var summary: String
        /// False until the founder (or a second person) has checked the labels.
        public var labelsReviewed: Bool
        public var labelledBy: String?

        public init(clips: Int, labelledDeliveries: Int, summary: String, labelsReviewed: Bool, labelledBy: String? = nil) {
            self.clips = clips
            self.labelledDeliveries = labelledDeliveries
            self.summary = summary
            self.labelsReviewed = labelsReviewed
            self.labelledBy = labelledBy
        }
    }

    public struct Metric: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable { case agreement, error }

        /// An `AccuracyMetricID` raw value (kept a string so a newer file still reads).
        public var id: String
        public var kind: Kind
        /// Balls the metric applies to.
        public var labelled: Int
        /// Balls where both the person and the engine gave a value.
        public var n: Int
        /// Of `n`, how many agreed (for errors: within the tolerance).
        public var agreed: Int
        /// 95% Wilson interval of `agreed / n`.
        public var low: Double?
        public var high: Double?
        public var labelCantTell: Int
        public var engineNotMeasurable: Int
        /// Error metrics: unit, tolerance and the absolute error (mean with its 95% t interval, median) and bias.
        public var unit: String?
        public var tolerance: Double?
        public var meanAbsError: Double?
        public var meanAbsErrorLow: Double?
        public var meanAbsErrorHigh: Double?
        public var medianAbsError: Double?
        public var bias: Double?
        /// A limit of this result the card must say (e.g. every ball filmed from behind the bowler).
        public var caveat: String?

        public init(id: String, kind: Kind, labelled: Int, n: Int, agreed: Int, low: Double? = nil, high: Double? = nil,
                    labelCantTell: Int = 0, engineNotMeasurable: Int = 0, unit: String? = nil, tolerance: Double? = nil,
                    meanAbsError: Double? = nil, meanAbsErrorLow: Double? = nil, meanAbsErrorHigh: Double? = nil,
                    medianAbsError: Double? = nil, bias: Double? = nil, caveat: String? = nil) {
            self.caveat = caveat
            self.id = id
            self.kind = kind
            self.labelled = labelled
            self.n = n
            self.agreed = agreed
            self.low = low
            self.high = high
            self.labelCantTell = labelCantTell
            self.engineNotMeasurable = engineNotMeasurable
            self.unit = unit
            self.tolerance = tolerance
            self.meanAbsError = meanAbsError
            self.meanAbsErrorLow = meanAbsErrorLow
            self.meanAbsErrorHigh = meanAbsErrorHigh
            self.medianAbsError = medianAbsError
            self.bias = bias
        }

        public var agreement: Double? { n > 0 ? Double(agreed) / Double(n) : nil }
    }

    public var configVersion: String
    public var id: String
    /// When `make eval` last ran (yyyy-mm-dd); nil if never.
    public var date: String?
    public var engine: Engine?
    public var sample: Sample
    public var metrics: [Metric]
    public var notes: String?

    public init(configVersion: String = "1.0", id: String = "accuracy-v1", date: String?, engine: Engine?,
                sample: Sample, metrics: [Metric], notes: String? = nil) {
        self.configVersion = configVersion
        self.id = id
        self.date = date
        self.engine = engine
        self.sample = sample
        self.metrics = metrics
        self.notes = notes
    }

    public func metric(_ id: AccuracyMetricID) -> Metric? { metrics.first { $0.id == id.rawValue } }

    /// The report for a set of compared clips.
    public static func make(from c: EvalComparison, date: String, engine: Engine?, summary: String,
                            labelsReviewed: Bool, labelledBy: String?, notes: String? = nil) -> AccuracyReport {
        let metrics = AccuracyMetricID.allCases.map { id -> Metric in
            let t = c.tallies[id] ?? EvalTally()
            let ci = EvalStats.wilson(t.agreed, t.compared)
            var m = Metric(id: id.rawValue, kind: id.unit == nil ? .agreement : .error, labelled: t.labelled,
                           n: t.compared, agreed: t.agreed, low: ci.map { round3($0.lowerBound) },
                           high: ci.map { round3($0.upperBound) }, labelCantTell: t.labelCantTell,
                           engineNotMeasurable: t.engineNotMeasurable, unit: id.unit, tolerance: id.tolerance)
            if id.unit != nil {
                let abs = t.errors.map { Swift.abs($0) }
                m.meanAbsError = EvalStats.mean(abs).map(round3)
                let mi = EvalStats.meanInterval95(abs, nonNegative: true)
                m.meanAbsErrorLow = mi.map { round3($0.lowerBound) }
                m.meanAbsErrorHigh = mi.map { round3($0.upperBound) }
                m.medianAbsError = EvalStats.median(abs).map(round3)
                m.bias = EvalStats.mean(t.errors).map(round3)
            }
            m.caveat = id == .ballSpeed ? (t.compared == 0 ? AccuracyCardText.noRadar + "." : nil) : behindBowlerCaveat(t)
            return m
        }
        return AccuracyReport(date: date, engine: engine,
                              sample: Sample(clips: c.clips, labelledDeliveries: c.labelledDeliveries, summary: summary,
                                             labelsReviewed: labelsReviewed, labelledBy: labelledBy),
                              metrics: metrics, notes: notes)
    }

    /// Pose compared on clips filmed from behind the bowler, where the engine follows the largest
    /// person (often the bowler or the non-striker), says little about the batter.
    static func behindBowlerCaveat(_ t: EvalTally) -> String? {
        guard t.behindBowler > 0 else { return nil }
        let place = "filmed from behind the bowler, where the app may be following the bowler or the non-striker rather than the batter"
        return t.behindBowler == t.compared
            ? "\(t.compared == 1 ? "The one ball was" : "All \(t.compared) balls were") \(place), so this says little about how well it reads the batter."
            : "\(t.behindBowler) of these \(t.compared) balls were \(place)."
    }

    /// The file as committed: stable key order, two-space indent.
    public func encoded() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try e.encode(self) + Data("\n".utf8)
    }

    static func round3(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }

    // MARK: - docs/ML.md §5 table

    /// The numbers table for docs/ML.md §5.
    public func markdown() -> String {
        func pct(_ v: Double?) -> String { v.map { "\(Int(($0 * 100).rounded()))%" } ?? "–" }
        func num(_ v: Double?, _ unit: String?) -> String {
            guard let v else { return "–" }
            let s = unit == "m" ? String(format: "%.2f", v) : String(format: "%.1f", v)
            return unit.map { "\(s) \($0)" } ?? s
        }
        var lines = [
            "Run **\(date ?? "never")**, engine `\(engine?.id ?? "–")` \(engine?.version ?? ""), on \(sample.labelledDeliveries) labelled deliveries "
                + "from \(sample.clips) \(sample.clips == 1 ? "clip" : "clips") (\(sample.summary)). Labels: \(sample.labelledBy ?? "unknown")"
                + (sample.labelsReviewed ? ", reviewed." : ", **not yet reviewed by the founder**."),
            "",
            "| Metric | Agreed | n | 95% interval | Error (mean abs, 95% interval; median; bias) | Person: can't tell | Engine: not measurable |",
            "|---|---|---|---|---|---|---|",
        ]
        for m in metrics {
            let title = AccuracyMetricID(rawValue: m.id)?.title ?? m.id
            let agreed = m.n > 0 ? "\(m.agreed) of \(m.n)" + (m.tolerance.map { " within ±\(num($0, m.unit))" } ?? "") : "–"
            let interval = m.n > 0 ? "\(pct(m.low))–\(pct(m.high))" : "no data"
            var error = "–"
            if m.kind == .error, let mean = m.meanAbsError {
                let ci = m.meanAbsErrorLow.flatMap { lo in m.meanAbsErrorHigh.map { "\(num(lo, nil))–\(num($0, nil))" } } ?? "n/a"
                error = "\(num(mean, m.unit)) (\(ci)); \(num(m.medianAbsError, m.unit)); \(m.bias.map { String(format: "%+.2f", $0) } ?? "–")"
            }
            lines.append("| \(title) | \(agreed) | \(m.n) | \(interval) | \(error) | \(m.labelCantTell) | \(m.engineNotMeasurable) |")
        }
        for m in metrics {
            if let c = m.caveat { lines += ["", "*\(AccuracyMetricID(rawValue: m.id)?.title ?? m.id):* \(c)"] }
        }
        if let notes { lines += ["", notes] }
        return lines.joined(separator: "\n")
    }

    /// Replaces the generated block between `<!-- eval:start -->` and `<!-- eval:end -->` in `doc`.
    public func replacingTable(in doc: String) -> String? {
        let start = "<!-- eval:start -->", end = "<!-- eval:end -->"
        guard let s = doc.range(of: start), let e = doc.range(of: end), s.upperBound <= e.lowerBound else { return nil }
        return doc.replacingCharacters(in: s.upperBound..<e.lowerBound, with: "\n" + markdown() + "\n")
    }
}

// MARK: - "How accurate is this?"

/// The words of the accuracy card in the confidence badge's "What does this mean?" sheet.
public enum AccuracyCardText {
    public static let title = "How accurate is this?"

    /// What the card says for `metric`, or nil when no card should show: simulated data never gets
    /// an accuracy number.
    public static func lines(_ metric: AccuracyMetricID, report: AccuracyReport?, simulated: Bool) -> [String]? {
        guard !simulated else { return nil }
        if metric == .ballSpeed, (report?.metric(.ballSpeed)?.n ?? 0) == 0 {
            return speedNotChecked
        }
        let name = metric.cardName
        guard let report, let m = report.metric(metric), m.labelled > 0 else {
            return ["Not checked yet: we haven't compared \(name) with a person's labels, so we can't say how often it's right."]
        }
        var out: [String] = []
        if m.n == 0 {
            out.append("Not checked yet: on the \(balls(m.labelled)) labelled so far, a person or the app couldn't tell, so there's nothing to compare.")
        } else {
            let small = m.n < AccuracyReport.smallSampleBelow ? "; small sample" : ""
            out.append("\(name.prefix(1).uppercased() + name.dropFirst()) agreed with a person on \(m.agreed) of \(m.n) labelled \(m.n == 1 ? "ball" : "balls") (\(report.sample.summary)\(small)).")
            if let lo = m.low, let hi = m.high {
                if let c = m.caveat { out.append(c) }
                out.append("With so few balls the true rate could be anywhere from \(percent(lo)) to \(percent(hi)) (95% range).")
            }
            let skipped = m.labelCantTell + m.engineNotMeasurable
            if skipped > 0 {
                out.append("\(skipped == 1 ? "1 more ball isn't" : "\(skipped) more balls aren't") counted: the person or the app couldn't tell.")
            }
        }
        if metric == .lengthBand, (report.metric(.lengthTape)?.n ?? 0) == 0 {
            out.append("Not yet checked against tape marks on a real pitch.")
        }
        if !report.sample.labelsReviewed {
            out.append("The labels are a first pass and haven't been double-checked yet.")
        }
        if let date = report.date, let shown = displayDate(date) { out.append("Last checked \(shown).") }
        return out
    }

    /// Speed has no ground truth until a radar-gun session (docs/SPEED.md §7).
    public static let noRadar = "Not checked against a radar gun yet"

    /// The speed card before the radar session.
    public static let speedNotChecked = [
        noRadar + ": no speed here has been compared with a measured one, so we can't say how often it's right.",
        "Each speed is an estimate with its likely range (95 %), worked out from how well the pitch was calibrated, the frame rate and how well the ball's flight fitted. The true speed should usually be inside it.",
        "Before speed loses its Beta label, we'll time at least 30 balls with a radar gun and need 9 in 10 within 5 km/h.",
    ]

    static func balls(_ n: Int) -> String { "\(n) \(n == 1 ? "ball" : "balls")" }
    static func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

    static func displayDate(_ iso: String) -> String? {
        let p = DateFormatter()
        p.locale = Locale(identifier: "en_US_POSIX")
        p.dateFormat = "yyyy-MM-dd"
        guard let d = p.date(from: iso) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "d MMM yyyy"
        return f.string(from: d)
    }
}

extension AccuracyMetricID {
    /// The metric's name inside a sentence on the card.
    var cardName: String {
        switch self {
        case .headStability: "head stability"
        case .balance: "balance at contact"
        case .firstMovement: "first movement"
        case .lengthBand: "the length zone"
        case .ballSpeed: "ball speed"
        default: title.lowercased()
        }
    }
}
