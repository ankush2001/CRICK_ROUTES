import Foundation

/// A match is its config, squads and the ball-by-ball events. State is never stored: `state()`
/// replays the events, so scorecards, results and stats can never drift apart.
///
/// Events are only ever appended (or the last one undone). Mistakes found later are fixed with
/// a `.correction` event that references what it changes (see `Correction`); replay applies it.
public struct Match: Codable, Sendable, Identifiable {
    public var id: String { config.id }
    public var config: MatchConfig
    /// The squads as the match was set up. `currentTeams` has player swaps applied.
    public var teams: [ScoringTeam]
    public var players: [ScoringPlayer]
    public internal(set) var events: [MatchEvent]

    public init(config: MatchConfig, teams: [ScoringTeam], players: [ScoringPlayer]) {
        self.config = config
        self.teams = teams
        self.players = players
        self.events = []
    }

    /// Records `events` one by one, so an illegal sequence throws at the first bad event.
    public init(config: MatchConfig, teams: [ScoringTeam], players: [ScoringPlayer], recording events: [MatchEvent]) throws {
        self.init(config: config, teams: teams, players: players)
        var reducer = Reducer(match: self)
        for event in events {
            if case let .correction(correction) = event {
                try validate(correction)
                self.events.append(event)
                reducer = try self.reducer()
            } else {
                try reducer.apply(event)
                self.events.append(event)
            }
        }
    }

    /// The first `count` events only, unchecked (for the change log's before/after replays).
    init(_ match: Match, prefix count: Int) {
        self = match
        events = Array(match.events.prefix(count))
    }

    /// Replays every event through the reducer. Throws only if the stored events are illegal
    /// (e.g. hand-edited or decoded JSON); events added with `record(_:)` always replay.
    public func state() throws -> MatchState {
        try reducer().snapshot()
    }

    /// Validates `event` against the current state, then appends it. A `.correction` is
    /// validated by replaying the whole match with it applied; if it doesn't fit, this throws
    /// `ScoringError.invalidCorrection` and nothing changes.
    public mutating func record(_ event: MatchEvent) throws {
        if case let .correction(correction) = event {
            try validate(correction)
        } else {
            var reducer = try reducer()
            try reducer.apply(event)
        }
        events.append(event)
    }

    /// Removes the last event (no-op if there are none). If that was a correction, the change
    /// is reverted.
    public mutating func undo() {
        if !events.isEmpty { events.removeLast() }
    }

    /// Swaps one event for another that replays identically (used for shot placements).
    mutating func replaceEvent(at index: Int, with event: MatchEvent) {
        events[index] = event
    }

    public func team(_ id: TeamID) -> ScoringTeam? { currentTeams.first { $0.id == id } }
    public func player(_ id: PlayerID) -> ScoringPlayer? { players.first { $0.id == id } }
    /// The player's name, or the raw ID when the player is not in `players`.
    public func name(of id: PlayerID) -> String { player(id)?.name ?? id.rawValue }

    /// The squads with every player-swap correction applied (the teams as they really played).
    public var currentTeams: [ScoringTeam] {
        var out = teams
        for case let .correction(c) in events {
            guard case let .swapPlayers(a, b) = c.edit else { continue }
            for i in out.indices { out[i].playerIDs = out[i].playerIDs.map { $0 == a ? b : $0 == b ? a : $0 } }
        }
        return out
    }

    /// The events with every correction applied, as a plan for the reducer.
    func plan() throws -> ReplayPlan {
        try ReplayPlan(events: events, teams: teams)
    }

    func reducer() throws -> Reducer {
        let plan = try plan()
        var reducer = Reducer(config: config, plan: plan)
        for step in plan.steps { try reducer.apply(step) }
        return reducer
    }
}
