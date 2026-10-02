import Foundation
import Testing
import CRContract
import CRScoring
@testable import CrickRoutes

/// "Why I got out", stage 1 (Cycle 1 #19): links between wickets and net clips, how they follow
/// corrections, counts with their sample size, and the player profile's Dismissals model.
@Suite("Why I got out: dismissal links")
struct DismissalLinksTests {
    /// Home bat; a2 keeps wicket. Events: 0 toss, 1 start, 2 dot, 3 h1 caught behind (shot to
    /// cover), 4 h3 in, 5 h3 bowled, 6 h4 in.
    static func match(id: String = "m_out", date: Date = Date(timeIntervalSince1970: 1_790_000_000)) throws -> Match {
        var m = try TestMatch.started(id: id, overs: 2, players: 5, date: date)
        if let i = m.players.firstIndex(where: { $0.id == "a2" }) { m.players[i].role = .wicketKeeper }
        try m.record(.ball(.dot))
        try m.record(.ball(BallEvent(wicket: Wicket(kind: .caught, batter: "h1", fielder: "a2"),
                                     shot: ShotPlacement(angleDeg: 58, distance: .inner))))
        try m.record(.newBatter("h3"))
        try m.record(.ball(.out(.bowled, "h3")))
        try m.record(.newBatter("h4"))
        return m
    }

    static let h1Out = DismissalKey(matchID: "m_out", eventIndex: 3)
    static let h3Out = DismissalKey(matchID: "m_out", eventIndex: 5)

    static func session(_ id: String, batter: String = "h1") -> SessionSummary {
        SessionSummary(id: id, title: "Nets · pace", date: Date(timeIntervalSince1970: 1_789_000_000), status: .completed,
                       deliveryCount: 6, captureProfile: .unknown, isSimulated: true, isDemo: false, batterID: batter)
    }

    // MARK: Store

    @Test func linksAreCreatedRemovedAndKeptOnThisPhone() {
        withSandbox { sb in
            let root = sb.root.appendingPathComponent("Dismissals", isDirectory: true)
            let store = DismissalLinkStore(root: root)
            let whole = NetClipRef(sessionID: "ses_a"), ball = NetClipRef(sessionID: "ses_a", deliveryID: "d3")
            store.setClips([whole, ball, whole], for: Self.h1Out, batter: "h1", kind: .caught)
            #expect(store.clips(for: Self.h1Out, batter: "h1") == [whole, ball], "duplicates dropped, order kept")
            #expect(store.clips(for: Self.h1Out, batter: "h5").isEmpty, "links belong to the batter they were made for")

            // Saved: a fresh store (the app relaunched) reads them back.
            let reloaded = DismissalLinkStore(root: root)
            #expect(reloaded.record(for: Self.h1Out, batter: "h1")?.clips == [whole, ball])
            #expect(reloaded.record(for: Self.h1Out, batter: "h1")?.kindWhenLinked == .caught)

            reloaded.remove(ball, from: Self.h1Out, batter: "h1")
            #expect(reloaded.clips(for: Self.h1Out, batter: "h1") == [whole])
            reloaded.remove(whole, from: Self.h1Out, batter: "h1")
            #expect(reloaded.records.isEmpty, "the last clip removed removes the record")
            #expect(DismissalLinkStore(root: root).records.isEmpty)

            store.setClips([whole], for: Self.h3Out, batter: "h3", kind: .bowled)
            store.setClips([], for: Self.h3Out, batter: "h3", kind: .bowled)
            #expect(store.record(for: Self.h3Out, batter: "h3") == nil, "saving nothing unlinks")
            store.setClips([whole], for: Self.h3Out, batter: "h3", kind: .bowled)
            store.removeAll()
            #expect(DismissalLinkStore(root: root).records.isEmpty)
        }
    }

    @Test func selectionKeepsLinksTheSheetCouldNotShow() {
        let kept = NetClipRef(sessionID: "ses_deleted"), a = NetClipRef(sessionID: "ses_a"), b = NetClipRef(sessionID: "ses_a", deliveryID: "d1")
        let c = NetClipRef(sessionID: "ses_b")
        // Linked: a, kept (video deleted, so not in the list). The user unticks a, ticks c then b.
        let merged = NetClipSelection.merged(current: [a, kept], shown: [a, b, c], selected: [b, c])
        #expect(merged == [kept, b, c])
    }

    // MARK: Dismissals from a match

