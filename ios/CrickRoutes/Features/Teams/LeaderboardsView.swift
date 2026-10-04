import SwiftUI
import CRScoring
import CRDesign

/// Five boards straight from `CareerStats.leaderboard`, each stating who qualifies.
struct LeaderboardsView: View {
    @Environment(AppEnvironment.self) private var env
    /// nil = every player.
    @State private var team: TeamID?
    /// Standard cricket only unless the user picks otherwise (Cycle 2 #6).
    @State private var filter: StatsFormatFilter = .default

    struct Board: Identifiable {
        let metric: LeaderboardMetric
        let title: String
        let rule: String
        var id: LeaderboardMetric { metric }
    }

    static let boards: [Board] = [
        Board(metric: .runs, title: "Most runs", rule: "Everyone who has batted"),
        Board(metric: .wickets, title: "Most wickets", rule: "Everyone who has bowled"),
        Board(metric: .battingAverage, title: "Best batting average",
              rule: "Min. \(CareerStats.minimumInnings) innings, at least one dismissal"),
        Board(metric: .strikeRate, title: "Best strike rate", rule: "Min. \(CareerStats.minimumInnings) innings"),
        Board(metric: .economy, title: "Best economy",
              rule: "Min. \(CareerStats.minimumLegalBalls) legal balls (\(CareerStats.minimumLegalBalls / 6) overs)"),
    ]

    var body: some View {
        let store = env.scoring
        let players = team.flatMap(store.team).map(store.players(in:)) ?? store.players
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            if store.teams.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: CRSpacing.xs) {
                        CRChip("All players", isOn: team == nil) { team = nil }
                        ForEach(store.teams) { t in
                            CRChip(t.shortName.ifEmpty(t.name), isOn: team == t.id) { team = t.id }
                                .accessibilityLabel(t.name)
                        }
                    }
                }
            }
            if StatsFormatPicker.isNeeded(store.matches) { StatsFormatPicker(filter: $filter) }
            if store.matches.isEmpty {
                Text("Leaderboards fill up as you score matches.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            }
            ForEach(Self.boards) { board in
                BoardCard(board: board, rows: store.leaderboard(board.metric, players: players, limit: 5, filter: filter),
                          players: players, filter: filter)
                    .id(board.metric.rawValue)
            }
            Text("Stats count every saved match, for whichever side the player was in.")
                .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
        }
    }
}

private struct BoardCard: View {
    let board: LeaderboardsView.Board
    let rows: [(PlayerID, Double)]
    let players: [ScoringPlayer]
    var filter: StatsFormatFilter = .default
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(board.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Label(board.rule, systemImage: "info.circle")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            if rows.isEmpty {
                Text("No one qualifies yet.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textTertiary)
                    .padding(.vertical, CRSpacing.xs)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.0) { rank, row in
                        if rank > 0 { Divider().overlay(CRColor.surfaceStroke) }
                        NavigationLink(value: TeamsRoute.player(row.0)) {
                            line(rank: rank, id: row.0, value: row.1)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .crCard()
    }

    private func line(rank: Int, id: PlayerID, value: Double) -> some View {
        let player = players.first { $0.id == id }
        return HStack(spacing: CRSpacing.s) {
            Text("\(rank + 1)")
                .crNumberFont(15, weight: .bold)
                .foregroundStyle(rank == 0 ? CRColor.textPrimary : CRColor.textSecondary)
                .frame(minWidth: 22)
                .accessibilityLabel("Rank \(rank + 1)")
            CRAdaptiveStack(spacing: CRSpacing.xxs) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(player?.name ?? id.rawValue).font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.textPrimary)
                        .lineLimit(2)
                    Text(sample(id)).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
                Spacer(minLength: 0)
                Text(format(value))
                    .crNumberFont(rank == 0 ? 24 : 18, weight: .bold)
                    .foregroundStyle(CRColor.textPrimary)
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens their profile")
    }

    private func format(_ v: Double) -> String {
        switch board.metric {
        case .runs, .wickets: "\(Int(v))"
        case .battingAverage: StatText.average(v)
        case .strikeRate: StatText.strikeRate(v)
        case .economy: StatText.economy(v)
        }
    }

    /// The sample behind the number, so a small one is visible.
    private func sample(_ id: PlayerID) -> String {
        let teams = env.scoring.teams(containing: id).map(\.shortName).joined(separator: ", ")
        let detail: String
        switch board.metric {
        case .runs, .battingAverage:
            let b = env.scoring.batting(id, filter: filter)
            detail = StatText.plural(b.innings, "inns", "inns") + (board.metric == .battingAverage ? " · \(StatText.plural(b.dismissals, "out", "outs"))" : "")
        case .strikeRate:
            let b = env.scoring.batting(id, filter: filter)
            detail = "\(b.runs) off \(StatText.plural(b.balls, "ball"))"
        case .wickets, .economy:
            let b = env.scoring.bowling(id, filter: filter)
            detail = "\(StatText.overs(b)) overs · \(StatText.plural(b.innings, "inns", "inns"))"
        }
        return teams.isEmpty ? detail : "\(teams) · \(detail)"
    }
}
