import SwiftUI
import Charts
import CRScoring
import CRDesign

/// The player's page: who they are, career batting and bowling (from `CareerStats`), recent
/// form, a runs trend, and match-by-match lines that open the scorecard.
struct PlayerProfileScreen: View {
    let playerID: PlayerID
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false

    var body: some View {
        Group {
            if let player = env.scoring.player(playerID) {
                content(player)
            } else {
                ContentUnavailableView("Player removed", systemImage: "person.slash",
                                       description: Text("Scorecards of their past matches still show their runs and wickets."))
            }
        }
        .background(CRColor.background)
        .navigationTitle(env.scoring.player(playerID)?.name ?? "Player")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $editing) {
            PlayerEditorScreen(playerID: playerID, store: env.scoring, onDelete: { dismiss() })
        }
    }

    private func content(_ player: ScoringPlayer) -> some View {
        let matches = env.scoring.matches
        let batting = CareerStats.batting(player.id, in: matches)
        let bowling = CareerStats.bowling(player.id, in: matches)
        let lines = PlayerMatchLine.lines(for: player.id, in: matches)
        let innings = lines.filter { $0.batting != nil }
        return ScrollViewReader { proxy in ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                header(player)
                BattingBlock(c: batting)
                if innings.count > 0 { FormStrip(innings: Array(innings.suffix(5).reversed())) }
                if innings.count >= 3 { RunsTrend(innings: innings, average: batting.average).id("trend") }
                BowlingBlock(c: bowling, role: player.role, style: player.bowlingStyle).id("bowling")
                TechniqueCard()
                if !lines.isEmpty { matchesList(Array(lines.reversed())).id("matches") }
            }
            .padding(CRSpacing.m)
        }
        .task {
            #if DEBUG
            if let target = TeamsDebug.scrollTarget {
                try? await Task.sleep(for: .milliseconds(400))
                proxy.scrollTo(target, anchor: .top)
            }
            #endif
        }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { editing = true }.tint(CRColor.textPrimary)
            }
        }
    }

    private func header(_ player: ScoringPlayer) -> some View {
        let teams = env.scoring.teams(containing: player.id)
        return HStack(alignment: .center, spacing: CRSpacing.m) {
            PlayerAvatar(player: player, color: env.scoring.color(for: player.id), size: 64)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: CRSpacing.xs) {
                    Text(player.name).font(CRFont.title).foregroundStyle(CRColor.textPrimary)
                        .lineLimit(2).minimumScaleFactor(0.8)
                    if ExampleData.isExample(player.id) { ExampleTag() }
                }
                Text(player.detailLine).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                if teams.isEmpty {
                    Text("Not in a team").font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                } else {
                    HStack(spacing: CRSpacing.xs) {
                        ForEach(teams) { team in
                            NavigationLink(value: TeamsRoute.team(team.id)) { TeamShortBadge(team: team) }
                                .buttonStyle(.plain)
                                .accessibilityLabel(team.name)
                        }
                    }
                }
            }
        }
        .padding(.bottom, CRSpacing.xs)
    }

    private func matchesList(_ lines: [PlayerMatchLine]) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRSectionHeader("Matches", trailing: StatText.plural(lines.count, "match", "matches"))
            ForEach(lines) { line in
                NavigationLink(value: TeamsRoute.scorecard(line.matchID)) { MatchLineRow(line: line) }
                    .buttonStyle(.plain)
            }
        }
        .padding(.top, CRSpacing.xs)
    }
}

// MARK: - Blocks

