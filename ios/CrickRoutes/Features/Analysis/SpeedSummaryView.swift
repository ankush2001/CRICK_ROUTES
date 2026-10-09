import SwiftUI
import CRContract
import CRDomain
import CRDesign

/// Ball speed for a real (on-device) result, under the length strip (docs/DESIGN.md "Speed
/// summary"). Every speed is shown with its likely range and the Beta label, never as a bare
/// number: the median and the fastest with their sample sizes, each measured ball, and every ball
/// with no speed and why, with the fix.
struct SpeedSummaryView: View {
    let model: AnalysisModel
    let summary: SpeedSummary

    private var simulated: Bool { model.result.engine.isSimulated }

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            header
            if let reason = summary.sessionReason {
                VStack(alignment: .leading, spacing: CRSpacing.s) {
                    ConfidenceBadge(.notMeasurable, simulated: simulated)
                    reasonRow(reason, balls: summary.deliveryCount == 1 ? "The ball" : "All \(summary.deliveryCount) balls")
                }
            } else {
                if let median = summary.median { medianRow(median) }
                if let fastest = summary.fastest { fastestRow(fastest) }
                if !summary.readings.isEmpty { readingsList }
                if !summary.unmeasured.isEmpty { unmeasuredList }
            }
            Label(SpeedCopy.notChecked, systemImage: "gauge.with.dots.needle.33percent")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("speedSummary.validation")
        }
        .crCard()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRFitRow(spacing: CRSpacing.xs) {
                Text("Ball speed").font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                BetaChip().accessibilityIdentifier("speedSummary.beta")
            }
            Text("Speed measured for \(summary.measuredCount) of \(summary.deliveryCount) \(summary.deliveryCount == 1 ? "ball" : "balls"). Each speed is a likely range (95 %).")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func medianRow(_ m: SpeedSummary.Median) -> some View {
        CRAdaptiveStack(alignment: .center, spacing: CRSpacing.s) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Median speed · \(m.sampleSize) \(m.sampleSize == 1 ? "ball" : "balls")")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                Text(SpeedCopy.text(m.kph, m.lowKph, m.highKph))
                    .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Median speed over \(m.sampleSize) balls: \(SpeedCopy.spoken(m.kph, m.lowKph, m.highKph))")
            }
            Spacer(minLength: 0)
            ConfidenceBadge(.init(m.level), sampleSize: m.sampleSize, simulated: simulated)
                .accuracy(.ballSpeed, in: model.result)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("speedSummary.median")
    }

    private func fastestRow(_ r: SpeedSummary.Reading) -> some View {
        Button { withAnimation(CRMotion.select) { model.select(r.deliveryId) } } label: {
            CRAdaptiveStack(alignment: .center, spacing: CRSpacing.s) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Fastest · Ball \(r.index) of \(summary.measuredCount) measured")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    Text(SpeedCopy.text(r.kph, r.lowKph, r.highKph))
                        .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Fastest, ball \(r.index): \(SpeedCopy.spoken(r.kph, r.lowKph, r.highKph))")
                }
                Spacer(minLength: 0)
                ConfidenceBadge(value: r.confidence, simulated: simulated, explains: false)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("speedSummary.fastest")
    }

    private var readingsList: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel("Each ball · \(summary.measuredCount) measured")
            ForEach(summary.readings) { r in
                Button { withAnimation(CRMotion.select) { model.select(r.deliveryId) } } label: {
                    CRAdaptiveStack(alignment: .center, spacing: CRSpacing.s) {
                        Text("Ball \(r.index) · \(SpeedCopy.text(r.kph, r.lowKph, r.highKph))")
                            .font(CRFont.callout)
                            .foregroundStyle(r.deliveryId == model.selectedID ? CRColor.accent : CRColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel("Ball \(r.index): \(SpeedCopy.spoken(r.kph, r.lowKph, r.highKph))")
                        Spacer(minLength: 0)
                        ConfidenceBadge(value: r.confidence, simulated: simulated, explains: false)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(r.deliveryId == model.selectedID ? .isSelected : [])
            }
        }
        .accessibilityIdentifier("speedSummary.measured")
    }

    private var unmeasuredList: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRMicroLabel("Speed not measurable · \(summary.unmeasured.count)")
            ForEach(summary.unmeasuredByReason, id: \.reason) { group in
                reasonRow(group.reason, balls: CalibrationCopy.balls(group.indices))
            }
        }
    }

    private func reasonRow(_ reason: SpeedGapReason, balls: String) -> some View {
        HStack(alignment: .top, spacing: CRSpacing.s) {
            Image(systemName: "eye.slash").foregroundStyle(CRColor.textSecondary).frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(balls): \(SpeedCopy.reason(reason))")
                    .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Next time: \(SpeedCopy.fix(reason))")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("speedSummary.reason.\(reason.rawValue)")
    }
}

