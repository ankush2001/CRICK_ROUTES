import Foundation
import Testing
import UIKit
@testable import CrickRoutes
import CRContract
import CRDomain
import CRScoring

/// Speed gun mode in the app (Cycle 3 #5): its voice is on by default here only and says the
/// range; the setup makes one bowler and nobody batting; the spell is kept as live values until
/// the full analysis has run, then saved into the session's live log for the bowler.
@Suite("Speed gun (app)")
struct SpeedGunAppTests {
    final class FakeSpeaker: LiveSpeaking {
        var said: [String] = []
        func say(_ text: String) { said.append(text) }
        func announce(_ text: String) {}
    }

    static let setup = SessionSetup(battingHand: .right, cameraPosition: .behindBowler, ballType: .leather)
    static let fast = LiveBallResult(number: 1, release: 5, bounce: 5.4, speedKph: 101.2, speedLowKph: 93.4, speedHighKph: 109.1,
                                     speedConfidence: 0.7, publishedAt: 5.5)
    static let miss = LiveBallResult(number: 2, release: 30, speedGap: .bounceNotFound, publishedAt: 31)

    @Test func theVoiceIsOnByDefaultInSpeedGunModeOnlyAndSaysTheRange() throws {
        try withSandbox { sb in
            let plain = LiveModeModel(setup: Self.setup, zones: nil, motion: FakeMotionSource(), speaker: FakeSpeaker(), defaults: sb.defaults)
            #expect(!plain.voiceOn, "plain live mode stays off by default")
            let speaker = FakeSpeaker()
            let gun = LiveModeModel(setup: Self.setup, zones: nil, voice: .speedGun(SpeedGunOptions(voiceStyle: .full)),
                                    motion: FakeMotionSource(), speaker: speaker, defaults: sb.defaults)
            #expect(gun.voiceOn)
            _ = gun.recordingStarted(fps: 240, format: nil, clock: { 0 })
            #expect(speaker.said == [SpeedGunVoice.intro], "once, before the first ball: speeds are beta")
            gun.handle(.ball(Self.fast))
            gun.handle(.ball(Self.miss))
            #expect(speaker.said.dropFirst() == ["Ball 1: about 101, between 93 and 109.", "Ball 2: not measured: bounce not seen."])
            // Turning the speed gun's voice off doesn't touch plain live mode's setting, and is remembered.
            gun.voiceOn = false
            #expect(sb.defaults.object(forKey: SpeedGunModel.voiceKey) as? Bool == false)
            #expect(sb.defaults.object(forKey: LiveModeModel.voiceKey) == nil)
            let short = FakeSpeaker()
            let again = LiveModeModel(setup: Self.setup, zones: nil, voice: .speedGun(SpeedGunOptions(voiceStyle: .short)),
                                      motion: FakeMotionSource(), speaker: short, defaults: sb.defaults)
            #expect(!again.voiceOn)
            again.voiceOn = true
            again.handle(.ball(Self.fast))
            #expect(short.said == ["About 101."])
        }
    }

    @Test func skippedDeliveriesCountTowardsTheOver() throws {
        try withSandbox { sb in
            let m = LiveModeModel(setup: Self.setup, zones: nil, voice: .speedGun(SpeedGunOptions(voiceStyle: .full)),
                                  motion: FakeMotionSource(), speaker: FakeSpeaker(), defaults: sb.defaults)
            _ = m.recordingStarted(fps: 240, format: nil, clock: { 0 })
            m.handle(.ball(Self.fast))
            m.handle(.skipped(LiveSkip(time: 20, reason: .warm)))
            m.handle(.ball(Self.miss))
            #expect(m.skippedCount == 1)
            #expect(SpeedGunHUD(results: m.results, skipped: m.skippedCount).overText == "Over 1 · ball 3")
        }
    }

