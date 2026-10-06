import Foundation
import Testing
import CRContract
import CRDomain
import CREngines
import CRDesign
@testable import CrickRoutes

/// Ball speed (beta) in the results: never a bare number, always Beta, capped at Medium.
@Suite("Speed results")
struct SpeedResultTests {
    @Test func onDeviceResultsGetTheSpeedSummaryAndSimulatedOnesDont() throws {
        let zones = try Contract.zones(), patterns = try Contract.patterns()
        let onDevice = AnalysisModel(result: try Contract.result("session-ondevice-pose-ball"), zones: zones, patterns: patterns)
        let speed = try #require(onDevice.speedSummary)
        #expect(speed.measuredCount == 3)
        let fastest = try #require(speed.fastest)
        // The ball card's words: estimate, range and Beta together.
        let card = SpeedCopy.cardText(fastest)
        #expect(card.hasPrefix("≈ ") && card.contains(" km/h · ") && card.contains("–") && card.hasSuffix(" · Beta"), "\(card)")
        #expect(SpeedCopy.spoken(fastest.kph, fastest.lowKph, fastest.highKph).contains("likely between"))

        let simulated = AnalysisModel(result: try Contract.result(), zones: zones, patterns: patterns)
        #expect(simulated.speedSummary == nil, "demo speeds have no range, so they're never shown as speeds")
        let poseOnly = AnalysisModel(result: try Contract.result("session-ondevice-pose"), zones: zones, patterns: patterns)
        #expect(poseOnly.speedSummary == nil)
    }

    @Test func speedBadgesTopOutAtMediumAndTheCardSaysNoRadarYet() throws {
        #expect(ConfidenceBadge.Level(value: SpeedSummary.confidenceCap) == .medium)
        #expect(ConfidenceBadge.Level(value: BallThresholds.unvalidatedSpeedCap) == .medium)
        let result = try Contract.result("session-ondevice-pose-ball")
        let lines = try #require(AccuracyCard.lines(.ballSpeed, for: result))
        #expect(lines.first?.hasPrefix("Not checked against a radar gun yet") == true)
    }

    @Test func everySpeedReasonHasWordsAndAFix() {
        for r in SpeedGapReason.allCases {
            #expect(!SpeedCopy.reason(r).isEmpty && !SpeedCopy.fix(r).isEmpty)
        }
    }
}
