import SwiftUI
import CRDomain
import CRScoring
import CRDesign

/// "Speed gun (beta)" on the Analyse tab: straight into live mode with the speed goal.
struct SpeedGunEntryCard: View {
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: CRSpacing.s) {
                Image(systemName: "speedometer")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(CRColor.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(CRColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    CRFitRow {
                        Text("Speed gun").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                        BetaChip()
                    }
                    Text("For bowlers: a speed after every ball, as a likely range.")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(CRColor.textTertiary)
            }
            .contentShape(Rectangle())
            .crCard(padding: CRSpacing.s)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Speed gun, beta. For bowlers: a speed after every ball, as a likely range.")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("analyse.speedGun")
        .fullScreenCover(isPresented: $open) { SpeedGunScreen { open = false } }
    }
}

/// On a bowler's profile: open the speed gun for them, and their last saved spell (ranges and n).
struct SpeedGunProfileRow: View {
    let player: ScoringPlayer
    /// They have bowled in a scored match.
    var hasBowled = false
    @Environment(AppEnvironment.self) private var env
    @State private var open = false
    @State private var last: SpeedGunSpell?
    @State private var count = 0

    /// A bowler or all-rounder, a pace or spin bowling style, or someone who has bowled.
    static func shows(_ p: ScoringPlayer, hasBowled: Bool) -> Bool {
        hasBowled || p.role == .bowler || p.role == .allRounder || p.bowlingStyle == .pace || p.bowlingStyle == .spin
    }

    var body: some View {
        if Self.shows(player, hasBowled: hasBowled) {
            Button { open = true } label: {
                HStack(spacing: CRSpacing.s) {
                    Image(systemName: "speedometer").font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(CRColor.textPrimary).frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        CRFitRow {
                            Text("Speed gun").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                            BetaChip()
                        }
                        Text(subtitle).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(CRColor.textTertiary)
                }
                .contentShape(Rectangle())
                .crCard(padding: CRSpacing.s)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("profile.speedGun")
            .fullScreenCover(isPresented: $open, onDismiss: reload) {
                SpeedGunScreen(bowlerID: player.id.rawValue) { open = false }
            }
            .task { reload() }
        }
    }

    private var subtitle: String {
        guard let last else { return "Bowl a spell with the phone behind you: a speed after every ball, as a likely range." }
        let when = last.recordedAt.formatted(date: .abbreviated, time: .omitted)
        let median = last.median.map { "median \($0.speed.text), \($0.sampleSize) measured" } ?? "no speeds measured"
        return "\(count == 1 ? "1 spell" : "\(count) spells") saved on this phone. Last, \(when): \(median)."
    }

    private func reload() {
        let spells = SpeedGunModel.savedSpells(for: player.id.rawValue, in: env.store.liveFolder)
        count = spells.count
        last = spells.first
    }
}
