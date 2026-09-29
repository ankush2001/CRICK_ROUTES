import SwiftUI
import CRScoring
import CRDesign

/// Home-screen card for a match that's still being scored: one tap jumps to the Matches tab
/// and resumes scoring. Styled like the Matches tab's own live card.
struct HomeLiveMatchCard: View {
    let match: Match
    let state: MatchState?
    /// False when this match is view only on this phone (another scorer, snapshot, handed over).
    var canScore = true
    let onResume: () -> Void

    var body: some View {
        let innings = state?.innings.last
        Button(action: onResume) {
            VStack(alignment: .leading, spacing: CRSpacing.s) {
                CRAdaptiveStack(spacing: 6) {
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(CRColor.Contact.beaten).frame(width: 8, height: 8)
                        CRMicroLabel("Live match", color: CRColor.Contact.beaten)
                        Text("· \(MatchText.format(match.config))").font(CRFont.micro).foregroundStyle(CRColor.textSecondary)
                    }
                    Spacer(minLength: 0)
                    Text(match.config.date.formatted(.dateTime.day().month()))
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
                Text(match.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                if let innings {
                    HStack(alignment: .firstTextBaseline, spacing: CRSpacing.xs) {
                        Text(match.team(innings.battingTeam)?.shortName ?? innings.battingTeam.rawValue)
                            .font(CRFont.caption.weight(.semibold)).foregroundStyle(CRColor.textSecondary)
                        Text("\(innings.runs)-\(innings.wickets)")
                            .crNumberFont(34, weight: .bold).foregroundStyle(CRColor.textPrimary)
                        Text("(\(innings.oversText))")
                            .crNumberFont(17).foregroundStyle(CRColor.textSecondary)
                    }
                }
                CRAdaptiveStack {
                    Text(match.headline(state)).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    Spacer(minLength: 0)
                    Label(canScore ? "Resume scoring" : "View match", systemImage: canScore ? "play.fill" : "eye")
                        .font(CRFont.callout.weight(.semibold))
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .foregroundStyle(CRColor.accent)
                        .background(CRColor.accent.opacity(0.12), in: Capsule())
                }
            }
            .crCard()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(canScore ? "Opens scoring for this match" : "Opens this match, view only")
    }
}
