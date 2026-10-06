import Foundation
import Testing
import CRContract
import CRDomain
@testable import CrickRoutes

@Suite("How to record")
struct HowToRecordTests {
    // MARK: Goal → camera position

    @Test func eachGoalSetsItsCameraPosition() {
        #expect(RecordingGoal.batting.cameraPosition == .sideOnOff)
        #expect(RecordingGoal.pitchMap.cameraPosition == .behindBowler)
        #expect(RecordingGoal.speed.cameraPosition == .behindBowler, "speed is measured behind the bowler for now")
        #expect(RecordingGoal.speed.setup == .behindBowler)
        #expect(RecordingGoal.speed.setupNote?.contains("240 fps") == true)
        #expect(RecordingGoal.pitchMap.setupNote == nil && RecordingGoal.batting.setupNote == nil)
        #expect(RecordingGoal.pitchMap.setup == .behindBowler)
        #expect(RecordingGoal.batting.setup == .sideOn)
    }

    @Test func cameraPositionsMapBackToGoals() {
        #expect(RecordingGoal(cameraPosition: .sideOnOff) == .batting)
        #expect(RecordingGoal(cameraPosition: .sideOnLeg) == .batting)
        #expect(RecordingGoal(cameraPosition: .behindBowler) == .pitchMap)
        #expect(RecordingGoal(cameraPosition: .behindBatter) == nil)
        #expect(RecordingGoal(cameraPosition: .unknown) == nil)
    }

    @Test func speedIsOpenAsBeta() {
        #expect(RecordingGoal.allCases.filter { !$0.isAvailable }.isEmpty)
        #expect(!RecordingGoal.speed.subtitle.contains("Coming soon"))
        #expect(RecordingGoal.speed.subtitle.contains("beta") && RecordingGoal.speed.subtitle.contains("240 fps"))
    }

