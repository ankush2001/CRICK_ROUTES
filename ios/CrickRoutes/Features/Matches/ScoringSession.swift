import Foundation
import Observation
import CRScoring

/// The live scoring model behind `ScoringScreen`. Every change goes through `Match.record` /
/// `Match.undo`, the state is re-derived from the events, and the match is saved after every
/// event so it survives the app closing mid-over. No cricket rules live here.
@MainActor
@Observable
final class ScoringSession {
    private(set) var match: Match
    private(set) var state: MatchState
    /// Set when the stored events don't replay (should never happen for app-recorded matches).
    private(set) var replayError: String?
    /// A kind, human message for the last rejected event. Cleared by the view after a moment.
    var message: String?
    /// The last recorded delivery, for haptics and the boundary / wicket flash.
    private(set) var moment: Moment?

    @ObservationIgnored private let store: ScoringStore
    /// The store revision this session's copy matches (`ScoringStore.revision(of:)`), so a ball
    /// only re-reads the store when someone else saved the match. -1 = compare on first use.
    @ObservationIgnored private var seenRevision = -1

    struct Moment: Equatable {
        enum Kind: Equatable { case dot, runs, four, six, wicket, extra, other }
        let id: Int
        let kind: Kind
        var isBig: Bool { kind == .four || kind == .six || kind == .wicket }
    }

    init(match: Match, store: ScoringStore) {
        self.match = match
        self.store = store
        do {
            state = try match.state()
        } catch {
            state = MatchState()
            replayError = "This match's ball-by-ball record couldn't be read. Go back rather than scoring here, so the saved record isn't overwritten."
        }
    }

    // MARK: Recording

    /// Records `event`; on a `ScoringError` shows a kind message and returns `false`.
    @discardableResult
    func record(_ event: MatchEvent) -> Bool {
        var rejection: String?
        let saved = commit { m in
            do {
                try m.record(event)
                return true
            } catch let error as ScoringError {
                rejection = describe(error)
            } catch {
                rejection = "That couldn't be recorded."
            }
            return false
        }
        if let rejection { message = rejection }
        guard saved else { return false }
        if case let .ball(ball) = event { moment = Moment(id: match.events.count, kind: Self.kind(of: ball)) }
        return true
    }

    func ball(_ ball: BallEvent) { record(.ball(ball)) }

    /// House rules (Cycle 2 #6): the walls and roof this match has a rule for (the pad's quick keys).
    var wallRules: [(zone: WallZone, rule: WallRule)] { match.config.houseRules?.walls ?? [] }

    /// Records a wall or roof hit by the striker: the match's fixed runs, or out caught (not out
    /// on a free hit). The engine decides; this only builds the ball.
    @discardableResult
    func hitWall(_ zone: WallZone) -> Bool {
        guard let striker = state.striker,
              let ball = match.config.wallBall(zone, striker: striker, freeHit: state.isFreeHit) else { return false }
        return record(.ball(ball))
    }

    /// Adds (or clears) where the ball at `eventIndex` went. Never changes the score.
    func setShot(_ shot: ShotPlacement?, forEventAt eventIndex: Int) {
        commit { $0.setShot(shot, forEventAt: eventIndex) }
    }

    /// Picks up changes saved elsewhere while this screen was away (an edit from the scorecard
    /// or the ball-by-ball list), so the next ball never saves over them. Cheap when nothing
    /// changed: it compares the store's revision, not the events.
    func reloadIfChanged() {
        let revision = store.revision(of: match.id)
        guard revision != seenRevision else { return }
        seenRevision = revision
        guard let stored = store.match(match.id), stored.events != match.events || stored.players != match.players else { return }
        match = stored
        refresh()
    }

    /// Applies `change` to the latest stored match and saves it only if nobody else saved the
    /// match in between (the scorecard's edit sheet, an import). If someone did, it starts again
    /// from their version, so neither write is lost. Returns whether a change was saved.
    @discardableResult
    private func commit(_ change: (inout Match) -> Bool) -> Bool {
        for _ in 0..<3 {
            reloadIfChanged()
            var next = match
            guard change(&next) else { return false }
            if let revision = store.save(next, ifRevision: seenRevision) {
                match = next
                seenRevision = revision
                refresh()
                return true
            }
        }
        message = "This match was just changed somewhere else. Check the score, then try again."
        return false
    }

