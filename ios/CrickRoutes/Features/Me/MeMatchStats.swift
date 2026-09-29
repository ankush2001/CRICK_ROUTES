import SwiftUI
import CRScoring
import CRDesign

/// Career headline from `CareerStats` for the roster player linked as "me".
struct MeMatchStatsCard: View {
    let player: ScoringPlayer
    /// Careers from `ScoringStore` (cached), same numbers as `CareerStats`.
    let batting: BattingCareer
    let bowling: BowlingCareer

    var body: some View {
        let bat = batting
        let bowl = bowling
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            HStack {
                CRMicroLabel("Match stats · \(player.name)")
                Spacer()
                if ExampleData.isExample(player.id) {
                    Text("Example player").font(CRFont.micro).foregroundStyle(CRColor.simulated)
                }
            }
            if bat.matches == 0 {
                Text("No scored matches yet. Score a match in the Matches tab with \(player.name) in a side.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("\(bat.matches) \(bat.matches == 1 ? "match" : "matches") · \(bat.innings) innings")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                row("Batting", [
                    ("\(bat.runs)", "runs"),
                    (bat.average.map { String(format: "%.1f", $0) } ?? "–", "average"),
                    (bat.strikeRate.map { String(format: "%.1f", $0) } ?? "–", "strike rate"),
                ])
                if bowl.legalBalls > 0 {
                    row("Bowling", [
                        ("\(bowl.wickets)", "wickets"),
                        (bowl.economy.map { String(format: "%.2f", $0) } ?? "–", "economy"),
                        (formatOvers(bowl.legalBalls), "overs"),
                    ])
                } else {
                    Text("Hasn't bowled in a scored match.").font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                }
                if bat.average == nil && bat.innings > 0 {
                    Text("Average needs at least one dismissal.").font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                }
            }
            HStack {
                Text("Full profile, form and scorecards")
                Spacer()
                Image(systemName: "chevron.right")
            }
            .font(CRFont.callout.weight(.semibold))
            .foregroundStyle(CRColor.accent)
            .padding(.top, 2)
        }
        .crCard()
    }

    private func row(_ title: String, _ stats: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
            HStack(alignment: .top) {
                ForEach(Array(stats.enumerated()), id: \.offset) { _, s in
                    CRStat(s.0, label: s.1, size: 24).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func formatOvers(_ balls: Int) -> String { "\(balls / 6).\(balls % 6)" }
}
