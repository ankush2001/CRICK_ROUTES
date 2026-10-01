import Foundation
import Testing
import CRDomain
import CRScoring
@testable import CrickRoutes

/// Editing past balls from the app (Cycle 1 #4): permissions, saving, stats and the live
/// scoring session picking up an edit made on another screen.
@Suite("Match editing")
struct MatchEditingTests {
    @Test func anEditIsSavedAndTheStatsCacheFollows() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            var match = try TestMatch.started()
            try match.record(.ball(.runs(1)))
            store.save(match)
            let env = try sb.environment(scoring: store)
            #expect(store.batting("h1").runs == 1, "fills the stats cache")
            #expect(env.applyCorrection(.ball(target: 2, ball: .six), to: match.id) == nil)
            #expect(store.batting("h1").runs == 6 && store.state(of: store.match(match.id)!)?.currentInnings?.runs == 6)
            // Saved: a fresh store (the app relaunched) has the correction and the original ball.
            let reloaded = try #require(sb.scoringStore().match(match.id))
            #expect(reloaded.corrections.count == 1 && reloaded.events[2] == .ball(.runs(1)))
            #expect(try reloaded.state().currentInnings?.runs == 6)
        }
    }

    @Test func aRejectedEditSaysWhyAndSavesNothing() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            var match = try TestMatch.started()
            for _ in 0..<6 { try match.record(.ball(.dot)) }
            try match.record(.newBowler("a2"))
            store.save(match)
            let env = try sb.environment(scoring: store)
            let message = env.applyCorrection(.ball(target: 3, ball: .wide()), to: match.id)
            #expect(message?.contains("how many balls were bowled in over 1") == true)
            #expect(store.match(match.id)?.events == match.events)
        }
    }

    @Test func onlyTheOwnerOrScorersCanEdit() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            let auth = sb.auth()
            try auth.createAccount(Account(id: "acc_viewer", displayName: "Viewer"), legacyProfileExists: false)
            var match = try TestMatch.started(scorers: ["acc_scorer"])
            try match.record(.ball(.dot))
            store.save(match)
            let env = try sb.environment(scoring: store, auth: auth)
            #expect(!env.canEdit(match))
            #expect(env.applyCorrection(.ball(target: 2, ball: .four), to: match.id)?.contains("owner or scorers") == true)
            #expect(store.match(match.id)?.corrections.isEmpty == true)
            // The view-only user still sees the (empty) change log.
            #expect(store.match(match.id)?.changeLog().isEmpty == true)
        }
    }

    @Test func aSnapshotIsViewOnly() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            let match = try TestMatch.started()
            store.save(match)
            let env = try sb.environment(scoring: store)
            #expect(env.canEdit(match))
            env.matchAccess.set(.snapshot, for: match.id)
            #expect(!env.canEdit(match))
        }
    }

    @Test func theChangeLogNamesWhoMadeTheChange() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            let auth = sb.auth()
            try auth.createAccount(Account(id: "acc_sam", displayName: "Sam"), legacyProfileExists: false)
            var match = try TestMatch.started()
            try match.record(.ball(.dot))
            store.save(match)
            let env = try sb.environment(scoring: store, auth: auth)
            #expect(env.applyCorrection(.ball(target: 2, ball: .four), to: match.id) == nil)
            let entry = try #require(store.match(match.id)?.changeLog().first)
            #expect(entry.correction.byName == "Sam" && entry.correction.by == "acc_sam")
            #expect(entry.changes.first == ChangeLogEntry.Change(what: "Ball", from: "dot ball", to: "four"))
        }
    }

    @Test func theScoringPadPicksUpAnEditMadeElsewhere() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            let match = try TestMatch.started()
            store.save(match)
            let session = ScoringSession(match: match, store: store)
            session.ball(.runs(1))
            let env = try sb.environment(scoring: store)
            // Edited from the scorecard while the pad is open underneath.
            #expect(env.applyCorrection(.ball(target: 2, ball: .four), to: match.id) == nil)
            session.ball(.dot)
            // The next ball didn't save over the edit.
            let saved = try #require(store.match(match.id))
            #expect(saved.corrections.count == 1 && saved.events.count == 5)
            #expect(try saved.state().currentInnings?.runs == 4)
            #expect(session.state.currentInnings?.runs == 4)
            #expect(session.undoRevertsEdit == false)
        }
    }

    @Test func undoOnThePadRevertsTheLastEdit() throws {
        try withSandbox { sb in
            let store = sb.scoringStore()
            var match = try TestMatch.started()
            try match.record(.ball(.runs(1)))
            store.save(match)
            let session = ScoringSession(match: match, store: store)
            let env = try sb.environment(scoring: store)
            #expect(env.applyCorrection(.ball(target: 2, ball: .four), to: match.id) == nil)
            session.reloadIfChanged()
            #expect(session.undoRevertsEdit)
            session.undo()
            #expect(session.state.currentInnings?.runs == 1 && store.match(match.id)?.corrections.isEmpty == true)
        }
    }

    @Test func previewsShowTheEffectBeforeSaving() throws {
        var match = try TestMatch.started()
        try match.record(.ball(.runs(1)))
        guard case let .ok(after) = CorrectionPreview.of(.ball(target: 2, ball: .four), on: match) else {
            Issue.record("expected ok"); return
        }
        #expect(CorrectionPreview.effects(from: match, to: after) == ["HOM 1-0 → 4-0"])
        guard case .unchanged = CorrectionPreview.of(.ball(target: 2, ball: .runs(1)), on: match) else {
            Issue.record("expected unchanged"); return
        }
        #expect(!CorrectionPreview.of(.ball(target: 0, ball: .dot), on: match).isOK)
        #expect(match.corrections.isEmpty, "a preview never changes the match")
    }

    @Test func rejectionMessagesUsePlayerNames() throws {
        try withSandbox { sb in
            let (session, _) = (ScoringSession(match: try TestMatch.started(), store: sb.scoringStore()), ())
            #expect(session.describe(.invalidCorrection(.consecutiveOvers("a1", over: 2)))
                    == "Player A1 would bowl two overs in a row (over 2). Change the other over first, or pick someone else.")
        }
    }
}
