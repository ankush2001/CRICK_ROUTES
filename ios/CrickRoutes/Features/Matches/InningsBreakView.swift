import SwiftUI
import CRScoring
import CRDesign

/// Between innings (engine prompt `.openers`): the first-innings total, what the chase
/// needs, and the openers for the second innings.
struct InningsBreakView: View {
    let session: ScoringSession
    @State private var striker: PlayerID?
    @State private var nonStriker: PlayerID?
    @State private var bowler: PlayerID?

    var body: some View {
        let batting = session.nextBattingTeam
        let bowling = session.other(batting)
        let batters = session.state.yetToBat.compactMap(session.match.player)
        let bowlers = session.state.eligibleBowlers.compactMap(session.match.player)
        let s = striker ?? batters.first?.id
        let ns = nonStriker ?? batters.dropFirst().first?.id
        let bw = bowler ?? bowlers.last?.id

        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                if let first = session.state.innings.first {
                    VStack(alignment: .leading, spacing: CRSpacing.xs) {
                        CRMicroLabel("Innings break")
                        HStack(alignment: .firstTextBaseline, spacing: CRSpacing.xs) {
                            TeamBadge(team: session.team(first.battingTeam))
                            Text(MatchText.score(first)).font(CRFont.display).foregroundStyle(CRColor.textPrimary)
                            Text("(\(first.oversText))").font(CRFont.number(20, weight: .medium)).foregroundStyle(CRColor.textSecondary)
                        }
                        let balls = session.match.config.ballsPerInnings
                        Text("\(session.teamName(batting)) need \(first.runs + 1) to win from \(balls) balls.")
                            .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                        topPerformers(first)
                    }
                    .crCard()
                }

                VStack(alignment: .leading, spacing: CRSpacing.s) {
                    CRMicroLabel("\(session.teamName(batting)) openers")
                    PlayerMenu(title: "On strike", players: batters, selection: s) { p in
                        if p == ns { nonStriker = s }
                        striker = p
                    }
                    PlayerMenu(title: "Non-striker", players: batters, selection: ns) { p in
                        if p == s { striker = ns }
                        nonStriker = p
                    }
                    Divider().overlay(CRColor.surfaceStroke)
                    PlayerMenu(title: "\(session.team(bowling)?.shortName ?? "") bowler", players: bowlers, selection: bw) { bowler = $0 }
                }
                .crCard()

                if let message = session.message { ScoringMessageBanner(text: message) }

                Button {
                    guard let s, let ns, let bw else { return }
                    session.record(.startInnings(batting: batting, striker: s, nonStriker: ns, bowler: bw))
                } label: {
                    Label(session.state.innings.isEmpty ? "Start innings" : "Start the chase", systemImage: "play.fill")
                }
                .buttonStyle(CRPrimaryButtonStyle())
                .disabled(s == nil || ns == nil || bw == nil || s == ns)

                HStack {
                    Button { session.undo() } label: { Label("Undo last ball", systemImage: "arrow.uturn.backward") }
                        .buttonStyle(CRSecondaryButtonStyle())
                        .disabled(!session.canUndo)
                    Spacer()
                }
            }
            .padding(CRSpacing.m)
        }
    }

    private func topPerformers(_ inn: InningsState) -> some View {
        let bat = inn.batting.max { ($0.runs, -$0.balls) < ($1.runs, -$1.balls) }
        let bowl = inn.bowling.filter { $0.legalBalls > 0 }.max { ($0.wickets, -$0.runsConceded) < ($1.wickets, -$1.runsConceded) }
        return VStack(alignment: .leading, spacing: 4) {
            if let bat {
                Text("Top score: \(session.name(bat.player)) \(bat.runs)\(bat.isOut ? "" : "*") (\(bat.balls))")
            }
            if let bowl {
                Text("Best bowling: \(session.name(bowl.player)) \(bowl.wickets)-\(bowl.runsConceded)")
            }
        }
        .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
    }
}

/// Engine prompt `.matchOver`: the result and both totals, with the scorecard one tap away.
struct MatchResultView: View {
    let session: ScoringSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                VStack(alignment: .leading, spacing: CRSpacing.s) {
                    Image(systemName: session.state.result?.winner == nil ? "equal.circle.fill" : "trophy.fill")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(CRColor.textPrimary)
                        .accessibilityHidden(true)
                    CRMicroLabel("Result")
                    Text(session.state.result?.text(teams: session.match.teams) ?? "Match over")
                        .font(CRFont.title).foregroundStyle(CRColor.textPrimary)
                    ForEach(Array(session.state.innings.enumerated()), id: \.offset) { _, inn in
                        HStack {
                            TeamBadge(team: session.team(inn.battingTeam))
                            Text(session.teamName(inn.battingTeam)).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                            Spacer()
                            Text("\(MatchText.score(inn)) (\(inn.oversText))").font(CRFont.number(20, weight: .bold))
                                .foregroundStyle(CRColor.textPrimary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .crCard()

                NavigationLink(value: MatchRoute.scorecard(session.match.id)) {
                    Label("Full scorecard", systemImage: "list.bullet.rectangle")
                }
                .buttonStyle(CRPrimaryButtonStyle())

                HStack(spacing: CRSpacing.s) {
                    ShareLink(item: ScorecardText.text(for: session.match, state: session.state)) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(CRSecondaryButtonStyle())
                    Button { session.undo() } label: { Label("Undo last ball", systemImage: "arrow.uturn.backward") }
                        .buttonStyle(CRSecondaryButtonStyle())
                        .disabled(!session.canUndo)
                    Spacer()
                }
                Button("Done") { dismiss() }
                    .font(CRFont.headline)
                    .foregroundStyle(CRColor.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(CRSpacing.m)
        }
    }
}
