import Foundation
import CRContract
import CRDomain
import CREngines
import CRDesign

/// "How accurate is this?" (Cycle 2 #1): the measured accuracy of an on-device metric, from the
/// bundled `contract/config/accuracy.v1.json` that `make eval` writes (docs/ML.md §5). Shown in a
/// confidence badge's "What does this mean?" sheet. Only for the on-device engine: simulated data
/// never gets an accuracy number, and other engines have no evaluation yet.
enum AccuracyCard {
    /// Nil when the file is missing or unreadable: the card then says the metric hasn't been checked.
    static let report: AccuracyReport? = try? BundledContract.decode(AccuracyReport.self, config: AccuracyReport.configName)

    /// The card's paragraphs for `metric` in `result`, or nil when no card should show.
    static func lines(_ metric: AccuracyMetricID, for result: AnalysisResult, report: AccuracyReport? = AccuracyCard.report) -> [String]? {
        guard result.engine.id == OnDeviceAnalysis.engineID else { return nil }
        return AccuracyCardText.lines(metric, report: report, simulated: result.engine.isSimulated)
    }

    /// The evaluated metric behind a skill card, if any.
    static func metric(forSkill id: String) -> AccuracyMetricID? {
        switch id {
        case "head_stability": .headStability
        case "balance": .balance
        case "footwork": .firstMovement
        default: nil
        }
    }
}

extension ConfidenceBadge {
    /// Adds the "How accurate is this?" card for `metric` when `result` came from the on-device engine.
    func accuracy(_ metric: AccuracyMetricID?, in result: AnalysisResult) -> ConfidenceBadge {
        accuracy(metric.flatMap { AccuracyCard.lines($0, for: result) })
    }
}