    @Test func dismissalsComeFromTheScoredBalls() throws {
        let m = try Self.match()
        let all = Dismissals.all(in: m, state: try m.state())
        #expect(all.map(\.key) == [Self.h1Out, Self.h3Out])
        let h1 = try #require(all.first)
        #expect(h1.batter == "h1" && h1.howOut == .caughtBehind, "caught by the listed keeper")
        #expect(h1.bowler == "a1" && h1.bowlerName == "Player A1")
        #expect(h1.scorecardText == "c Player A2 b Player A1")
        #expect(h1.ballLabel == "0.2" && h1.innings == 0)
        #expect(h1.shotRegion == .cover)
        #expect(h1.score == "0 (2)")
        #expect(h1.matchTitle == "HOM v AWY" && !h1.isEdited && !h1.isExampleMatch)
        #expect(all[1].howOut == .bowled && all[1].shotRegion == nil)
    }

    @Test func retirementsAreNotDismissals() throws {
        var m = try TestMatch.started(id: "m_ret")
        try m.record(.ball(.out(.retiredOut, "h1")))
        #expect(Dismissals.all(in: m).isEmpty)
    }

    @Test func onlyTheBatterOwnerOrScorersCanLink() {
        #expect(Dismissals.canLink(batter: "h1", meLinkedPlayerID: "h1", canEditMatch: false), "the batter")
        #expect(Dismissals.canLink(batter: "h1", meLinkedPlayerID: nil, canEditMatch: true), "the owner or a scorer")
        #expect(!Dismissals.canLink(batter: "h1", meLinkedPlayerID: "h2", canEditMatch: false), "a viewer")
    }

    // MARK: Corrections

    @Test func aLinkFollowsAnEditThatChangesHowTheyWereOut() throws {
        var m = try Self.match()
        let record = DismissalLinkRecord(key: Self.h1Out, batterID: "h1", kindWhenLinked: .caught,
                                         clips: [NetClipRef(sessionID: "ses_a")], updatedAt: .now)
        try m.correct(.ball(target: 3, ball: .out(.lbw, "h1")))
        #expect(Dismissals.status(of: record, in: m) == .current)
        let model = PlayerDismissalsModel.build(player: "h1", matches: [m], links: [record], sessions: [Self.session("ses_a")])
        let row = try #require(model.rows.first)
        #expect(row.dismissal.howOut == .lbw && row.dismissal.isEdited)
        #expect(row.clips.map(\.ref.sessionID) == ["ses_a"] && row.linkedAs == .caught, "says it was caught when linked")
        #expect(model.removed.isEmpty)
    }

    @Test func anEditThatRemovesTheDismissalKeepsItsLinks() throws {
        var m = try Self.match()
        let store = DismissalLinkStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("dl-\(UUID().uuidString)"))
        defer { try? FileManager.default.removeItem(at: store.url.deletingLastPathComponent()) }
        store.setClips([NetClipRef(sessionID: "ses_a")], for: Self.h3Out, batter: "h3", kind: .bowled)
        try m.correct(.ball(target: 5, ball: .dot))

        let record = try #require(store.record(for: Self.h3Out, batter: "h3"))
        #expect(Dismissals.status(of: record, in: m) == .dismissalRemoved)
        let model = PlayerDismissalsModel.build(player: "h3", matches: [m], links: Array(store.records.values), sessions: [Self.session("ses_a", batter: "h3")])
        #expect(model.rows.isEmpty && model.total == 0)
        let removed = try #require(model.removed.first)
        #expect(removed.status == .dismissalRemoved && removed.clips.count == 1)
        #expect(removed.context == "HOM v AWY · ball 0.3")
        #expect(store.records.count == 1, "not silently deleted")