/// The "Beta" capsule used on unvalidated ball measurements (as the length strip's).
struct BetaChip: View {
    var body: some View {
        Text("Beta").font(CRFont.micro).textCase(.uppercase).tracking(0.4)
            .foregroundStyle(CRColor.accent)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(CRColor.accent.opacity(0.14), in: Capsule())
            .accessibilityLabel("Beta: accuracy not yet checked")
    }
}

/// Words for speed (docs/SPEED.md, docs/DESIGN.md "Speed summary"). Never a number without its range.
enum SpeedCopy {
    static let notChecked = "\(AccuracyCardText.noRadar). Each speed is an estimate with its likely range; a radar-gun session will measure how close they are."

    /// "≈ 112 km/h · 104–120".
    static func text(_ kph: Double, _ low: Double, _ high: Double) -> String { SpeedSummary.text(kph: kph, low: low, high: high) }
    /// "≈ 112 km/h · 104–120 · Beta" (the ball card).
    static func cardText(_ r: SpeedSummary.Reading) -> String { text(r.kph, r.lowKph, r.highKph) + " · Beta" }
    static func spoken(_ kph: Double, _ low: Double, _ high: Double) -> String { SpeedSummary.spoken(kph: kph, low: low, high: high) }

    static func reason(_ r: SpeedGapReason) -> String {
        switch r {
        case .bounceNotFound: "No bounce seen"
        case .ballOutOfFrame: "Ball left the picture"
        case .tooFewFrames: "Too few frames of the ball"
        case .fitFailed: "Flight couldn't be fitted"
        case .rangeTooWide: "Range too wide to show"
        case .noCalibration: "Pitch not calibrated"
        case .calibrationFailed: "Calibration didn't fit"
        case .lowFPS: "Frame rate too low"
        case .ballNotFound: "Ball not found"
        case .phoneMoved: "Phone moved"
        case .notMeasured: "Not measured"
        }
    }

    static func fix(_ r: SpeedGapReason) -> String {
        switch r {
        case .bounceNotFound: "Speed needs the bounce. Keep the whole pitch in view and raise the phone; full balls and yorkers often have no visible bounce."
        case .ballOutOfFrame: "Keep the whole pitch in view; raise the phone or move it back."
        case .tooFewFrames: "Record in Slo-mo at 240 fps, with the bowler's hand in the picture."
        case .fitFailed: "Keep the phone still on a tripod, and film in good light so the ball stands out."
        case .rangeTooWide: "Raise the phone (2–2.5 m) and tap the stumps and creases carefully at both ends."
        case .noCalibration: "After recording, tap the stumps and crease ends at both ends."
        case .calibrationFailed: "Tap the stumps and creases again, with both ends in view and the phone still."
        case .lowFPS: "Record in Slo-mo at 240 fps."
        case .ballNotFound: "Film from behind the bowler with the phone still, and the ball in view from the hand to the bounce."
        case .phoneMoved: "Weigh the tripod down, and recalibrate in live mode as soon as it says the phone moved."
        case .notMeasured: "Film from behind the bowler at 240 fps with both ends in view."
        }
    }
}
