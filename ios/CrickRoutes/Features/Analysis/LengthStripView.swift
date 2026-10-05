import SwiftUI
import CRContract
import CRDomain
import CRDesign

/// The pitch map for results that measured length but not line (Cycle 2 #1, docs/DESIGN.md
/// "Length strip"). The pitch from the batter's stumps outward with the contract's length zones;
/// each ball is a bar **across the whole pitch** at its length, because line isn't measured and
/// nothing here may suggest a lateral position. Every length has its confidence badge; every ball
/// without one says why, with the How to record §9 fix.
struct LengthStripView: View {
    let model: AnalysisModel
    let strip: LengthStrip

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            header
            if let reason = strip.sessionReason {
                wholeVideoUnmeasured(reason)
            } else {
                LengthStripCanvas(model: model, strip: strip)
                    .frame(height: 340)
                Text(CalibrationCopy.lineNotMeasured)
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                zoneCounts
                measuredList
                if !strip.unmeasured.isEmpty { unmeasuredList }
            }
            Label(CalibrationCopy.validation, systemImage: "ruler")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("lengthStrip.validation")
        }
        .crCard()
    }

    // MARK: Header: title, beta, median with its sample size

    private var header: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRFitRow(spacing: CRSpacing.xs) {
                Text(CalibrationCopy.stripTitle).font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                Text("Beta").font(CRFont.micro).textCase(.uppercase).tracking(0.4)
                    .foregroundStyle(CRColor.accent)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(CRColor.accent.opacity(0.14), in: Capsule())
                    .accessibilityLabel("Beta: accuracy not yet checked")
            }
            if let m = strip.median {
                CRAdaptiveStack(alignment: .center, spacing: CRSpacing.s) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Median length").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        Text("\(CalibrationCopy.metres(m.metres)) from the batter's stumps")
                            .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    ConfidenceBadge(.init(m.level), sampleSize: m.sampleSize, simulated: model.result.engine.isSimulated)
                        .accuracy(.lengthBand, in: model.result)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("lengthStrip.median")
            }
            Text(summaryLine)
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var summaryLine: String {
        let n = strip.deliveryCount
        return "Length measured for \(strip.measuredCount) of \(n) \(n == 1 ? "ball" : "balls")."
    }

    // MARK: Zone counts

    private var zoneCounts: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel("Balls per length · \(strip.measuredCount) measured")
            CRFitRow(spacing: CRSpacing.xs) {
                ForEach(strip.zoneCounts) { z in
                    Text("\(Copy.length(z.zone)) \(z.count)")
                        .font(CRFont.caption.monospacedDigit())
                        .foregroundStyle(z.count > 0 ? CRColor.textPrimary : CRColor.textTertiary)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(CRColor.surface, in: Capsule())
                        .accessibilityLabel("\(Copy.length(z.zone)): \(z.count) of \(strip.measuredCount) measured balls")
                }
            }
        }
    }

    // MARK: Ball lists

    private var measuredList: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            ForEach(strip.markers) { m in
                Button { withAnimation(CRMotion.select) { model.select(m.deliveryId) } } label: {
                    CRAdaptiveStack(alignment: .center, spacing: CRSpacing.s) {
                        Text("Ball \(m.index) · \(CalibrationCopy.metres(m.metres))\(m.zone.map { " · \(Copy.length($0))" } ?? "")")
                            .font(CRFont.callout)
                            .foregroundStyle(m.deliveryId == model.selectedID ? CRColor.accent : CRColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        ConfidenceBadge(value: m.confidence, simulated: model.result.engine.isSimulated, explains: false)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(m.deliveryId == model.selectedID ? .isSelected : [])
            }
        }
        .accessibilityIdentifier("lengthStrip.measured")
    }

    private var unmeasuredList: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRMicroLabel("Not measurable · \(strip.unmeasured.count)")
            ForEach(strip.unmeasuredByReason, id: \.reason) { group in
                reasonRow(group.reason, balls: CalibrationCopy.balls(group.indices))
            }
        }
    }

    private func wholeVideoUnmeasured(_ reason: LengthGapReason) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            ConfidenceBadge(.notMeasurable, simulated: model.result.engine.isSimulated)
            reasonRow(reason, balls: strip.deliveryCount == 1 ? "The ball" : "All \(strip.deliveryCount) balls")
        }
    }

    private func reasonRow(_ reason: LengthGapReason, balls: String) -> some View {
        HStack(alignment: .top, spacing: CRSpacing.s) {
            Image(systemName: "eye.slash").foregroundStyle(CRColor.textSecondary).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(balls): \(CalibrationCopy.reason(reason))")
                    .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Next time: \(CalibrationCopy.fix(reason))")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lengthStrip.reason.\(reason.rawValue)")
    }
}

/// The strip drawing: batter's stumps at the top, 0–13 m, zone bands; one full-width bar per ball.
private struct LengthStripCanvas: View {
    let model: AnalysisModel
    let strip: LengthStrip