private struct BattingBlock: View {
    let c: BattingCareer

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            BlockHeader(title: "Batting", sample: c.innings == 0 ? "No innings yet"
                        : "\(StatText.plural(c.matches, "match", "matches")) · \(StatText.plural(c.innings, "innings", "innings"))")
            if c.innings == 0 {
                Text(c.matches == 0 ? "Stats appear after their first scored match." : "Hasn't batted yet in \(StatText.plural(c.matches, "match", "matches")).")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            } else {
                HStack(alignment: .top) {
                    CRStat("\(c.runs)", label: "Runs", size: 34)
                    Spacer()
                    CRStat(StatText.average(c.average), label: c.average == nil ? "Avg · no dismissals" : "Average", size: 34)
                    Spacer()
                    CRStat(StatText.strikeRate(c.strikeRate), label: "Strike rate", size: 34)
                }
                Divider().overlay(CRColor.surfaceStroke)
                Grid(alignment: .leading, horizontalSpacing: CRSpacing.s, verticalSpacing: CRSpacing.s) {
                    GridRow {
                        StatCell(value: "\(c.matches)", label: "Matches")
                        StatCell(value: "\(c.innings)", label: "Innings")
                        StatCell(value: "\(c.notOuts)", label: "Not outs")
                        StatCell(value: StatText.highest(c), label: "Highest")
                    }
                    GridRow {
                        StatCell(value: "\(c.fifties)/\(c.hundreds)", label: "50s/100s")
                        StatCell(value: "\(c.fours)/\(c.sixes)", label: "4s/6s")
                        StatCell(value: "\(c.ducks)", label: "Ducks")
                        StatCell(value: "\(c.balls)", label: "Balls")
                    }
                }
            }
        }
        .crCard()
    }
}

private struct BowlingBlock: View {
    let c: BowlingCareer
    let role: PlayerRole?
    let style: BowlingStyle?

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            BlockHeader(title: "Bowling", sample: c.innings == 0 ? "Hasn't bowled"
                        : "\(StatText.plural(c.innings, "innings", "innings")) · \(StatText.plural(c.legalBalls, "ball"))")
            if c.innings == 0 {
                Text(style == BowlingStyle.none ? "Doesn't bowl." : "Bowling stats appear after their first over.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            } else {
                HStack(alignment: .top) {
                    CRStat("\(c.wickets)", label: "Wickets", size: 34)
                    Spacer()
                    CRStat(StatText.economy(c.economy), label: "Economy", size: 34)
                    Spacer()
                    CRStat(StatText.average(c.average), label: c.average == nil ? "Avg · no wickets" : "Average", size: 34)
                }
                Divider().overlay(CRColor.surfaceStroke)
                Grid(alignment: .leading, horizontalSpacing: CRSpacing.s, verticalSpacing: CRSpacing.s) {
                    GridRow {
                        StatCell(value: "\(c.innings)", label: "Innings")
                        StatCell(value: StatText.overs(c), label: "Overs")
                        StatCell(value: StatText.best(c), label: "Best")
                        StatCell(value: StatText.bowlingStrikeRate(c.strikeRate), label: "Strike rate")
                    }
                    GridRow {
                        StatCell(value: "\(c.runsConceded)", label: "Runs")
                        StatCell(value: "\(c.maidens)", label: "Maidens")
                        StatCell(value: "\(c.fiveWicketHauls)", label: "5W")
                        Color.clear.frame(height: 1)
                    }
                }
            }
        }
        .crCard()
    }
}

private struct BlockHeader: View {
    let title: String
    let sample: String
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(CRFont.title2).foregroundStyle(CRColor.textPrimary).accessibilityAddTraits(.isHeader)
            Spacer()
            Text(sample).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
        }
    }
}

