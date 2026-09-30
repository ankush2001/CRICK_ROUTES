import SwiftUI
import CRContract
import CRDomain
import CRDesign

/// Maps batter-frame pitch metres to view points. Shared by drawing and hit-testing.
struct PitchLayout {
    static let yRange: ClosedRange<Double> = -0.8...13.0   // metres from batting stumps
    /// Metres either side of middle stump. Narrower than the pitch (±1.52 m) so the
    /// channel where balls actually land gets most of the width.
    static let xHalfRange = 1.2

    let size: CGSize
    let hand: BattingHand
    var inset = EdgeInsets(top: 30, leading: 12, bottom: 28, trailing: 12)

    private var plot: CGRect {
        CGRect(x: inset.leading, y: inset.top,
               width: size.width - inset.leading - inset.trailing,
               height: size.height - inset.top - inset.bottom)
    }

    func point(_ p: PitchPoint) -> CGPoint {
        CGPoint(x: x(PitchGeometry.screenX(p, hand: hand, viewpoint: .fromBowler)), y: y(p.y))
    }

    /// Screen x for a lateral offset already in screen orientation (metres, + = right).
    func x(_ screenMetres: Double) -> CGFloat {
        plot.midX + CGFloat(screenMetres / Self.xHalfRange) * plot.width / 2
    }

    func y(_ metres: Double) -> CGFloat {
        let t = (metres - Self.yRange.lowerBound) / (Self.yRange.upperBound - Self.yRange.lowerBound)
        return plot.minY + CGFloat(t) * plot.height
    }
}

struct PitchMapView: View {
    let model: AnalysisModel
    var interactive = true
    var markerRadius: CGFloat = 6.5

    @State private var dropProgress: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PitchCanvas(model: model, progress: dropProgress, markerRadius: markerRadius, interactive: interactive)
            .aspectRatio(interactive ? 1.0 : 0.78, contentMode: .fit)
            .onAppear {
                withAnimation(reduceMotion ? CRMotion.reduced : .easeOut(duration: 0.9)) { dropProgress = 1 }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(interactive ? "Pitch map" : "Pitch map, \(model.visibleCount) deliveries")
            .accessibilityValue(interactive ? accessibilitySummary : "")
            .accessibilityHint(interactive ? "Swipe up or down to move between deliveries." : "")
            .accessibilityIdentifier(interactive ? "analysis.pitchMap" : "pitchMapPreview")
            .accessibilityAdjustableAction { direction in
                guard interactive else { return }
                model.step(direction == .increment ? 1 : -1)
            }
    }

    private var accessibilitySummary: String {
        guard let d = model.selected else { return "\(model.visibleCount) deliveries shown" }
        let z = model.zones(of: d)
        return "Ball \(d.index): \(z.map { "\(Copy.length($0.length)), \(Copy.line($0.line))" } ?? "pitch not measured"), \(ContactCategory(d).title)"
    }
}