    /// Whether Undo would revert an edit rather than remove a ball.
    var undoRevertsEdit: Bool {
        if case .correction? = match.events.last { return true }
        return false
    }

    /// Undo stops at the match setup (toss and the first innings' openers).
    var canUndo: Bool { match.events.count > setupEventCount }

    func undo() {
        let undone = commit { m in
            guard m.events.count > Self.setupEventCount(m) else { return false }
            m.undo()
            return true
        }
        if undone { moment = Moment(id: -match.events.count - 1, kind: .other) }
    }

    private var setupEventCount: Int { Self.setupEventCount(match) }

    private static func setupEventCount(_ match: Match) -> Int {
        guard let i = match.events.firstIndex(where: { if case .startInnings = $0 { true } else { false } }) else { return 0 }
        return i + 1
    }

    private func refresh() {
        do {
            state = try match.state()
            replayError = nil
        } catch {
            replayError = "This match's ball-by-ball record couldn't be read. Go back rather than scoring here, so the saved record isn't overwritten."
        }
    }

    private static func kind(of ball: BallEvent) -> Moment.Kind {
        if ball.wicket != nil { return .wicket }
        if ball.isBoundary { return ball.batRuns == 6 ? .six : .four }
        if ball.extra != nil { return .extra }
        return ball.batRuns == 0 ? .dot : .runs
    }

    // MARK: Lookups

    var innings: InningsState? { state.currentInnings }
    /// At the crease now.
    func isBatting(_ id: PlayerID) -> Bool { id == state.striker || id == state.nonStriker }
    func name(_ id: PlayerID?) -> String { id.map(match.name(of:)) ?? "—" }
    func team(_ id: TeamID?) -> ScoringTeam? { id.flatMap(match.team) }
    func teamName(_ id: TeamID?) -> String { team(id)?.name ?? id?.rawValue ?? "—" }
    func squad(_ id: TeamID?) -> [PlayerID] { team(id)?.playerIDs ?? [] }

    /// The side batting next when `prompt == .openers` (the side that bowled first), or first
    /// if no innings has started yet.
    var nextBattingTeam: TeamID {
        if let first = state.innings.first { return first.bowlingTeam }
        for event in match.events {
            if case let .toss(winner, decision) = event {
                return decision == .bat ? winner : other(winner)
            }
        }
        return match.config.teamA
    }

    func other(_ team: TeamID) -> TeamID { team == match.config.teamA ? match.config.teamB : match.config.teamA }

    /// Why a bowling-side player can't bowl right now, or `nil` if they can. Eligibility itself
    /// comes from the engine (`eligibleBowlers`); this only picks a caption.
    func bowlerBlockReason(_ player: PlayerID) -> String? {
        if state.eligibleBowlers.contains(player) { return nil }
        if player == state.bowler { return "Bowling now" }
        if let lastOver = innings?.overs.last(where: \.isComplete), lastOver.bowler == player { return "Bowled last over" }
        if let limit = match.config.maxOversPerBowler, let line = innings?.bowler(player),
           line.legalBalls >= limit * match.config.ballsPerOver {
            return "All \(limit) \(limit == 1 ? "over" : "overs") bowled"
        }
        return "Can't bowl this over"
    }

    // MARK: Messages

    func describe(_ error: ScoringError) -> String {
        switch error {
        case .notExpected: "That can't be recorded right now. Finish the current step first."
        case let .unknownPlayer(p): "\(name(p)) isn't in this match's squad."
        case let .playerAlreadyOut(p): "\(name(p)) is already out."
        case let .bowlerCannotBowlConsecutiveOvers(p): "\(name(p)) bowled the last over. Pick someone else."
        case let .bowlerOverLimit(p): match.config.overLimitMessage(bowler: name(p))
        case let .invalidBall(reason): reason.hasSuffix(".") ? reason : reason + "."
        case .matchOver: "The match is over. Undo to change the last ball, or edit any ball from the scorecard."
        case let .invalidCorrection(reason): reason.message(names: { self.name($0) })
        }
    }
}
