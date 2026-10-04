import Foundation
import Testing
import CRDomain
import CRScoring
@testable import CrickRoutes

@Suite("Scoring session (the scoring pad's model)")
struct ScoringSessionTests {
    /// A started match saved in a fresh store, and a session on it.
    func session(_ sb: TestSandbox, _ match: Match? = nil) throws -> (ScoringSession, ScoringStore) {
        let store = sb.scoringStore()
        let match = try match ?? TestMatch.started()
        store.save(match)
        return (ScoringSession(match: match, store: store), store)
    }

    @Test func aLegalBallUpdatesTheStateAndIsSavedAtOnce() throws {
        try withSandbox { sb in
            let (session, store) = try session(sb)
            #expect(session.record(.ball(.runs(2))))
            #expect(session.state.currentInnings?.runs == 2)
            #expect(session.state.currentInnings?.legalBalls == 1)
            #expect(session.message == nil)
            // Saved after every ball: a fresh store (the app relaunched) has it.
            #expect(store.match(session.match.id)?.events.count == 3)
            #expect(sb.scoringStore().match(session.match.id)?.events.count == 3)

            session.ball(.four)
            #expect(sb.scoringStore().state(of: session.match)?.currentInnings?.runs == 6)
        }
    }

    @Test func anIllegalEventGetsAKindMessageAndChangesNothing() throws {
        try withSandbox { sb in
            let (session, store) = try session(sb)
            let before = session.match.storedJSON
            // Nobody is out, so a new batter isn't expected.
            #expect(!session.record(.newBatter("h3")))
            #expect(session.message == "That can't be recorded right now. Finish the current step first.")
            #expect(session.match.storedJSON == before)
            #expect(store.match(session.match.id)?.storedJSON == before)
            #expect(session.moment == nil)

            // An over bowled, then the same bowler again: the message names the player.
            for _ in 0..<6 { session.ball(.dot) }
            #expect(session.state.prompt == .newBowler)
            #expect(!session.record(.newBowler("a1")))
            #expect(session.message == "Player A1 bowled the last over. Pick someone else.")
            #expect(session.state.prompt == .newBowler)
            #expect(session.record(.newBowler("a2")))
        }
    }

    @Test func messagesForEveryScoringError() throws {
        try withSandbox { sb in
            let (session, _) = try session(sb)
            #expect(session.describe(.unknownPlayer("zz")) == "zz isn't in this match's squad.")
            #expect(session.describe(.playerAlreadyOut("h1")) == "Player H1 is already out.")
            #expect(session.describe(.bowlerOverLimit("a2")) == "Player A2 can't bowl any more overs.")
            #expect(session.describe(.invalidBall("Runs can't be negative")) == "Runs can't be negative.")
            #expect(session.describe(.invalidBall("Already a sentence.")) == "Already a sentence.")
            #expect(session.describe(.matchOver) == "The match is over. Undo to change the last ball, or edit any ball from the scorecard.")
        }
    }

    @Test func undoRemovesTheLastEventAndSaves() throws {
        try withSandbox { sb in
            let (session, _) = try session(sb)
            #expect(!session.canUndo, "undo stops at the toss and openers")
            session.undo()
            #expect(session.match.events.count == 2)

            session.ball(.four)
            session.ball(.runs(1))
            #expect(session.canUndo)
            session.undo()
            #expect(session.state.currentInnings?.runs == 4)
            #expect(session.state.striker == "h1")
            #expect(session.moment?.kind == .other)
            #expect(sb.scoringStore().match(session.match.id)?.events.count == 3)
            session.undo()
            #expect(!session.canUndo)
            #expect(session.state.currentInnings?.runs == 0)
        }
    }

    @Test func momentsMarkBoundariesAndWickets() throws {
        try withSandbox { sb in
            let (session, _) = try session(sb)
            let cases: [(BallEvent, ScoringSession.Moment.Kind, Bool)] = [
                (.four, .four, true), (.six, .six, true), (.dot, .dot, false),
                (.runs(2), .runs, false), (.wide(), .extra, false),
                (.out(.bowled, "h1"), .wicket, true),
            ]
            for (ball, kind, big) in cases {
                #expect(session.record(.ball(ball)))
                #expect(session.moment?.kind == kind)
                #expect(session.moment?.isBig == big)
            }
            // A rejected event isn't a moment: the last one stays.
            #expect(!session.record(.ball(.dot)))
            #expect(session.moment?.kind == .wicket)
        }
    }

    @Test func shotPlacementNeverChangesTheScore() throws {
        try withSandbox { sb in
            let (session, _) = try session(sb)
            session.ball(.four)
            let index = session.match.events.count - 1
            session.setShot(ShotPlacement(angleDeg: 60, distance: .boundary, type: .drive), forEventAt: index)
            #expect(session.state.currentInnings?.runs == 4)
            let reopened = sb.scoringStore().match(session.match.id)
            guard case let .ball(ball)? = reopened?.events[index] else { Issue.record("not a ball"); return }
            #expect(ball.shot?.angleDeg == 60)
            #expect(ball.shot?.type == .drive)
        }
    }

