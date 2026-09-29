import SwiftUI
import CRContract
import CRScoring
import CRDesign

/// A wagon wheel: a line from the batter to where each placed ball went, with the scoring
/// zones in words underneath (and for VoiceOver).
struct WagonWheel: View {
    let shots: [PlacedShot]
    /// Draw mirrored for a left-hander. nil = batter frame as a right-hander sees it.
    let hand: BattingHand?
    var maxHeight: CGFloat = 300

    var body: some View {
        let zones = ShotZones(shots)
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            FieldMapCanvas(hand: hand, showLabels: true, shots: shots)
                .aspectRatio(0.92, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: maxHeight)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Wagon wheel, \(StatText.plural(zones.totalShots, "shot")) placed")
                .accessibilityValue(Self.spoken(zones))
            FieldSidesLabel(hand: hand)
            legend
            ZoneSummary(zones: zones)
        }
    }

    private var legend: some View {
        HStack(spacing: CRSpacing.m) {
            key("1–3", runs: 1, boundary: false)
            key("Four", runs: 4, boundary: true)
            key("Six", runs: 6, boundary: true)
        }
        .font(CRFont.micro)
        .foregroundStyle(CRColor.textSecondary)
        .accessibilityHidden(true)
    }

    private func key(_ label: String, runs: Int, boundary: Bool) -> some View {
        let (color, width, _) = FieldMapCanvas.style(runs: runs, boundary: boundary)
        return HStack(spacing: 4) {
            Capsule().fill(color).frame(width: 18, height: width)
            Text(label)
        }
    }

    static func spoken(_ zones: ShotZones) -> String {
        let ranked = zones.ranked
        guard !ranked.isEmpty else { return "No runs from placed shots yet." }
        var parts = ranked.map { z in
            "\(z.region.title) \(StatText.plural(z.runs, "run")) from \(StatText.plural(z.shots, "shot"))"
                + (z.fours + z.sixes > 0 ? ", \(z.fours) fours, \(z.sixes) sixes" : "")
        }
        if let off = zones.offSideShare { parts.append("\(Int((off * 100).rounded())) percent of runs on the off side") }
        return parts.joined(separator: "; ")
    }
}

/// The top scoring zones as a compact table.
private struct ZoneSummary: View {
    let zones: ShotZones

    var body: some View {
        let ranked = Array(zones.ranked.prefix(4))
        if !ranked.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    CRMicroLabel("Scoring zones")
                    Spacer()
                    if let off = zones.offSideShare {
                        Text("Off side \(Int((off * 100).rounded()))% · Leg side \(100 - Int((off * 100).rounded()))%")
                            .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    }
                }
                let top = Double(max(1, ranked.first?.runs ?? 1))
                ForEach(ranked, id: \.region) { z in
                    let share = zones.totalRuns > 0 ? Double(z.runs) / Double(zones.totalRuns) : 0
                    HStack(spacing: CRSpacing.xs) {
                        Text(z.region.title).font(CRFont.callout).foregroundStyle(CRColor.textPrimary).frame(minWidth: 92, alignment: .leading)
                        GeometryReader { geo in
                            Capsule().fill(CRColor.textSecondary.opacity(0.5)).frame(width: max(4, geo.size.width * Double(z.runs) / top))
                        }
                        .frame(height: 6)
                        Text("\(z.runs)").crNumberFont(15, weight: .bold).foregroundStyle(CRColor.textPrimary).frame(minWidth: 30, alignment: .trailing)
                        Text("\(Int((share * 100).rounded()))%").crNumberFont(13).foregroundStyle(CRColor.textSecondary).frame(minWidth: 38, alignment: .trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(z.region.title): \(StatText.plural(z.runs, "run")), \(Int((share * 100).rounded())) percent")
                }
            }
        }
    }
}

/// Scorecard: one innings' wagon wheel, per batter or all together.
struct InningsWagonWheel: View {
    let match: Match
    let innings: InningsState
    let shots: [PlacedShot]
    @State private var batter: PlayerID?

    var body: some View {
        let batters = innings.batting.map(\.player).filter { p in shots.contains { $0.batter == p } }
        let shown = batter.map { b in shots.filter { $0.batter == b } } ?? shots
        let hand = batter.flatMap { match.player($0)?.battingHand }
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            HStack(alignment: .firstTextBaseline) {
                CRMicroLabel("Wagon wheel")
                Spacer()
                Text("\(StatText.plural(shown.count, "shot")) placed").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: CRSpacing.xs) {
                    chip("All", selected: batter == nil) { batter = nil }
                    ForEach(batters, id: \.self) { p in
                        chip(match.name(of: p), selected: batter == p) { batter = p }
                    }
                }
            }
            WagonWheel(shots: shown, hand: hand, maxHeight: 280)
            if batter == nil && Set(batters.compactMap { match.player($0)?.battingHand }).contains(.left) {
                Text("All batters are drawn as a right-hander sees the field. Pick a left-hander to see theirs mirrored.")
                    .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
            }
        }
        .crCard(padding: CRSpacing.s)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(CRFont.callout.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(selected ? CRColor.onAccent : CRColor.textPrimary)
                .padding(.horizontal, 12).frame(minHeight: 36)
                .background(selected ? CRColor.accent : CRColor.background.opacity(0.6), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Player profile: career scoring zones from every stored match.
struct CareerWagonWheel: View {
    let player: ScoringPlayer
    let shots: [PlacedShot]
    let matchesWithShots: Int

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            CRAdaptiveStack(alignment: .firstTextBaseline) {
                Text("Scoring zones").font(CRFont.title2).foregroundStyle(CRColor.textPrimary).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text(shots.isEmpty ? "No placed shots yet"
                     : "\(StatText.plural(shots.count, "shot")) · \(StatText.plural(matchesWithShots, "match", "matches"))")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            if shots.isEmpty {
                Text("While scoring, tap where the ball went after a run or a boundary. Their career wagon wheel builds up here.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            } else {
                WagonWheel(shots: shots, hand: player.battingHand)
            }
        }
        .crCard()
    }
}
