import SwiftUI
import CRScoring
import CRDesign

extension AppEnvironment {
    /// Whether balls can be recorded for `match` on this phone: not a received snapshot, not
    /// handed over to another phone, and (when accounts exist) the current account is a scorer.
    func canScore(_ match: Match) -> Bool {
        !matchAccess.isViewOnly(match.id) && match.config.canScore(accountID: currentAccountID)
    }

    /// Why `match` is view only here, in plain words (nil if it isn't).
    func viewOnlyReason(_ match: Match) -> String? {
        switch matchAccess.access(match.id) {
        case .snapshot:
            return "This is a copy someone shared with a QR code. It shows the score when it was shared and doesn't update: scan a newer code to catch up."
        case .handedOver:
            return "You handed scoring to another phone. Only one phone should score a match, so this one now just shows the score."
        case .receivedHandover, nil:
            guard !match.config.canScore(accountID: currentAccountID) else { return nil }
            return "Another account is scoring this match. Ask the scorer to hand over with a QR code from their scoring screen."
        }
    }

    /// "Scoring" / "View only" for list rows.
    func roleLabel(_ match: Match) -> String { canScore(match) ? "You're scoring" : "View only" }
}

/// The scoring screen's title with the role underneath: "You're scoring" or "View only".
struct ScoringRoleTitle: View {
    let title: String
    let canScore: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary).lineLimit(1)
            HStack(spacing: 4) {
                Image(systemName: canScore ? "pencil.circle.fill" : "eye.fill").font(.system(size: 10, weight: .bold))
                Text(canScore ? "You're scoring" : "View only")
            }
            .font(CRFont.micro)
            .foregroundStyle(canScore ? CRColor.Contact.middled : CRColor.warning)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The scoring screen when this phone can't score: the live score, why, and what to do.
struct ViewOnlyScoringView: View {
    let session: ScoringSession
    var onShare: (ShareKind) -> Void = { _ in }

    @Environment(AppEnvironment.self) private var env
    @State private var confirmTakeBack = false

    var body: some View {
        let match = session.match
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    Label("View only: ask the scorer to hand over", systemImage: "eye")
                        .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    if let reason = env.viewOnlyReason(match) {
                        Text(reason).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    }
                    if let since = env.matchAccess.entries[match.id]?.since {
                        Text("Since \(since.formatted(date: .abbreviated, time: .shortened))")
                            .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(CRSpacing.m)
                .background(CRColor.warning.opacity(0.1), in: RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous).stroke(CRColor.warning.opacity(0.35), lineWidth: 1))
                .accessibilityElement(children: .combine)

                if session.state.currentInnings != nil { ScoreHeader(session: session) }
                Text(match.headline(session.state)).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                MatchPulse(session: session)

                NavigationLink(value: MatchRoute.scorecard(match.id)) {
                    Label("Open scorecard", systemImage: "list.bullet.rectangle")
                }
                .buttonStyle(CRPrimaryButtonStyle())

                if env.matchAccess.access(match.id) == .handedOver {
                    Button { confirmTakeBack = true } label: {
                        Label("Score on this phone again", systemImage: "arrow.uturn.backward.circle")
                    }
                    .buttonStyle(CRSecondaryButtonStyle())
                    .frame(maxWidth: .infinity)
                }
                if env.matchAccess.access(match.id) != .snapshot {
                    Button { onShare(.match) } label: { Label("Share match (view only)", systemImage: "qrcode") }
                        .buttonStyle(CRSecondaryButtonStyle())
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(CRSpacing.m)
        }
        .background(CRColor.background)
        .navigationTitle(match.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { ScoringRoleTitle(title: match.title, canScore: false) }
        }
        .confirmationDialog("Score on this phone again?", isPresented: $confirmTakeBack, titleVisibility: .visible) {
            Button("Score here") { env.matchAccess.set(nil, for: match.id) }
        } message: {
            Text("Only do this if the other phone has stopped scoring. The app can't combine two phones' balls: if both keep scoring, one copy will be wrong.")
        }
    }
}