    @Test func aRecordThatDoesNotReplayWarnsInsteadOfScoring() throws {
        try withSandbox { sb in
            // Drop the openers from a stored match, so its balls can't be replayed.
            var match = try TestMatch.started()
            try match.record(.ball(.dot))
            var json = try #require(try JSONSerialization.jsonObject(with: match.storedJSON) as? [String: Any])
            var events = try #require(json["events"] as? [Any])
            events.remove(at: 1)
            json["events"] = events
            let broken = try JSONDecoder.iso8601.decode(Match.self, from: JSONSerialization.data(withJSONObject: json))

            let session = ScoringSession(match: broken, store: sb.scoringStore())
            #expect(session.replayError?.hasPrefix("This match's ball-by-ball record couldn't be read.") == true)
            #expect(session.state.innings.isEmpty)
        }
    }

    @Test func lookupsName() throws {
        try withSandbox { sb in
            let (session, _) = try session(sb)
            #expect(session.name("h1") == "Player H1")
            #expect(session.name(nil) == "—")
            #expect(session.teamName(TestMatch.home) == "Home Club")
            #expect(session.teamName(nil) == "—")
            #expect(session.squad(TestMatch.away).count == 5)
            #expect(session.other(TestMatch.home) == TestMatch.away)
            #expect(session.bowlerBlockReason("a1") == "Bowling now")
            #expect(session.bowlerBlockReason("a2") == nil)
        }
    }

    @Test func nextBattingSideFollowsTheToss() throws {
        try withSandbox { sb in
            var match = TestMatch.make()
            let store = sb.scoringStore()
            #expect(ScoringSession(match: match, store: store).nextBattingTeam == TestMatch.home)
            try match.record(.toss(winner: TestMatch.home, decision: .bowl))
            #expect(ScoringSession(match: match, store: store).nextBattingTeam == TestMatch.away)
        }
    }
}

// MARK: - Who may score

@Suite("Scoring roles on this phone")
struct ScoringRolesTests {
    @Test func withoutRolesOrMarksAnyoneHereCanScore() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            let match = try TestMatch.started()
            #expect(env.canScore(match))
            #expect(env.viewOnlyReason(match) == nil)
            #expect(env.roleLabel(match) == "You're scoring")
        }
    }

    @Test func snapshotsAndHandedOverMatchesAreViewOnly() throws {
        try withSandbox { sb in
            let env = try sb.environment()
            let match = try TestMatch.started()
            env.matchAccess.set(.snapshot, for: match.id)
            #expect(!env.canScore(match))
            #expect(env.roleLabel(match) == "View only")
            #expect(env.viewOnlyReason(match)?.contains("shared with a QR code") == true)

            env.matchAccess.set(.handedOver, for: match.id)
            #expect(!env.canScore(match))
            #expect(env.viewOnlyReason(match)?.contains("handed scoring to another phone") == true)

            env.matchAccess.set(.receivedHandover, for: match.id)
            #expect(env.canScore(match))
            #expect(env.viewOnlyReason(match) == nil)

            env.matchAccess.set(nil, for: match.id)
            #expect(env.matchAccess.access(match.id) == nil)
            #expect(env.canScore(match))
        }
    }

    @Test func viewOnlyMarksSurviveARelaunch() {
        withSandbox { sb in
            let access = sb.matchAccess()
            access.set(.snapshot, for: "m_1")
            access.set(.handedOver, for: "m_2")
            access.set(.receivedHandover, for: "m_3")
            let reopened = sb.matchAccess()
            #expect(reopened.access("m_1") == .snapshot)
            #expect(reopened.isViewOnly("m_1") && reopened.isViewOnly("m_2") && !reopened.isViewOnly("m_3"))
            #expect(!reopened.isViewOnly("m_unknown"))
            #expect(reopened.entries["m_2"]?.since != nil)
        }
    }

    @Test func onlyListedScorersCanScoreWhenSignedIn() throws {
        try withSandbox { sb in
            let auth = sb.auth()
            let env = try sb.environment(auth: auth)
            let owner = Account(id: "acc_owner", displayName: "Owner")
            let other = Account(id: "acc_other", displayName: "Other")
            let match = try TestMatch.started(scorers: [owner.id.rawValue])

            // A guest isn't restricted: V1 can't verify anyone.
            #expect(env.currentAccountID == nil)
            #expect(env.canScore(match))

            try auth.createAccount(other, legacyProfileExists: false)
            #expect(!env.canScore(match))
            #expect(env.viewOnlyReason(match)?.contains("Another account is scoring this match") == true)

            try auth.createAccount(owner, legacyProfileExists: false)
            #expect(env.canScore(match))

            // A snapshot is view only even for its scorer.
            env.matchAccess.set(.snapshot, for: match.id)
            #expect(!env.canScore(match))
        }
    }
}

extension JSONDecoder {
    static var iso8601: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
