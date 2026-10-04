import SwiftUI
import CRContract
import CRDomain
import CRDesign

/// One skill: its number (or spread), how sure we are, how it was worked out, and what to do next.
struct MetricCard: View {
    let metric: SkillMetricResult
    let drill: Drill?
    /// Made by the simulated engine: the badge and a "Simulated" tag say so.
    var simulated = false
    var initiallyExpanded = false
    let onWatch: () -> Void
    let onDrill: (Drill) -> Void
    /// "How accurate is this?" for the badge (on-device results only; nil shows no card).
    var accuracyLines: [String]? = nil

    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRAdaptiveStack {
                CRMicroLabel(metric.category)
                Spacer(minLength: 0)
                CRFitRow(spacing: CRSpacing.xxs) {
                    ConfidenceBadge(metric: metric, simulated: simulated)
                        .accuracy(accuracyLines)
                    if simulated { CRSimulatedTag() }
                }
            }

            switch metric.value {
            case .score(let score):
                CRAdaptiveStack(alignment: .top, spacing: CRSpacing.m) {
                    VStack(alignment: .leading, spacing: CRSpacing.xs) {
                        Text(metric.title).font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        observation
                    }
                    Spacer(minLength: 0)
                    ScoreRing(score: score, faded: metric.confidence == .low)
                        .accessibilityLabel("\(metric.title): \(score) out of 100")
                }
            case .distribution(let buckets):
                Text(metric.title).font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                DistributionBar(buckets: buckets, faded: metric.confidence == .low)
                observation
            }