        // Undoing the correction brings the dismissal, and its clips, back.
        m.undo()
        let back = PlayerDismissalsModel.build(player: "h3", matches: [m], links: Array(store.records.values), sessions: [Self.session("ses_a", batter: "h3")])
        #expect(back.rows.first?.clips.count == 1 && back.removed.isEmpty)
    }

    @Test func anEditThatSaysSomeoneElseWasOutDoesNotMoveTheClips() throws {
        var m = try Self.match()
        let record = DismissalLinkRecord(key: Self.h1Out, batterID: "h1", kindWhenLinked: .caught,
                                         clips: [NetClipRef(sessionID: "ses_a")], updatedAt: .now)
        try m.correct(.swapPlayers("h1", "h5"))
        #expect(Dismissals.status(of: record, in: m) == .batterChanged("h5"))

        let h1 = PlayerDismissalsModel.build(player: "h1", matches: [m], links: [record], sessions: [Self.session("ses_a")])
        #expect(h1.rows.isEmpty && h1.removed.first?.status == .batterChanged("h5"))
        let h5 = PlayerDismissalsModel.build(player: "h5", matches: [m], links: [record], sessions: [Self.session("ses_a")])
        #expect(h5.rows.count == 1 && h5.rows[0].clips.isEmpty, "h1's net clips never show as h5's")
        #expect(h5.removed.isEmpty)
    }

    @Test func aDeletedMatchShowsItsLinksAsRemoved() {
        let record = DismissalLinkRecord(key: Self.h1Out, batterID: "h1", kindWhenLinked: .caught,
                                         clips: [NetClipRef(sessionID: "ses_a")], updatedAt: .now)
        #expect(Dismissals.status(of: record, in: nil) == .matchRemoved)
        let model = PlayerDismissalsModel.build(player: "h1", matches: [], links: [record], sessions: [])
        #expect(model.removed.first?.status == .matchRemoved && model.removed.first?.context == nil)
        #expect(model.removed.first?.clips.first?.session == nil, "the session is gone too: shown as Video deleted")
    }

    // MARK: Counts and the profile model

    @Test func countsAlwaysCarryTheirSampleSize() {
        func d(_ how: HowOut, _ i: Int) -> PlayerDismissal {
            PlayerDismissal(key: DismissalKey(matchID: "m", eventIndex: i), batter: "h1", wicket: Wicket(kind: .caught, batter: "h1"),
                            howOut: how, scorecardText: "", matchTitle: "", date: .now, ballLabel: "", innings: 0, isEdited: false, isExampleMatch: false)
        }
        let counts = DismissalCount.make([d(.bowled, 1), d(.caughtBehind, 2), d(.caughtBehind, 3), d(.lbw, 4), d(.caughtBehind, 5)])
        #expect(counts.map(\.text) == ["Caught behind: 3 of 5 dismissals", "Bowled: 1 of 5 dismissals", "LBW: 1 of 5 dismissals"])
        #expect(DismissalCount.make([d(.runOut, 1)]).first?.text == "Run out: 1 of 1 dismissal")
        #expect(DismissalCount.make([]).isEmpty)
        for c in counts { #expect(!c.text.lowercased().contains("because") && !c.text.lowercased().contains("always")) }
    }

    @Test func profileModelListsDismissalsNewestFirstWithTheirClips() throws {
        let older = try Self.match(id: "m_old", date: Date(timeIntervalSince1970: 1_780_000_000))
        let newer = try Self.match(id: "m_out")
        let links = [
            DismissalLinkRecord(key: Self.h1Out, batterID: "h1", kindWhenLinked: .caught,
                                clips: [NetClipRef(sessionID: "ses_a", deliveryID: "d2"), NetClipRef(sessionID: "ses_gone")], updatedAt: .now),
            DismissalLinkRecord(key: Self.h3Out, batterID: "h3", kindWhenLinked: .bowled, clips: [NetClipRef(sessionID: "ses_b")], updatedAt: .now),
        ]
        let model = PlayerDismissalsModel.build(player: "h1", matches: [older, newer], links: links, sessions: [Self.session("ses_a")])
        #expect(model.rows.map(\.dismissal.matchID) == ["m_out", "m_old"])
        #expect(model.total == 2 && model.linkedCount == 1)
        #expect(model.linkedText == "Net clips linked to 1 of 2 dismissals")
        #expect(model.counts.map(\.text) == ["Caught behind: 2 of 2 dismissals"])
        let clips = model.rows[0].clips
        #expect(clips.map(\.ref.deliveryID) == ["d2", nil])
        #expect(clips[0].session?.id == "ses_a" && clips[1].session == nil, "a deleted video is kept as a placeholder")
        #expect(model.rows[1].clips.isEmpty && model.removed.isEmpty)

        let empty = PlayerDismissalsModel.build(player: "h2", matches: [newer], links: links, sessions: [])
        #expect(empty.total == 0 && empty.counts.isEmpty && empty.removed.isEmpty, "not out: No dismissals yet")
    }

    @Test func exampleMatchesHaveDismissalsToLinkTo() {
        let content = ExampleData.make(now: Date(timeIntervalSince1970: 1_790_000_000))
        let model = PlayerDismissalsModel.build(player: "example_rangers_1", matches: content.matches, links: [], sessions: [])
        // The UI test links a clip to one of Arjun's example dismissals.
        #expect(model.total > 0)
        #expect(model.rows.allSatisfy { $0.dismissal.isExampleMatch })
    }
}