/// Last five innings, newest first.
private struct FormStrip: View {
    let innings: [PlayerMatchLine]

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("Recent form").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Spacer()
                Text("Last \(StatText.plural(innings.count, "innings", "innings")) · newest first").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            HStack(spacing: CRSpacing.xs) {
                ForEach(innings) { line in
                    if let b = line.batting { chip(b, line) }
                }
                ForEach(0..<max(0, 5 - innings.count), id: \.self) { _ in
                    RoundedRectangle(cornerRadius: CRRadius.chip, style: .continuous)
                        .stroke(CRColor.surfaceStroke, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .accessibilityHidden(true)
                }
            }
        }
        .crCard()
    }

    private func chip(_ b: BatterLine, _ line: PlayerMatchLine) -> some View {
        let duck = b.isOut && b.runs == 0
        let big = b.runs >= 50
        return VStack(spacing: 2) {
            Text("\(b.runs)\(b.isOut ? "" : "*")")
                .font(CRFont.number(22, weight: .bold))
                .foregroundStyle(duck ? CRColor.Contact.beaten : CRColor.textPrimary)
            Text(duck ? "duck" : "(\(b.balls))")
                .font(CRFont.caption)
                .foregroundStyle(duck ? CRColor.Contact.beaten : CRColor.textSecondary)
            Text(line.opponent.map { "v \($0)" } ?? line.date.formatted(.dateTime.day().month()))
                .font(CRFont.micro).foregroundStyle(CRColor.textTertiary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .padding(.vertical, 6)
        .background(big ? CRColor.Contact.middled.opacity(0.16) : CRColor.backgroundRaised,
                    in: RoundedRectangle(cornerRadius: CRRadius.chip, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CRRadius.chip, style: .continuous)
            .stroke(big ? CRColor.Contact.middled.opacity(0.6) : CRColor.surfaceStroke, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(b.runs) \(b.isOut ? "" : "not out ")off \(b.balls) balls\(line.opponent.map { ", against \($0)" } ?? "")\(duck ? ", duck" : "")")
    }
}

/// Runs per innings, oldest to newest, with the career average as a reference line.
private struct RunsTrend: View {
    let innings: [PlayerMatchLine]
    let average: Double?

    private struct Point: Identifiable {
        let id: String
        let index: Int
        let runs: Int
        let notOut: Bool
    }

    var body: some View {
        let points = innings.enumerated().compactMap { i, line in
            line.batting.map { Point(id: line.id, index: i + 1, runs: $0.runs, notOut: !$0.isOut) }
        }
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("Runs per match").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Spacer()
                Text("\(StatText.plural(points.count, "innings", "innings")) · oldest → newest").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            if let average {
                HStack(spacing: 6) {
                    Rectangle().fill(CRColor.warning).frame(width: 16, height: 2).accessibilityHidden(true)
                    Text("Career average \(StatText.average(average))").font(CRFont.caption).foregroundStyle(CRColor.warning)
                }
            }
            Chart {
                if let average {
                    RuleMark(y: .value("Average", average))
                        .foregroundStyle(CRColor.warning)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
                ForEach(points) { p in
                    BarMark(x: .value("Innings", "\(p.index)"), y: .value("Runs", p.runs), width: .ratio(0.55))
                        .foregroundStyle(CRColor.textPrimary.opacity(0.75))
                        .cornerRadius(4)
                        .annotation(position: .top, spacing: 3) {
                            Text("\(p.runs)\(p.notOut ? "*" : "")")
                                .font(CRFont.micro).foregroundStyle(CRColor.textPrimary)
                                .padding(.horizontal, 4).padding(.vertical, 1)
                                .background(CRColor.surface, in: RoundedRectangle(cornerRadius: 4))
                        }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine().foregroundStyle(CRColor.surfaceStroke)
                    AxisValueLabel().font(CRFont.micro).foregroundStyle(CRColor.textTertiary)
                }
            }
            .chartXAxis {
                AxisMarks { _ in AxisValueLabel().font(CRFont.micro).foregroundStyle(CRColor.textTertiary) }
            }
            .frame(height: 170)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Runs per innings, oldest first: " + points.map { "\($0.runs)\($0.notOut ? " not out" : "")" }.joined(separator: ", "))
        }
        .crCard()
    }
}

/// Placeholder for linking analysed video sessions to this player.
private struct TechniqueCard: View {
    var body: some View {
        HStack(alignment: .top, spacing: CRSpacing.s) {
            Image(systemName: "video.badge.waveform")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(CRColor.textSecondary)
                .frame(width: 44, height: 44)
                .background(CRColor.turf, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                CRMicroLabel("Coming soon")
                Text("Technique (video analysis)").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text("Linking analysed video sessions to players is coming. Their footwork, contact and scoring areas from the nets will sit right here, next to their match stats.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            }
        }
        .crCard()
        .accessibilityElement(children: .combine)
    }
}

private struct MatchLineRow: View {
    let line: PlayerMatchLine

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(line.title).font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.textPrimary).lineLimit(1)
                Spacer()
                Text(line.date.formatted(.dateTime.day().month())).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            HStack(spacing: CRSpacing.m) {
                if let b = line.batting {
                    Label("\(b.runs)\(b.isOut ? "" : "*") (\(b.balls))", systemImage: "figure.cricket")
                } else {
                    Label("Didn't bat", systemImage: "figure.cricket").foregroundStyle(CRColor.textTertiary)
                }
                if let w = line.bowling {
                    Label("\(w.wickets)/\(w.runsConceded) (\(w.oversText) ov)", systemImage: "cricket.ball")
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(CRColor.textTertiary)
            }
            .font(CRFont.number(14))
            .foregroundStyle(CRColor.textSecondary)
        }
        .crCard(padding: CRSpacing.s)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the scorecard")
    }
}
