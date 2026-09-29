import Testing
import Foundation
@testable import CRContract
@testable import CRDomain

@Suite("Review Deck labels")
struct ReviewTests {
    @Test func confirmTurnsShownFactsIntoUserLabels() {
        let d = ball(1, shotConf: 0.5, runs: 2, runsSource: .simulated).applying(.confirm)
        #expect(d.reviewState == .confirmed)
        #expect(d.shot?.type?.source == .userLabeled)
        #expect(d.shot?.type?.confidence == 1)
        #expect(d.shot?.type?.value == .coverDrive)
        #expect(d.contact?.quality?.source == .userLabeled)
        #expect(d.outcome?.runs?.source == .userLabeled)
        // Things the card doesn't show stay as the engine measured them.
        #expect(d.ball?.pitch?.source == .simulated)
        #expect(d.contact?.timing?.source == .simulated)
    }

    @Test func correctionsAreUserLabelledAndMarkedCorrected() {
        let d = ball(1, quality: .middled).applying(.correct(.init(contactQuality: .thinEdge, runs: 0, dismissal: .caught)))
        #expect(d.reviewState == .corrected)
        #expect(d.contact?.quality == Measured(.thinEdge, confidence: 1, source: .userLabeled))
        #expect(d.outcome?.runs == Measured(0, confidence: 1, source: .userLabeled))
        #expect(d.outcome?.dismissal == Measured(.caught, confidence: 1, source: .userLabeled))
    }

    @Test func correctionThatChangesNothingIsAConfirmation() {
        let d = ball(1, shot: .pull, quality: .middled).applying(.correct(.init(shotType: .pull, contactQuality: .middled)))
        #expect(d.reviewState == .confirmed)
        #expect(d.shot?.type?.source == .userLabeled)
    }

    @Test func addingRunsToAnUnlabelledBallIsACorrection() {
        let d = ball(1).applying(.correct(.init(runs: 4)))
        #expect(d.reviewState == .corrected)
        #expect(d.outcome?.runs?.value == 4)
        #expect(d.outcome?.dismissal == nil)
    }

    @Test func correctingToALeaveClearsContact() {
        let d = ball(1, shot: .coverDrive, timing: .late, quality: .thinEdge, direction: 40).applying(.correct(.init(shotType: .leave)))
        #expect(d.shot?.type?.value == .leave)
        #expect(d.contact?.quality?.value == .noContact)
        #expect(d.contact?.timing == nil)
        #expect(d.shot?.directionDeg == nil)
    }

    @Test func rejectRemovesTheBallFromMetricsAndPatterns() throws {
        let ds = (1...13).map { ball($0, y: 3.0, move: .forward) }
        var r = try makeResult(ds)
        r = r.applying(.reject, to: "d1")
        #expect(r.deliveries[0].reviewState == .rejected)
        let footwork = try #require(try metricsEvaluator().measured(r).first { $0.metricId == "footwork" })
        #expect(footwork.sampleSize == 12)
        r = r.applying(.reject, to: "d2")
        #expect(try defaultEvaluator().evaluate(r) == [.insufficientSession(have: 11, need: 12)])
        #expect(try metricsEvaluator().evaluate(r) == [.insufficientSession(have: 11, need: 12)])
    }

    @Test func labellingRunsFlowsIntoTheAttackMetric() throws {
        var r = try makeResult((1...12).map { ball($0, shot: .coverDrive) })
        let before = try #require(try metricsEvaluator().measured(r).first { $0.metricId == "attack" })
        #expect(before.labelledRuns == nil)
        r = r.applying(.correct(.init(runs: 4)), to: "d3").applying(.correct(.init(runs: 2)), to: "d4")
        let after = try #require(try metricsEvaluator().measured(r).first { $0.metricId == "attack" })
        #expect(after.labelledRuns == LabelledRuns(balls: 2, runs: 6))
    }

    @Test func unknownIdIsIgnored() throws {
        let r = try makeResult([ball(1)])
        #expect(r.applying(.reject, to: "nope") == r)
    }

    @Test func queueHoldsUnreviewedAndUncertainBalls() throws {
        let ds = [
            ball(1, review: .unreviewed),
            ball(2, review: .confirmed),                     // confident and confirmed: done
            ball(3, shotConf: 0.4, review: .confirmed),      // confirmed long ago but shot is a weak guess
            ball(4, review: .rejected),
            ball(5, contactConf: 0.3, review: .unreviewed),
        ]
        let queue = ReviewQueue.deliveries(in: try makeResult(ds)).map(\.id)
        // Least confident first, then bowling order.
        #expect(queue == ["d3", "d5", "d1"])

        // Once confirmed, the weak guesses are user labels and the ball leaves the queue.
        #expect(!ReviewQueue.needsReview(ds[2].applying(.confirm)))
        #expect(!ReviewQueue.needsReview(ds[0].applying(.reject)))
    }

    @Test func fixtureQueues() throws {
        #expect(ReviewQueue.deliveries(in: try fixture("session-nets-pace-rhb")).count == 29)
        #expect(ReviewQueue.deliveries(in: try fixture("session-broadcast-partial")).isEmpty)
    }
}