    @Test func theSetupMakesOneBowlerAndNobodyBatting() throws {
        try withSandbox { sb in
            let scoring = sb.scoringStore()
            scoring.save(ScoringPlayer(id: PlayerID("p_jas"), name: "Jas Rai", role: .bowler, bowlingStyle: .spin))
            let env = try sb.environment(scoring: scoring)
            let m = sb.withGlobals { SpeedGunModel(env: env, bowlerID: "p_jas", meID: nil, defaults: sb.defaults) }
            #expect(m.flow.setup.cameraPosition == .behindBowler && m.flow.setup.batterID == nil)
            #expect(m.bowlerName == "Jas Rai" && m.bowlerType == .spin, "from their profile, with their style")
            #expect(m.voiceOn && m.voiceStyle == .full)
            m.start()
            #expect(m.stage == .live)
            #expect(m.flow.setup.bowlers.count == 1 && m.flow.setup.bowlers[0].name == "Jas Rai" && m.flow.setup.bowlers[0].type == .spin)
            m.cancelLive()
            #expect(m.stage == .setup)
            // A player who isn't in the roster is never the bowler.
            let other = sb.withGlobals { SpeedGunModel(env: env, bowlerID: "p_gone", meID: nil, defaults: sb.defaults) }
            #expect(other.bowlerID == nil && other.bowlerName == nil)
        }
    }

    @Test func theSpellIsLiveUntilCheckedThenSavedToTheBowlersSession() async throws {
        try await withSandbox { sb in
            let scoring = sb.scoringStore()
            scoring.save(ScoringPlayer(id: PlayerID("p_jas"), name: "Jas Rai", role: .bowler, bowlingStyle: .pace))
            let env = try sb.environment(scoring: scoring)
            let m = sb.withGlobals { SpeedGunModel(env: env, bowlerID: "p_jas", meID: nil, defaults: sb.defaults) }
            m.start()
            let url = sb.root.appendingPathComponent("spell.mov")
            try await TestVideo.make(at: url, seconds: 21)
            var log = LiveSessionLog(recordedAt: Date(timeIntervalSince1970: 1_790_000_000), fps: 240, ballType: .leather)
            log.results = [Self.fast, Self.miss]
            log.skips = [LiveSkip(time: 50, reason: .fellBehind)]
            await m.finishLive(LiveSessionOutcome(videoURL: url, log: log, calibration: nil))
            // At once: the live values, unchecked, and no save until the full analysis has run.
            #expect(m.stage == .summary && !m.canSave)
            #expect(m.spell.balls.map(\.check) == [.live, .live] && m.spell.ballCount == 3)
            let done = await waitUntil(timeout: .seconds(20)) { m.finishedResult != nil }
            #expect(done, "analysis: \(m.flow.analysis)")
            // The simulated engine can't check live speeds, so the spell stays live values, said so.
            #expect(m.checkedBySimulation && !m.spell.isReconciled && m.canSave)
            m.save()
            let saved = try #require(m.savedSpell)
            #expect(saved.bowlerPlayerID == "p_jas" && saved.bowlerName == "Jas Rai" && saved.savedAt != nil && !m.canSave)
            let kept = try #require(LiveResultStore(folder: env.store.liveFolder).load(sessionId: m.flow.sessionId))
            #expect(kept.speedGun == saved && kept.results == [Self.fast, Self.miss])
            #expect(SpeedGunModel.savedSpells(for: "p_jas", in: env.store.liveFolder) == [saved])
            #expect(SpeedGunModel.savedSpells(for: "p_other", in: env.store.liveFolder).isEmpty)
            // Deleting the session deletes the spell with it.
            env.store.delete(m.flow.sessionId)
            #expect(SpeedGunModel.savedSpells(for: "p_jas", in: env.store.liveFolder).isEmpty)
        }
    }

    @Test func theProfileEntryIsForBowlers() {
        #expect(SpeedGunProfileRow.shows(ScoringPlayer(id: PlayerID("a"), name: "A", role: .bowler), hasBowled: false))
        #expect(SpeedGunProfileRow.shows(ScoringPlayer(id: PlayerID("b"), name: "B", bowlingStyle: .pace), hasBowled: false))
        #expect(SpeedGunProfileRow.shows(ScoringPlayer(id: PlayerID("c"), name: "C", role: .batter), hasBowled: true))
        #expect(!SpeedGunProfileRow.shows(ScoringPlayer(id: PlayerID("d"), name: "D", role: .batter, bowlingStyle: BowlingStyle.none), hasBowled: false))
        #expect(SpeedGunCopy.voiceExample(.full) == "Ball 4: about 112, between 104 and 120.")
        #expect(SpeedGunCopy.voiceExample(.short) == "About 112.")
    }
}
