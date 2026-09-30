import Foundation

/// A match is its config, squads and the ball-by-ball events. State is never stored: `state()`
/// replays the events, so scorecards, results and stats can never drift apart.
public struct Match: Codable, Sendable, Identifiable {
    public var id: String { config.id }
    public var config: MatchConfig
    public var teams: [ScoringTeam]
    public var players: [ScoringPlayer]
    public private(set) var events: [MatchEvent]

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
        for event in events { try reducer.apply(event) }
        self.events = events
    }

    /// Replays every event through the reducer. Throws only if the stored events are illegal
    /// (e.g. hand-edited or decoded JSON); events added with `record(_:)` always replay.
    public func state() throws -> MatchState {
        try reducer().snapshot()
    }

    /// Validates `event` against the current state, then appends it.
    public mutating func record(_ event: MatchEvent) throws {
        var reducer = try reducer()
        try reducer.apply(event)
        events.append(event)
    }

    /// Removes the last event (no-op if there are none).
    public mutating func undo() {
        if !events.isEmpty { events.removeLast() }
    }

    /// Swaps one event for another that replays identically (used for shot placements).
    mutating func replaceEvent(at index: Int, with event: MatchEvent) {
        events[index] = event
    }

    public func team(_ id: TeamID) -> ScoringTeam? { teams.first { $0.id == id } }
    public func player(_ id: PlayerID) -> ScoringPlayer? { players.first { $0.id == id } }
    /// The player's name, or the raw ID when the player is not in `players`.
    public func name(of id: PlayerID) -> String { player(id)?.name ?? id.rawValue }

    func reducer() throws -> Reducer {
        var reducer = Reducer(match: self)
        for event in events { try reducer.apply(event) }
        return reducer
    }
}