/// The drawing itself. `Animatable` so the marker-drop progress interpolates.
private struct PitchCanvas: View, Animatable {
    let model: AnalysisModel
    var progress: Double
    let markerRadius: CGFloat
    let interactive: Bool

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width < 200
            let layout = PitchLayout(size: geo.size, hand: model.battingHand,
                                     inset: compact ? EdgeInsets(top: 10, leading: 6, bottom: 10, trailing: 6)
                                                    : EdgeInsets(top: 30, leading: 12, bottom: 28, trailing: 12))
            Canvas { ctx, size in
                drawGround(ctx, layout, size, labels: !compact)
                drawMarkers(ctx, layout)
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { value in
                guard interactive, let id = hit(value.location, layout) else { return }
                withAnimation(CRMotion.select) { model.select(id) }
            }, including: interactive ? .all : .none)
        }
    }

    // MARK: Ground

    private func drawGround(_ ctx: GraphicsContext, _ l: PitchLayout, _ size: CGSize, labels: Bool) {
        let bg = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: CRRadius.card)
        ctx.fill(bg, with: .color(CRColor.turf))

        // Pitch strip, cropped to the plotted channel.
        let half = min(PitchGeometry.pitchHalfWidthM, PitchLayout.xHalfRange)
        let top = l.y(PitchLayout.yRange.lowerBound), bottom = l.y(PitchLayout.yRange.upperBound)
        let strip = CGRect(x: l.x(-half), y: top - 8, width: l.x(half) - l.x(-half), height: bottom - top + 16)
        ctx.fill(Path(roundedRect: strip, cornerRadius: 10), with: .color(CRColor.pitch))

        // Length bands + labels.
        for (i, band) in model.mapZoneConfig.length.enumerated() {
            let y0 = l.y(max(band.minM ?? 0, 0)), y1 = l.y(min(band.maxM ?? PitchLayout.yRange.upperBound, PitchLayout.yRange.upperBound))
            if i.isMultiple(of: 2) {
                ctx.fill(Path(CGRect(x: strip.minX, y: y0, width: strip.width, height: y1 - y0)), with: .color(CRColor.pitchBand))
            }
            var boundary = Path()
            boundary.move(to: CGPoint(x: strip.minX, y: y1)); boundary.addLine(to: CGPoint(x: strip.maxX, y: y1))
            ctx.stroke(boundary, with: .color(CRColor.chalk.opacity(0.12)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            guard labels else { continue }
            let label = Text(Copy.lengthShort(band.zone).uppercased())
                .font(.system(size: 12, weight: .semibold)).tracking(0.3)
                .foregroundStyle(CRColor.pitchLabel)
            // Anchored to the band's far edge so it never sits on the crease line.
            ctx.draw(label, at: CGPoint(x: strip.minX + 6, y: y1 - 4), anchor: .bottomLeading)
        }

        // Stump-line guides, fading down the pitch.
        let s = PitchGeometry.stumpsHalfWidthM
        for m in [-s, 0, s] {
            var guide = Path()
            guide.move(to: CGPoint(x: l.x(m), y: l.y(0))); guide.addLine(to: CGPoint(x: l.x(m), y: bottom))
            ctx.stroke(guide, with: .linearGradient(Gradient(colors: [CRColor.chalk.opacity(0.28), .clear]),
                                                     startPoint: CGPoint(x: 0, y: l.y(0)), endPoint: CGPoint(x: 0, y: bottom)),
                       lineWidth: 1)
        }

        // Popping crease and return creases.
        let creaseY = l.y(PitchGeometry.creaseToStumpsM)
        var crease = Path()
        crease.move(to: CGPoint(x: strip.minX, y: creaseY)); crease.addLine(to: CGPoint(x: strip.maxX, y: creaseY))
        ctx.stroke(crease, with: .color(CRColor.chalk), lineWidth: 1.5)
        var bowlingCrease = Path()
        bowlingCrease.move(to: CGPoint(x: strip.minX, y: l.y(0))); bowlingCrease.addLine(to: CGPoint(x: strip.maxX, y: l.y(0)))
        ctx.stroke(bowlingCrease, with: .color(CRColor.chalk.opacity(0.4)), lineWidth: 1)

        // Stumps (seen from above).
        for m in [-s, 0, s] {
            ctx.fill(Path(ellipseIn: CGRect(x: l.x(m) - 2.5, y: l.y(0) - 2.5, width: 5, height: 5)), with: .color(CRColor.chalk))
        }

        guard labels else { return }
        // Off / leg labels (mirrored for left-handers).
        let offRight = PitchGeometry.offSideScreenSign(hand: model.battingHand, viewpoint: .fromBowler) > 0
        let sideFont = Font.system(size: 12, weight: .bold)
        let off = Text("OFF").font(sideFont).tracking(1).foregroundStyle(CRColor.textSecondary)
        let leg = Text("LEG").font(sideFont).tracking(1).foregroundStyle(CRColor.textSecondary)
        let yLabel = size.height - 13
        ctx.draw(offRight ? leg : off, at: CGPoint(x: 18, y: yLabel), anchor: .leading)
        ctx.draw(offRight ? off : leg, at: CGPoint(x: size.width - 18, y: yLabel), anchor: .trailing)
        ctx.draw(Text("BATTER").font(.system(size: 12, weight: .semibold)).tracking(1).foregroundStyle(CRColor.textSecondary),
                 at: CGPoint(x: size.width / 2, y: 12), anchor: .center)
    }

    // MARK: Markers

    private func drawMarkers(_ ctx: GraphicsContext, _ l: PitchLayout) {
        let pitched = model.deliveries.filter { $0.ball?.pitch != nil }
        let n = max(pitched.count, 1)
        var selectedPoint: CGPoint?

        for (i, d) in pitched.enumerated() {
            guard let pitch = d.ball?.pitch else { continue }
            // Staggered drop-in: each ball starts slightly after the previous.
            let start = Double(i) / Double(n) * 0.6
            let t = min(max((progress - start) / 0.4, 0), 1)
            guard t > 0 else { continue }

            let p = l.point(pitch.value)
            let isSelected = d.id == model.selectedID
            if isSelected { selectedPoint = p; continue }   // drawn last, on top

            let visible = model.isVisible(d)
            let category = ContactCategory(d)
            let lowConfidence = pitch.confidence < AnalysisModel.lowConfidence
            let opacity = (visible ? (lowConfidence ? 0.5 : 0.95) : 0.14) * t
            let r = markerRadius * (1 + (1 - t) * 0.8)
            draw(category.marker, at: p, radius: r, color: category.color, hollow: lowConfidence, opacity: opacity, ctx: ctx)
        }

        if let p = selectedPoint, let d = model.selected {
            let category = ContactCategory(d)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 17, y: p.y - 17, width: 34, height: 34)), with: .color(CRColor.accent.opacity(0.22)))
            ctx.stroke(Path(ellipseIn: CGRect(x: p.x - 11.5, y: p.y - 11.5, width: 23, height: 23)), with: .color(CRColor.accent), lineWidth: 2.5)
            draw(category.marker, at: p, radius: markerRadius + 0.5, color: category.color,
                 hollow: (d.ball?.pitch?.confidence ?? 1) < AnalysisModel.lowConfidence, opacity: 1, ctx: ctx)
        }
    }

    private func draw(_ shape: MarkerShape, at p: CGPoint, radius r: CGFloat, color: Color, hollow: Bool, opacity: Double, ctx: GraphicsContext) {
        let path = shape.path(center: p, radius: r)
        if shape.isStroked || hollow {
            ctx.stroke(path, with: .color(color.opacity(opacity)), style: StrokeStyle(lineWidth: shape == .cross ? 2.4 : 1.8, lineCap: .round))
        } else {
            ctx.fill(path, with: .color(color.opacity(opacity)))
            ctx.stroke(path, with: .color(CRColor.turf.opacity(0.6 * opacity)), lineWidth: 0.75)
        }
    }

    private func hit(_ location: CGPoint, _ l: PitchLayout) -> String? {
        var best: (id: String, dist: CGFloat)?
        for d in model.deliveries where model.isVisible(d) {
            guard let pitch = d.ball?.pitch else { continue }
            let p = l.point(pitch.value)
            let dist = hypot(p.x - location.x, p.y - location.y)
            if dist < 24, dist < (best?.dist ?? .infinity) { best = (d.id, dist) }
        }
        return best?.id
    }
}