    @Test func choosingAGoalInTheFlowSetsTheSetupAndSpeedSharesTheBehindBowlerView() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            let flow = sb.withGlobals { NewAnalysisFlow(env: env) }
            #expect(flow.goal == .batting, "side-on is the default")
            flow.chooseGoal(.pitchMap)
            #expect(flow.setup.cameraPosition == .behindBowler)
            #expect(flow.goal == .pitchMap)
            flow.chooseGoal(.speed)
            #expect(flow.setup.cameraPosition == .behindBowler)
            #expect(flow.goal == .speed, "the flow remembers Speed, not Pitch map, for the same view")
            #expect(flow.needsCalibration, "speed needs the both-ends calibration too")
            flow.setup.cameraPosition = .behindBatter
            #expect(flow.goal == nil)
            flow.chooseGoal(.batting)
            #expect(flow.setup.cameraPosition == .sideOnOff)
        }
    }

    // MARK: Checklist

    @Test func checklistTicksAreOptionalAndSetTheExpectation() {
        var list = RecordingChecklist()
        #expect(list.tickedCount == 0 && !list.allTicked)
        #expect(list.expectation.hasPrefix("Ticks are optional"))

        list.toggle(.tripod)
        list.toggle(.stumps)
        #expect(list.isTicked(.tripod) && list.isTicked(.stumps) && !list.isTicked(.light))
        #expect(list.expectation == "Some balls may not be measurable.")
        #expect(list.summary == "2 of 6 ticked")

        list.toggle(.tripod)
        #expect(!list.isTicked(.tripod) && list.tickedCount == 1)

        for item in RecordingChecklist.Item.allCases where !list.isTicked(item) { list.toggle(item) }
        #expect(list.allTicked)
        #expect(list.expectation.hasPrefix("All set"))
    }

    @Test func skippingTheChecklistKeepsItsTicks() {
        var list = RecordingChecklist()
        list.toggle(.storage)
        list.isSkipped = true
        #expect(list.isTicked(.storage))
        list.isSkipped = false
        #expect(list.tickedCount == 1)
    }

    @Test func frameRateNotesCoverEveryPhone() {
        let detail = RecordingChecklist.Item.frameRate.detail
        #expect(detail.contains("XS") && detail.contains("240 fps") && detail.contains("Record Slo-mo"))
    }

    // MARK: Level maths

    /// Gravity for a phone rolled `degrees` from upright, in portrait or landscape, tipped `pitch` toward the ground.
    private func gravity(roll degrees: Double, landscape: Bool = false, pitch: Double = 0) -> (Double, Double, Double) {
        let r = (degrees + (landscape ? 90 : 0)) * .pi / 180, p = pitch * .pi / 180
        return (sin(r) * cos(p), -cos(r) * cos(p), -sin(p))
    }

    @Test(arguments: [(0.0, RecordingCheck.Level.good), (1.9, .good), (-1.99, .good), (3.0, .fair), (-4.9, .fair), (5.5, .poor), (-12, .poor)])
    func levelChipFollowsRoll(roll: Double, expected: RecordingCheck.Level) {
        for landscape in [false, true] {
            let g = gravity(roll: roll, landscape: landscape, pitch: 20)
            let tilt = LevelCheck.tiltDegrees(gravityX: g.0, y: g.1, z: g.2)
            #expect(tilt.map { abs($0 - roll) < 0.01 } == true, "roll \(roll), landscape \(landscape): \(String(describing: tilt))")
            #expect(LevelCheck.level(tilt: tilt) == expected)
        }
    }

    @Test func levelIsUnknownWhenThePhoneFacesTheSkyOrGround() {
        #expect(LevelCheck.tiltDegrees(gravityX: 0, y: -0.1, z: -0.99) == nil)
        #expect(LevelCheck.check(tilt: nil).level == nil)
    }

    @Test func liveChecksReadAFakeMotionSource() {
        let motion = FakeMotionSource()
        let checks = RecordingChecks(motion: motion, freeSpace: { 5_000_000_000 })
        checks.start()
        #expect(motion.isRunning)
        #expect(checks.check(.level).level == nil, "no reading yet")
        #expect(checks.check(.steady).level == nil)
        #expect(checks.check(.storage).level == .good)

        let level = gravity(roll: 1)
        motion.send(gravity: level, rotation: 0, at: 0)
        #expect(checks.check(.level).level == .good)
        #expect(checks.check(.steady).level == .poor, "not still for a second yet")

        motion.send(gravity: level, rotation: 0.05, at: 1.2)
        #expect(checks.check(.steady).level == .good)

        let tilted = gravity(roll: 4, landscape: true)
        motion.send(gravity: tilted, rotation: 0.6, at: 1.5)
        #expect(checks.check(.level).level == .fair)
        #expect(checks.check(.level).text == "Tilted 4°")
        #expect(checks.check(.steady).level == .poor, "moving")
        #expect(checks.topFix == SteadyCheck.check(isSteady: false).fix, "the worst check's fix shows")

        motion.send(gravity: tilted, rotation: 0.01, at: 2.0)
        #expect(checks.check(.steady).level == .poor, "still settling")
        motion.send(gravity: tilted, rotation: 0.01, at: 2.6)
        #expect(checks.check(.steady).level == .good)

        checks.stop()
        #expect(!motion.isRunning)
    }

    @Test func checksAreAdvisoryAndStumpsIsAManualTick() {
        let checks = RecordingChecks(motion: FakeMotionSource(), freeSpace: { nil })
        #expect(checks.check(.stumps).level == .fair)
        checks.stumpsConfirmed = true
        #expect(checks.check(.stumps).level == .good)
        #expect(checks.checks.map(\.kind) == [.stumps, .level, .frameRate, .steady, .storage])
    }

    @Test func frameRateAndStorageThresholds() {
        #expect(FrameRateCheck.check(fps: 240).level == .good)
        #expect(FrameRateCheck.check(fps: 239.98).level == .good)
        #expect(FrameRateCheck.check(fps: 120).level == .fair)
        #expect(FrameRateCheck.check(fps: 60).level == .poor)
        #expect(FrameRateCheck.check(fps: nil).level == nil)
        #expect(StorageCheck.check(freeBytes: 3_000_000_000).level == .good)
        #expect(StorageCheck.check(freeBytes: 2_000_000_000).level == .fair)
        #expect(StorageCheck.check(freeBytes: 500_000_000).level == .poor)
    }

    // MARK: Our promise

    @Test func promiseKeepsItsFourCorePointsAndNoAccuracyClaim() {
        #expect(OurPromise.headline == "Our promise to you")
        #expect(OurPromise.points.prefix(4).map(\.title) == ["No ads. Ever.", "Your stats, free forever.",
                                                              "Your videos stay on your phone.", "Honest numbers."])
        let all = ([OurPromise.intro, OurPromise.footer] + OurPromise.points.flatMap { [$0.title, $0.body] }).joined(separator: " ").lowercased()
        for banned in ["accurate", "precise", "ai-powered", "pro-level", "100%", "unlimited", "upload"] {
            #expect(!all.contains(banned), "promise says \"\(banned)\"")
        }
    }

    @Test func theVideoStepNeverSaysUploadOrOffline() {
        #expect(!PipelineStep.saveStepTitle.lowercased().contains("upload"))
        let message = PipelineStep.interruptedMessage(.networkUnavailable)
        #expect(!message.lowercased().contains("offline") && !message.lowercased().contains("upload"))
    }
}

private extension RecordingChecks {
    func check(_ kind: RecordingCheck.Kind) -> RecordingCheck { checks.first { $0.kind == kind }! }
}

/// Stands in for Core Motion: the test sends each reading by hand.
final class FakeMotionSource: MotionSource {
    private var onSample: ((MotionSample) -> Void)?
    var isRunning: Bool { onSample != nil }

    func start(_ onSample: @escaping (MotionSample) -> Void) { self.onSample = onSample }
    func stop() { onSample = nil }

    func send(gravity g: (Double, Double, Double), rotation: Double, at time: TimeInterval) {
        onSample?(MotionSample(gravity: (g.0, g.1, g.2), rotationRate: (0, 0, rotation), time: time))
    }
}