    private static let range = PitchLayout.yRange
    private static let gutter: CGFloat = 34

    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, size in draw(ctx, size) }
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { value in
                    if let id = hit(value.location.y, size: geo.size) { withAnimation(CRMotion.select) { model.select(id) } }
                })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Length strip")
        .accessibilityValue(accessibilitySummary)
        .accessibilityHint("Swipe up or down to move between measured balls.")
        .accessibilityAdjustableAction { direction in
            let ids = strip.markers.map(\.deliveryId)
            guard !ids.isEmpty else { return }
            let i = ids.firstIndex(of: model.selectedID ?? "") ?? (direction == .increment ? -1 : ids.count)
            let next = min(max(i + (direction == .increment ? 1 : -1), 0), ids.count - 1)
            model.select(ids[next])
        }
        .accessibilityIdentifier("lengthStrip")
    }

    private var accessibilitySummary: String {
        if let id = model.selectedID, let m = strip.marker(for: id) {
            return "Ball \(m.index): \(CalibrationCopy.metres(m.metres))\(m.zone.map { ", \(Copy.length($0))" } ?? ""). Line not measured."
        }
        return "\(strip.measuredCount) balls with a measured length"
    }

    private func y(_ metres: Double, _ size: CGSize) -> CGFloat {
        let top: CGFloat = 22, bottom: CGFloat = 10
        let t = (metres - Self.range.lowerBound) / (Self.range.upperBound - Self.range.lowerBound)
        return top + CGFloat(t) * (size.height - top - bottom)
    }

    private func stripRect(_ size: CGSize) -> CGRect {
        CGRect(x: 8, y: y(Self.range.lowerBound, size), width: size.width - 16 - Self.gutter,
               height: y(Self.range.upperBound, size) - y(Self.range.lowerBound, size))
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize) {
        ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: CRRadius.card), with: .color(CRColor.turf))
        let r = stripRect(size)
        ctx.fill(Path(roundedRect: r, cornerRadius: 8), with: .color(CRColor.pitch))

        // Zone bands, labelled with their counts.
        for (i, band) in strip.config.length.enumerated() {
            let y0 = y(max(band.minM ?? 0, 0), size), y1 = y(min(band.maxM ?? Self.range.upperBound, Self.range.upperBound), size)
            if i.isMultiple(of: 2) {
                ctx.fill(Path(CGRect(x: r.minX, y: y0, width: r.width, height: y1 - y0)), with: .color(CRColor.pitchBand))
            }
            var edge = Path()
            edge.move(to: CGPoint(x: r.minX, y: y1)); edge.addLine(to: CGPoint(x: r.maxX, y: y1))
            ctx.stroke(edge, with: .color(CRColor.chalk.opacity(0.14)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            let count = strip.zoneCounts.first { $0.zone == band.zone }?.count ?? 0
            let label = Text("\(Copy.lengthShort(band.zone).uppercased()) · \(count)")
                .font(.system(size: 11, weight: .semibold)).tracking(0.3).foregroundStyle(CRColor.pitchLabel)
            ctx.draw(label, at: CGPoint(x: r.minX + 6, y: y1 - 4), anchor: .bottomLeading)
        }

        // Batter's stumps line and popping crease.
        for (m, alpha, width) in [(0.0, 0.5, 1.0), (PitchGeometry.creaseToStumpsM, 1.0, 1.5)] {
            var line = Path()
            line.move(to: CGPoint(x: r.minX, y: y(m, size))); line.addLine(to: CGPoint(x: r.maxX, y: y(m, size)))
            ctx.stroke(line, with: .color(CRColor.chalk.opacity(alpha)), lineWidth: width)
        }
        ctx.draw(Text("BATTER").font(.system(size: 11, weight: .semibold)).tracking(1).foregroundStyle(CRColor.textSecondary),
                 at: CGPoint(x: r.midX, y: 10), anchor: .center)

        // One bar per ball across the whole pitch; its number in the gutter, nudged apart when close.
        var labelYs: [CGFloat] = []
        let ordered = strip.markers.sorted { $0.metres < $1.metres }
        for m in ordered {
            let yy = y(min(max(m.metres, Self.range.lowerBound), Self.range.upperBound), size)
            let selected = m.deliveryId == model.selectedID
            let low = m.confidence < AnalysisModel.lowConfidence
            var bar = Path()
            bar.move(to: CGPoint(x: r.minX + 2, y: yy)); bar.addLine(to: CGPoint(x: r.maxX - 2, y: yy))
            let color = selected ? CRColor.accent : CRColor.chalk
            ctx.stroke(bar, with: .color(color.opacity(low && !selected ? 0.55 : 0.95)),
                       style: StrokeStyle(lineWidth: selected ? 3.5 : 2, lineCap: .round, dash: low ? [5, 4] : []))
            var ly = yy
            if let last = labelYs.last, ly - last < 14 { ly = last + 14 }
            labelYs.append(ly)
            let label = Text("\(m.index)").font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle(selected ? CRColor.accent : CRColor.textPrimary)
            ctx.draw(label, at: CGPoint(x: size.width - Self.gutter / 2 - 4, y: ly), anchor: .center)
        }
    }

    private func hit(_ yTap: CGFloat, size: CGSize) -> String? {
        var best: (String, CGFloat)?
        for m in strip.markers {
            let d = abs(y(m.metres, size) - yTap)
            if d < 22, d < (best?.1 ?? .infinity) { best = (m.deliveryId, d) }
        }
        return best?.0
    }
}
