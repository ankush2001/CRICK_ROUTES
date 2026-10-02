#if DEBUG
import Foundation
import CRScoring

/// Debug-only launch flags for deterministic screenshots of the Teams tab, e.g.
/// `-tab teams -seedExampleTeams -openPlayer 3`
///
/// - `-seedExampleTeams`: loads the example teams, players and matches (replacing earlier copies).
/// - `-clearExampleTeams`: removes all example data (runs before seeding).
/// - `-teamsSegment teams|players|leaderboards`: selects a segment.
/// - `-openPlayer <index>`: opens the profile of the player at that index in the roster.
/// - `-openTeam <index>`: opens the team at that index.
/// - `-openTeamEditor [index]`: opens the editor for a new team, or the team at that index.
/// - `-openPlayerEditor [index]`: opens the editor for a new player, or the player at that index.
/// - `-scrollTo <id>`: scrolls to a section: `trend|bowling|technique|dismissals|matches` on a profile, a leaderboard
///   metric (`battingAverage`, `economy`, …) on the home screen.
enum TeamsDebug {
    struct Launch {
        var segment: TeamsHomeScreen.Segment?
        var path: [TeamsRoute] = []
        var sheet: TeamsSheet?
    }

    private static var didRun = false

    static var scrollTarget: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-scrollTo"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static func prepare(store: ScoringStore) -> Launch? {
        guard !didRun else { return nil }
        didRun = true
        let args = ProcessInfo.processInfo.arguments
        func flag(_ name: String) -> Bool { args.contains(name) }
        func value(_ name: String) -> String? {
            guard let i = args.firstIndex(of: name), i + 1 < args.count, !args[i + 1].hasPrefix("-") else { return nil }
            return args[i + 1]
        }
        func index(_ name: String) -> Int? { value(name).flatMap(Int.init) }

        if flag("-clearExampleTeams") { store.removeExampleData() }
        if flag("-seedExampleTeams") { store.loadExampleData() }

        var launch = Launch()
        launch.segment = value("-teamsSegment").flatMap { raw in
            TeamsHomeScreen.Segment.allCases.first { $0.rawValue.lowercased() == raw.lowercased() }
        }
        if let i = index("-openTeam"), store.teams.indices.contains(i) {
            launch.path.append(.team(store.teams[i].id))
        }
        if let i = index("-openPlayer"), store.players.indices.contains(i) {
            launch.path.append(.player(store.players[i].id))
        }
        if flag("-openTeamEditor") {
            launch.sheet = index("-openTeamEditor").flatMap { store.teams.indices.contains($0) ? .editTeam(store.teams[$0].id) : nil } ?? .newTeam
        }
        if flag("-openPlayerEditor") {
            launch.sheet = index("-openPlayerEditor").flatMap { store.players.indices.contains($0) ? .editPlayer(store.players[$0].id) : nil } ?? .newPlayer
        }
        return launch
    }
}
#endif
