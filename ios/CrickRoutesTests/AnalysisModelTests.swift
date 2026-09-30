import Foundation
import Testing
import CRContract
import CRDomain
@testable import CrickRoutes

/// A clock the test moves by hand: records seeks, and `tick(to:)` plays a time update.
final class FakePlayback: PlaybackController {
    private(set) var currentTime: Double = 0
    let duration: Double
    private(set) var isPlaying = false
    var onTimeUpdate: ((Double) -> Void)?
    private(set) var seeks: [Double] = []

    init(duration: Double) { self.duration = duration }

    func play() { isPlaying = true }
    func pause() { isPlaying = false }

    func seek(to seconds: Double) {
        currentTime = min(max(0, seconds), duration)
        seeks.append(currentTime)
        onTimeUpdate?(currentTime)
    }

    /// The video reached `t` while playing.
    func tick(to t: Double) {
        currentTime = t
        onTimeUpdate?(t)
    }
}

@Suite("Analysis screen model")
struct AnalysisModelTests {
    let result: AnalysisResult
    let playback: FakePlayback
    let model: AnalysisModel

    init() throws {
        result = try Contract.result()
        playback = FakePlayback(duration: result.input.durationSeconds)
        model = AnalysisModel(result: result, zones: try Contract.zones(), patterns: try Contract.patterns(), playback: playback)
    }

    var balls: [Delivery] { model.deliveries }

    @Test func opensOnTheFirstBallCuedUp() {
        #expect(balls.count == 84)
        #expect(model.selectedID == balls[0].id)
        #expect(playback.seeks == [AnalysisModel.cueTime(balls[0])])
        #expect(!model.isFiltering)
        #expect(model.visibleCount == 84)
    }

    @Test func cueTimeShowsTheRunUpButNeverStartsBeforeTheBall() throws {
        let d = balls[3]
        let release = try #require(d.timing.release)
        #expect(AnalysisModel.cueTime(d) == max(d.timing.start, release - 1.5))
        #expect(AnalysisModel.cueTime(d) >= d.timing.start)
    }

    @Test func selectingABallCuesTheVideoToIt() {
        model.select(balls[10].id)
        #expect(model.selectedID == balls[10].id)
        #expect(model.selected?.id == balls[10].id)
        #expect(playback.seeks.last == AnalysisModel.cueTime(balls[10]))
        let seeks = playback.seeks.count
        model.select("not_a_ball")
        #expect(model.selectedID == balls[10].id)
        #expect(playback.seeks.count == seeks)
    }

    @Test func stepMovesThroughVisibleBallsAndStopsAtTheEnds() {
        model.step(1)
        #expect(model.selectedID == balls[1].id)
        model.step(-5)
        #expect(model.selectedID == balls[0].id)
        model.select(balls[83].id)
        model.step(1)
        #expect(model.selectedID == balls[83].id)
    }

    @Test func categoryFiltersCountOnlyMatchingBalls() {
        let edged = balls.filter { ContactCategory($0) == .edged }.count
        let beaten = balls.filter { ContactCategory($0) == .beaten }.count
        #expect(edged > 0 && beaten > 0)

        model.toggle(.edged)
        #expect(model.isFiltering)
        #expect(model.visibleCount == edged)
        #expect(balls.filter(model.isVisible).allSatisfy { ContactCategory($0) == .edged })
        model.toggle(.beaten)
        #expect(model.visibleCount == edged + beaten)
        model.toggle(.edged)
        #expect(model.visibleCount == beaten)
        model.clearFilters()
        #expect(model.visibleCount == 84 && !model.isFiltering)
    }

    @Test func lowConfidenceFilterHidesUncertainPitchReadings() throws {
        // Every pitch reading in this fixture is confident: make three uncertain, drop one.
        let mixed = try Contract.result { json in
            var deliveries = json["deliveries"] as! [[String: Any]]
            for i in [1, 4, 6] { deliveries[i][path: "ball", "pitch", "confidence"] = 0.45 }
            deliveries[8][path: "ball", "pitch"] = nil
            json["deliveries"] = deliveries
        }
        let model = AnalysisModel(result: mixed, zones: try Contract.zones(), patterns: try Contract.patterns(),
                                  playback: FakePlayback(duration: mixed.input.durationSeconds))
        let uncertain = Set([1, 4, 6, 8].map { model.deliveries[$0].id })
        model.hideLowConfidence = true
        #expect(model.isFiltering)
        #expect(model.visibleCount == 80)
        #expect(model.deliveries.filter(model.isVisible).allSatisfy { !uncertain.contains($0.id) })

        model.toggle(.middled)
        let both = model.deliveries.filter { !uncertain.contains($0.id) && ContactCategory($0) == .middled }.count
        #expect(model.visibleCount == both)
    }

