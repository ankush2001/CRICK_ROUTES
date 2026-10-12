import SwiftUI
import CRDomain
import CRDesign

/// The speed gun's heads-up display (docs/LIVE_SPEED.md §10): one huge ranged speed a bowler
/// can read walking back to their mark, "≈ 112" over "km/h · 104–120 · Beta", then the over count,
/// the spell's median and fastest (ranges with n) and a tiny trend of the last six balls. White on
/// solid black, heavy rounded type, for sunlight; fully opaque with Increase Contrast. Never a bare
/// number: the range is always on the line under (or, on a landscape tripod, beside) the speed.
struct SpeedGunHUDView: View {
    let hud: SpeedGunHUD
    /// Landscape on a tripod: the speed and its range side by side.
    var wide = false
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            main
            Rectangle().fill(.white.opacity(0.3)).frame(height: 1)
            stats
            if !hud.trend.isEmpty { trend }
        }
        .padding(CRSpacing.m)
        .frame(maxWidth: 900, alignment: .leading)
        .background(Color.black.opacity(contrast == .increased ? 1 : 0.9),
                    in: RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous)
            .stroke(.white.opacity(contrast == .increased ? 0.9 : 0.3), lineWidth: contrast == .increased ? 2 : 1))
        .environment(\.colorScheme, .dark)
    }

    // MARK: The big line

    private var main: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xxs) {
            HStack(spacing: CRSpacing.xs) {
                if let line = hud.ballLine {
                    Text(line).font(CRFont.title2.weight(.bold)).foregroundStyle(.white)
                }
                Spacer(minLength: 0)
                if let c = hud.latest?.speedConfidence, hud.latestSpeed != nil {
                    ConfidenceBadge(value: c, explains: false)
                }
            }
            if let big = hud.bigLine, let range = hud.rangeLine {
                if wide {
                    HStack(alignment: .lastTextBaseline, spacing: CRSpacing.m) {
                        bigText(big)
                        rangeText(range)
                    }
                } else {
                    bigText(big)
                    rangeText(range)
                }
            } else {
                Text("Not measured")
                    .font(.system(size: 76, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.3)
                if let miss = hud.missLine {
                    Text(miss)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(CRColor.warning)
                        .minimumScaleFactor(0.5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hud.accessibility ?? hud.headline)
        .accessibilityIdentifier("speedGun.hud")
    }

    /// "≈ 112": as big as the width allows.
    private func bigText(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 220, weight: .heavy, design: .rounded).monospacedDigit())
            .foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.2)
    }

    /// "km/h · 104–120 · Beta": big too, so the range reads from as far as the speed.
    private func rangeText(_ s: String) -> some View {
        Text(s)
            .font(.system(size: 64, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.3)
    }

    // MARK: Under it

    private var stats: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let over = hud.overText {
                Text(over).font(CRFont.title2.weight(.bold)).foregroundStyle(.white)
                    .accessibilityLabel("\(over). Counts the balls live mode saw.")
                    .accessibilityIdentifier("speedGun.over")
            }
            if let m = hud.medianText {
                Text(m).font(CRFont.headline).foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(hud.medianAccessibility ?? m)
                    .accessibilityIdentifier("speedGun.median")
            }
            if let f = hud.fastestText {
                Text(f).font(CRFont.headline).foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(hud.fastestAccessibility ?? f)
                    .accessibilityIdentifier("speedGun.fastest")
            }
        }
    }

    private var trend: some View {
        VStack(alignment: .leading, spacing: 4) {
            // At accessibility text sizes the words say it; the bars would be too small to matter.
            if !typeSize.isAccessibilitySize {
                SpeedGunTrendBars(points: hud.trend).frame(height: 44)
            }
            if let t = hud.trendText {
                Text(t).font(CRFont.callout.weight(.semibold)).foregroundStyle(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hud.trendAccessibility)
        .accessibilityIdentifier("speedGun.trend")
    }
}

/// The last six balls as range bars on one shared scale (a dot at the estimate), oldest on the
/// left; a ball with no speed is an empty slot with a cross. Ranges, never bare points.
struct SpeedGunTrendBars: View {
    let points: [SpeedGunHUD.TrendPoint]

    var body: some View {
        Canvas { ctx, size in
            let measured = points.compactMap(\.speed)
            guard let lo = measured.map(\.lowKph).min(), let hi = measured.map(\.highKph).max() else {
                drawCrosses(ctx, size)
                return
            }
            let span = max(hi - lo, 1)
            let slot = size.width / CGFloat(SpeedGunHUD.trendLength)
            func y(_ v: Double) -> CGFloat { size.height - CGFloat((v - lo) / span) * (size.height - 6) - 3 }
            for (i, p) in points.enumerated() {
                let x = slot * (CGFloat(i) + 0.5)
                if let s = p.speed {
                    var bar = Path()
                    bar.move(to: CGPoint(x: x, y: y(s.lowKph)))
                    bar.addLine(to: CGPoint(x: x, y: y(s.highKph)))
                    ctx.stroke(bar, with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    let last = i == points.count - 1
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 5, y: y(s.kph) - 5, width: 10, height: 10)),
                             with: .color(last ? CRColor.accent : .white))
                } else {
                    cross(ctx, at: CGPoint(x: x, y: size.height / 2))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func drawCrosses(_ ctx: GraphicsContext, _ size: CGSize) {
        let slot = size.width / CGFloat(SpeedGunHUD.trendLength)
        for i in points.indices { cross(ctx, at: CGPoint(x: slot * (CGFloat(i) + 0.5), y: size.height / 2)) }
    }

    private func cross(_ ctx: GraphicsContext, at c: CGPoint) {
        var p = Path()
        p.move(to: CGPoint(x: c.x - 5, y: c.y - 5)); p.addLine(to: CGPoint(x: c.x + 5, y: c.y + 5))
        p.move(to: CGPoint(x: c.x + 5, y: c.y - 5)); p.addLine(to: CGPoint(x: c.x - 5, y: c.y + 5))
        ctx.stroke(p, with: .color(CRColor.warning), lineWidth: 2.5)
    }
}
