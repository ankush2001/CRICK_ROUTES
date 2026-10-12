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
    /// Which matches the career numbers count (Cycle 2 #6).
    @State private var statsFilter: StatsFormatFilter = .default
    /// Best-knock share card (Cycle 1 #14).
    @State private var sharingKnock: BestKnock?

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
            PlayerEditorScreen(playerID: playerID, store: env.scoring, contacts: env.contacts, accountID: env.currentAccountID, onDelete: { dismiss() })
        }
    }

    private func content(_ player: ScoringPlayer) -> some View {
        // Standard cricket only unless the user picks otherwise (Cycle 2 #6).
        let matches = statsFilter.apply(env.scoring.matches)
        let batting = env.scoring.batting(player.id, filter: statsFilter)
        let bowling = env.scoring.bowling(player.id, filter: statsFilter)
        let lines = PlayerMatchLine.lines(for: player.id, in: matches, state: env.scoring.state(of:))
        let innings = lines.filter { $0.batting != nil }
        return ScrollViewReader { proxy in ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                header(player)
                if StatsFormatPicker.isNeeded(env.scoring.matches) { StatsFormatPicker(filter: $statsFilter) }
                BattingBlock(c: batting)
                if innings.count > 0 { FormStrip(innings: Array(innings.suffix(5).reversed())) }
                if innings.count >= 3 { RunsTrend(innings: innings, average: batting.average).id("trend") }
                if batting.innings > 0 { careerWagonWheel(player, matches: matches).id("zones") }
                BowlingBlock(c: bowling, role: player.role, style: player.bowlingStyle).id("bowling")
                SpeedGunProfileRow(player: player, hasBowled: bowling.innings > 0)
                PlayerTechniqueSection(player: player).id("technique")
                DismissalsSection(player: player).id("dismissals")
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
            if let knock = BestKnock.best(for: player.id, in: matches, state: env.scoring.state(of:)) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sharingKnock = knock } label: { Label("Share best knock", systemImage: "square.and.arrow.up") }
                        .tint(CRColor.textPrimary)
                        .accessibilityIdentifier("profile.shareBestKnock")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { editing = true }.tint(CRColor.textPrimary)
            }
        }
        .sheet(item: $sharingKnock) { knock in
            ShareCardSheet(bestKnock: knock, player: player.id, matches: matches)
        }
    }

    /// Career scoring zones: every placed shot they faced, across all stored matches.
    private func careerWagonWheel(_ player: ScoringPlayer, matches: [Match]) -> some View {
        let perMatch = matches.map { $0.placedShots().filter { $0.batter == player.id } }
        return CareerWagonWheel(player: player, shots: perMatch.flatMap { $0 }, matchesWithShots: perMatch.filter { !$0.isEmpty }.count)
    }

    private func header(_ player: ScoringPlayer) -> some View {
        let teams = env.scoring.teams(containing: player.id)
        return CRAdaptiveStack(alignment: .center, spacing: CRSpacing.m) {
            PlayerAvatar(player: player, color: env.scoring.color(for: player.id), size: 64)
            VStack(alignment: .leading, spacing: 4) {
                CRAdaptiveStack(spacing: CRSpacing.xs) {
                    Text(player.name).font(CRFont.title).foregroundStyle(CRColor.textPrimary)
                        .lineLimit(2).minimumScaleFactor(0.8)
                    if ExampleData.isExample(player.id) { ExampleTag() }
                }
                Text(player.detailLine).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                if teams.isEmpty {
                    Text("Not in a team").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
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
        LazyVStack(alignment: .leading, spacing: CRSpacing.xs) {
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
                CRAdaptiveStack(alignment: .top) {
                    CRStat("\(c.runs)", label: "Runs", size: 34)
                        .accessibilityIdentifier("profile.batting.runs")
                    Spacer()
                    CRStat(StatText.average(c.average), label: c.average == nil ? "Avg · no dismissals" : "Average", size: 34)
                        .accessibilityIdentifier("profile.batting.average")
                    Spacer()
                    CRStat(StatText.strikeRate(c.strikeRate), label: "Strike rate", size: 34)
                        .accessibilityIdentifier("profile.batting.strikeRate")
                }
                Divider().overlay(CRColor.surfaceStroke)
                StatGrid(items: [
                    ("\(c.matches)", "Matches"),
                    ("\(c.innings)", "Innings"),
                    ("\(c.notOuts)", "Not outs"),
                    (StatText.highest(c), "Highest"),
                    ("\(c.fifties)/\(c.hundreds)", "50s/100s"),
                    ("\(c.fours)/\(c.sixes)", "4s/6s"),
                    ("\(c.ducks)", "Ducks"),
                    ("\(c.balls)", "Balls"),
                ])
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
                CRAdaptiveStack(alignment: .top) {
                    CRStat("\(c.wickets)", label: "Wickets", size: 34)
                    Spacer()
                    CRStat(StatText.economy(c.economy), label: "Economy", size: 34)
                    Spacer()
                    CRStat(StatText.average(c.average), label: c.average == nil ? "Avg · no wickets" : "Average", size: 34)
                }
                Divider().overlay(CRColor.surfaceStroke)
                StatGrid(items: [
                    ("\(c.innings)", "Innings"),
                    (StatText.overs(c), "Overs"),
                    (StatText.best(c), "Best"),
                    (StatText.bowlingStrikeRate(c.strikeRate), "Strike rate"),
                    ("\(c.runsConceded)", "Runs"),
                    ("\(c.maidens)", "Maidens"),
                    ("\(c.fiveWicketHauls)", "5W"),
                ])
            }
        }
        .crCard()
    }
}

private struct BlockHeader: View {
    let title: String
    let sample: String
    var body: some View {
        CRAdaptiveStack(alignment: .firstTextBaseline) {
            Text(title).font(CRFont.title2).foregroundStyle(CRColor.textPrimary).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Text(sample).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
        }
    }
}

/// Last five innings, newest first.
private struct FormStrip: View {
    let innings: [PlayerMatchLine]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRAdaptiveStack(alignment: .firstTextBaseline) {
                Text("Recent form").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text("Last \(StatText.plural(innings.count, "innings", "innings")) · newest first").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: CRSpacing.xs), count: typeSize.isAccessibilitySize ? 2 : 5),
                      spacing: CRSpacing.xs) {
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
                .crNumberFont(22, weight: .bold)
                .foregroundStyle(duck ? CRColor.Contact.beaten : CRColor.textPrimary)
            Text(duck ? "duck" : "(\(b.balls))")
                .font(CRFont.caption)
                .foregroundStyle(duck ? CRColor.Contact.beaten : CRColor.textSecondary)
            Text(line.opponent.map { "v \($0)" } ?? line.date.formatted(.dateTime.day().month()))
                .font(CRFont.micro).foregroundStyle(CRColor.textSecondary).lineLimit(1)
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
            CRAdaptiveStack(alignment: .firstTextBaseline) {
                Text("Runs per match").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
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
                    AxisValueLabel().font(CRFont.micro).foregroundStyle(CRColor.textSecondary)
                }
            }
            .chartXAxis {
                AxisMarks { _ in AxisValueLabel().font(CRFont.micro).foregroundStyle(CRColor.textSecondary) }
            }
            .frame(height: 170)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Runs per innings chart")
            .accessibilityValue("Oldest first: " + points.map { "\($0.runs)\($0.notOut ? " not out" : "")" }.joined(separator: ", ")
                                + (average.map { ". Career average \(StatText.average($0))" } ?? ""))
            .accessibilityChartDescriptor(SeriesChartDescriptor(
                title: "Runs per innings",
                summary: average.map { "Career average \(StatText.average($0))." } ?? "No average yet: never dismissed.",
                xTitle: "Innings", yTitle: "Runs",
                yRange: 0...Double(max(points.map(\.runs).max() ?? 0, 10)),
                points: points.map { .init(label: "Innings \($0.index)", value: Double($0.runs), detail: $0.notOut ? "not out" : "") }))
        }
        .crCard()
    }
}

private struct MatchLineRow: View {
    let line: PlayerMatchLine

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CRAdaptiveStack {
                Text(line.title).font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.textPrimary).lineLimit(2)
                Spacer(minLength: 0)
                Text(line.date.formatted(.dateTime.day().month())).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            CRAdaptiveStack(spacing: CRSpacing.m) {
                if let b = line.batting {
                    Label("\(b.runs)\(b.isOut ? "" : "*") (\(b.balls))", systemImage: "figure.cricket")
                } else {
                    Label("Didn't bat", systemImage: "figure.cricket")
                }
                if let w = line.bowling {
                    Label("\(w.wickets)/\(w.runsConceded) (\(w.oversText) ov)", systemImage: "cricket.ball")
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(CRColor.textTertiary)
            }
            .crNumberFont(14)
            .foregroundStyle(CRColor.textSecondary)
        }
        .crCard(padding: CRSpacing.s)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the scorecard")
    }
}