            if expanded {
                VStack(alignment: .leading, spacing: 3) {
                    CRMicroLabel("How it's calculated")
                    Text(metric.howCalculated).font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }

            Button {
                withAnimation(CRMotion.animation(CRMotion.sheet, reduceMotion: reduceMotion)) { expanded.toggle() }
            } label: {
                Label(expanded ? "Hide the calculation" : "How it's calculated",
                      systemImage: expanded ? "chevron.up" : "function")
                    .font(CRFont.caption)
                    .foregroundStyle(CRColor.textSecondary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(expanded ? "" : "Shows the numbers behind this skill")

            ViewThatFits(in: .horizontal) {
                HStack(spacing: CRSpacing.s) { actions }
                VStack(alignment: .leading, spacing: CRSpacing.xs) { actions }
            }
        }
        .crCard()
        .onAppear { if initiallyExpanded { expanded = true } }
    }

    private var observation: some View {
        Text(metric.observation).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var actions: some View {
        Button(action: onWatch) {
            Label("Watch the \(metric.evidenceDeliveryIds.count) balls", systemImage: "play.rectangle.on.rectangle")
                .lineLimit(1)
        }
        .buttonStyle(CRSecondaryButtonStyle())
        .accessibilityHint(metric.evidenceTitle)
        if let drill {
            Button { onDrill(drill) } label: {
                Label(drill.title, systemImage: "figure.cricket")
                    .font(CRFont.caption.weight(.semibold))
                    .foregroundStyle(CRColor.textPrimary)
                    .lineLimit(1)
                    .padding(.horizontal, 12).frame(minHeight: 44)
                    .overlay(Capsule().stroke(CRColor.surfaceStroke, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Drill: \(drill.title)")
        }
    }
}

/// 0–100 as a ring. Neutral chalk, not a traffic light: the number is a description, not a verdict.
/// Low confidence draws the ring dashed and faded, matching the pitch map's hollow markers.
struct ScoreRing: View {
    let score: Int
    var faded = false
    var size: CGFloat = 68

    var body: some View {
        ZStack {
            Circle().stroke(CRColor.surfaceStroke, lineWidth: 6)
            Circle()
                .trim(from: 0, to: CGFloat(score) / 100)
                .stroke(CRColor.textPrimary.opacity(faded ? 0.5 : 0.9),
                        style: StrokeStyle(lineWidth: 6, lineCap: .round, dash: faded ? [3, 5] : []))
                .rotationEffect(.degrees(-90))
            VStack(spacing: -2) {
                Text("\(score)").crNumberFont(22, weight: .bold).foregroundStyle(CRColor.textPrimary)
                Text("/100").font(CRFont.micro).foregroundStyle(CRColor.textSecondary)
            }
            // The ring is a fixed-size graphic; its label stops growing where it would spill out.
            .dynamicTypeSize(...DynamicTypeSize.large)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(score) out of 100")
    }
}

/// Off / straight / leg spread. Segments are told apart by position and label, not colour alone.
struct DistributionBar: View {
    let buckets: [DirectionShare]
    var faded = false

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            GeometryReader { geo in
                let gaps = CGFloat(max(0, buckets.filter { $0.count > 0 }.count - 1)) * 3
                HStack(spacing: 3) {
                    ForEach(buckets.filter { $0.count > 0 }) { b in
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(CRColor.textPrimary.opacity((faded ? 0.5 : 1) * Self.weight(b.direction)))
                            .frame(width: max(4, (geo.size.width - gaps) * b.share))
                    }
                }
            }
            .frame(height: 14)

            HStack(alignment: .top) {
                ForEach(buckets) { b in
                    VStack(alignment: b.direction == .leg ? .trailing : (b.direction == .off ? .leading : .center), spacing: 1) {
                        Text("\(b.percent)%").crNumberFont(20, weight: .bold).foregroundStyle(CRColor.textPrimary)
                        Text(b.direction.title).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        Text(detail(b)).font(CRFont.micro).foregroundStyle(CRColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity,
                           alignment: b.direction == .leg ? .trailing : (b.direction == .off ? .leading : .center))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(buckets.map { "\($0.direction.title) \($0.percent) percent, \($0.count) shots" }.joined(separator: ". "))
    }

    private static func weight(_ d: ScoringDirection) -> Double {
        switch d {
        case .off: 0.85
        case .straight: 0.55
        case .leg: 0.3
        }
    }

    private func detail(_ b: DirectionShare) -> String {
        let shots = "\(b.count) \(b.count == 1 ? "shot" : "shots")"
        guard let runs = b.labelledRuns else { return shots }
        return "\(shots) · \(runs) \(runs == 1 ? "run" : "runs")"
    }
}

/// A skill we can't honestly score from this session, and how to change that.
struct UnmeasuredMetricCard: View {
    let title: String
    let category: String
    let outcome: SkillMetricOutcome
    let config: MetricsConfig
    var simulated = false

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRAdaptiveStack {
                CRMicroLabel(category)
                Spacer(minLength: 0)
                // Too few balls is still "not measurable" for this session: no number either way.
                ConfidenceBadge.notMeasurable(simulated: simulated)
            }
            Text(title).font(CRFont.headline).foregroundStyle(CRColor.textSecondary)
            if case .insufficientSample = outcome {
                Label("Not enough balls", systemImage: "hourglass")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            Text(explanation).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if !hints.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    CRMicroLabel("How to unlock it")
                    ForEach(hints, id: \.self) { hint in
                        Label { Text(hint) } icon: { Image(systemName: "arrow.forward.circle") }
                            .font(CRFont.callout)
                            .foregroundStyle(CRColor.textPrimary.opacity(0.8))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(CRSpacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CRColor.surface.opacity(0.45), in: RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous)
            .strokeBorder(CRColor.surfaceStroke, style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
        .accessibilityElement(children: .contain)
    }

    private var missing: Set<AnalysisRequirement> {
        switch outcome {
        case .notMeasurable(_, let m), .insufficientSample(_, _, _, let m): m
        default: []
        }
    }

    /// Stable order so the text doesn't reshuffle between renders.
    private var orderedMissing: [AnalysisRequirement] {
        AnalysisRequirement.allCases.filter(missing.contains)
    }

    private var explanation: String {
        let names = ListFormatter.localizedString(byJoining: orderedMissing.map(\.userFacingName))
        switch outcome {
        case .notMeasurable:
            return "This needs \(names), which couldn't be measured reliably from this video. We'd rather show nothing than guess."
        case .insufficientSample(_, let have, let need, _):
            let base = "Only \(have) \(have == 1 ? "ball" : "balls") could be counted. We need at least \(need) before giving a number."
            return orderedMissing.isEmpty ? base + " Record a longer session." : base + " Other balls were missing \(names)."
        default:
            return ""
        }
    }

    private var hints: [String] {
        orderedMissing.compactMap(config.hint(for:))
    }
}
