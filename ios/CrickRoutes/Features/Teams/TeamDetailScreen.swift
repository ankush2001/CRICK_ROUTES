import SwiftUI
import CRScoring
import CRDesign

/// One team: record, squad in batting order, and its matches.
struct TeamDetailScreen: View {
    let teamID: TeamID
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false

    var body: some View {
        Group {
            if let team = env.scoring.team(teamID) {
                content(team)
            } else {
                ContentUnavailableView("Team removed", systemImage: "person.3",
                                       description: Text("Scorecards of its past matches are unchanged."))
            }
        }
        .background(CRColor.background)
        .navigationTitle(env.scoring.team(teamID)?.name ?? "Team")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $editing) {
            TeamEditorScreen(teamID: teamID, store: env.scoring, onDelete: { dismiss() })
        }
    }

    private func content(_ team: ScoringTeam) -> some View {
        let store = env.scoring
        let squad = store.players(in: team)
        let record = TeamRecord.of(team.id, in: store.matches)
        let matches = store.matchesByDate.filter { $0.config.teamA == team.id || $0.config.teamB == team.id }
        let runs = Dictionary(CareerStats.leaderboard(.runs, players: squad, matches: store.matches, limit: .max), uniquingKeysWith: { a, _ in a })
        let wickets = Dictionary(CareerStats.leaderboard(.wickets, players: squad, matches: store.matches, limit: .max), uniquingKeysWith: { a, _ in a })
        return ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                header(team, record: record)
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    CRSectionHeader("Batting order", trailing: StatText.plural(squad.count, "player"))
                    if squad.isEmpty {
                        Text("No players yet. Tap Edit to add them.")
                            .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    }
                    VStack(spacing: 0) {
                        ForEach(Array(squad.enumerated()), id: \.element.id) { i, player in
                            if i > 0 { Divider().overlay(CRColor.surfaceStroke).padding(.leading, 44) }
                            NavigationLink(value: TeamsRoute.player(player.id)) {
                                squadRow(i, player, runs: runs[player.id].map { Int($0) }, wickets: wickets[player.id].map { Int($0) })
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, CRSpacing.s)
                    .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1))
                }
                if !matches.isEmpty {
                    VStack(alignment: .leading, spacing: CRSpacing.xs) {
                        CRSectionHeader("Matches", trailing: StatText.plural(matches.count, "match", "matches"))
                        ForEach(matches) { match in
                            NavigationLink(value: TeamsRoute.scorecard(match.id)) { matchRow(match) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(CRSpacing.m)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { editing = true }.tint(CRColor.textPrimary)
            }
        }
    }

    private func header(_ team: ScoringTeam, record: TeamRecord) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            HStack(spacing: CRSpacing.s) {
                TeamShortBadge(team: team)
                if ExampleData.isExample(team.id) { ExampleTag() }
                Spacer()
            }
            Text(team.name).font(CRFont.title).foregroundStyle(CRColor.textPrimary)
            HStack(alignment: .top, spacing: CRSpacing.l) {
                CRStat("\(record.played)", label: "Played")
                CRStat("\(record.won)", label: "Won")
                CRStat("\(record.lost)", label: "Lost")
                if record.drawn > 0 { CRStat("\(record.drawn)", label: "Tied/NR") }
                Spacer()
            }
            let results = env.scoring.recentResults(for: team.id)
            if !results.isEmpty {
                HStack(spacing: CRSpacing.xs) {
                    ResultStrip(results: results)
                    Text("oldest → newest").font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                }
            }
        }
        .crCard()
        .overlay(alignment: .top) {
            UnevenRoundedRectangle(topLeadingRadius: CRRadius.card, topTrailingRadius: CRRadius.card, style: .continuous)
                .fill(Color(teamHex: team.colorHex))
                .frame(height: 5)
                .accessibilityHidden(true)
        }
    }

    private func squadRow(_ index: Int, _ player: ScoringPlayer, runs: Int?, wickets: Int?) -> some View {
        HStack(spacing: CRSpacing.s) {
            Text("\(index + 1)").font(CRFont.number(15, weight: .bold)).foregroundStyle(CRColor.textTertiary).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(player.name).font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.textPrimary).lineLimit(1)
                Text(player.detailLine).font(CRFont.caption).foregroundStyle(CRColor.textSecondary).lineLimit(1)
            }
            Spacer(minLength: CRSpacing.xs)
            VStack(alignment: .trailing, spacing: 1) {
                if let runs { Text("\(runs) runs").font(CRFont.number(13, weight: .semibold)).foregroundStyle(CRColor.textPrimary) }
                if let wickets { Text(StatText.plural(wickets, "wkt")).font(CRFont.number(13)).foregroundStyle(CRColor.textSecondary) }
            }
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(CRColor.textTertiary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func matchRow(_ match: Match) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(match.title).font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.textPrimary).lineLimit(1)
                Spacer()
                Text(match.config.date.formatted(.dateTime.day().month())).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            Text(match.headline).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
        }
        .crCard(padding: CRSpacing.s)
    }
}