    // MARK: Evidence Reel

    /// Balls 2, 5 and 9 (in video order) as the reel.
    var reel: [Delivery] { [balls[2], balls[5], balls[9]] }

    @Test func theReelStartsOnItsFirstBallAndShowsOnlyItsBalls() {
        model.toggle(.beaten)
        model.playEvidence(reel.reversed().map(\.id), title: "Beaten outside off")
        #expect(model.evidence?.title == "Beaten outside off")
        // The reel overrides the category filter while it plays.
        #expect(model.visibleCount == 3)
        #expect(model.panel == .pitchMap)
        #expect(model.selectedID == reel[0].id, "video order, not the order given")
        #expect(playback.seeks.last == AnalysisModel.cueTime(reel[0]))
        #expect(playback.isPlaying)
        #expect(!model.isVisible(balls[3]))
    }

    @Test func theReelJumpsPastOtherBallsToTheNextEvidenceBall() {
        model.playEvidence(reel.map(\.id), title: "Reel")
        // The end of ball 2 plays: straight on to ball 5, never 3 or 4.
        playback.tick(to: reel[0].timing.end - 0.01)
        #expect(model.selectedID == reel[1].id)
        #expect(playback.seeks.last == AnalysisModel.cueTime(reel[1]))

        // Dead time after a ball (e.g. a stale time update): forward to the next evidence ball.
        playback.tick(to: reel[1].timing.end + 1)
        #expect(playback.seeks.last == AnalysisModel.cueTime(reel[2]))

        // After the last evidence ball there's nothing left: playback stops.
        playback.tick(to: reel[2].timing.end - 0.01)
        #expect(!playback.isPlaying)
        #expect(model.selectedID == reel[2].id)
    }

    @Test func withoutFiltersPlaybackSkipsTheDeadTimeBetweenBalls() {
        playback.play()
        playback.tick(to: balls[0].timing.end + 2)
        #expect(playback.seeks.last == AnalysisModel.cueTime(balls[1]))

        model.skipBetweenBalls = false
        let seeks = playback.seeks.count
        playback.tick(to: balls[1].timing.end + 2)
        #expect(playback.seeks.count == seeks)
    }

    @Test func timeUpdatesAreIgnoredWhilePaused() {
        let seeks = playback.seeks.count
        playback.tick(to: balls[20].timing.start + 0.5)
        #expect(model.selectedID == balls[0].id)
        #expect(playback.seeks.count == seeks)
    }

    @Test func playingIntoABallSelectsIt() {
        model.skipBetweenBalls = false
        playback.play()
        playback.tick(to: balls[7].timing.start + 0.2)
        #expect(model.selectedID == balls[7].id)
    }

    // MARK: delivery(at:)

    @Test func deliveryAtTimeBoundaries() {
        let first = balls[0], second = balls[1], last = balls[83]
        #expect(model.delivery(at: 0) == nil, "before the first ball")
        #expect(model.delivery(at: first.timing.start - 0.001) == nil)
        #expect(model.delivery(at: first.timing.start)?.id == first.id, "exact start")
        #expect(model.delivery(at: (first.timing.start + first.timing.end) / 2)?.id == first.id)
        #expect(model.delivery(at: first.timing.end)?.id == first.id, "exact end")
        #expect(model.delivery(at: first.timing.end + 0.001) == nil, "between balls")
        #expect(model.delivery(at: second.timing.start - 0.001) == nil)
        #expect(model.delivery(at: second.timing.start)?.id == second.id)
        #expect(model.delivery(at: last.timing.end)?.id == last.id)
        #expect(model.delivery(at: last.timing.end + 0.001) == nil, "after the last ball")
    }

    // MARK: Review

    @Test func reviewDecisionsUpdateTheModelAndUndo() {
        let target = balls[4].id
        model.select(target)
        #expect(!model.canUndoReview)
        model.review(.reject, deliveryId: target)
        #expect(model.deliveries.count == 83)
        #expect(!model.deliveries.contains { $0.id == target })
        #expect(model.selectedID == model.deliveries.first?.id, "a rejected ball can't stay selected")
        #expect(model.canUndoReview)
        #expect(!model.persistsEdits)

        model.undoReview()
        #expect(model.deliveries.count == 84)
        #expect(!model.canUndoReview)
    }

    @Test func rejectingEveryEvidenceBallEndsTheReel() {
        model.playEvidence([balls[2].id], title: "One ball")
        model.review(.reject, deliveryId: balls[2].id)
        #expect(model.evidence == nil)
    }
}
