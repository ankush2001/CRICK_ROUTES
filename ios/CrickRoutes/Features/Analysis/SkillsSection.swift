import SwiftUI
import CRContract
import CRDomain
import CRDesign

/// One card per skill, each standing on its own. There is deliberately no overall score.
struct SkillsSection: View {
    let model: AnalysisModel
    let catalog: SkillsCatalog
    let onDrill: (Drill) -> Void
    let onReview: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRSectionHeader("Skills", trailing: trailing)
            reviewEntry
            if case .insufficientSession(let have, let need)? = model.skills.first {
                Text("Skills need at least \(need) deliveries and this session has \(have). Record a longer session to see them.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .crCard()
            } else {
                Text("Each skill is measured on its own, from the balls where we could see it clearly.")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                ForEach(Array(model.skills.enumerated()), id: \.offset) { _, outcome in
                    card(for: outcome)
                }
            }
        }
    }

    private var trailing: String? {
        let measured = model.skills.filter { if case .measured = $0 { true } else { false } }.count
        guard measured > 0 || model.skills.count > 1 else { return nil }
        return "\(measured) of \(catalog.config.metrics.count) measured"
    }

    @ViewBuilder
    private func card(for outcome: SkillMetricOutcome) -> some View {
        switch outcome {
        case .measured(let metric):
            MetricCard(
                metric: metric,
                drill: metric.drillIds.lazy.compactMap(catalog.drill).first,
                simulated: model.result.engine.isSimulated,
                initiallyExpanded: LaunchOptions.expandMetric == metric.metricId,
                onWatch: {
                    withAnimation(CRMotion.select) {
                        model.playEvidence(metric.evidenceDeliveryIds, title: "\(metric.title): \(metric.evidenceTitle)")
                    }
                },
                onDrill: onDrill,
                accuracyLines: AccuracyCard.metric(forSkill: metric.metricId).flatMap { AccuracyCard.lines($0, for: model.result) })
        case .notMeasurable(let id, _), .insufficientSample(let id, _, _, _):
            if let def = catalog.config.definition(id) {
                UnmeasuredMetricCard(title: def.title, category: def.category, outcome: outcome, config: catalog.config,
                                     simulated: model.result.engine.isSimulated)
            }
        case .insufficientSession:
            EmptyView()
        }
    }

    /// Entry to the Review Deck. Reviewing sharpens every number here, so it lives at the top.
    @ViewBuilder
    private var reviewEntry: some View {
        let count = model.reviewQueue.count
        if count > 0 {
            Button(action: onReview) {
                HStack(spacing: CRSpacing.s) {
                    Image(systemName: "rectangle.stack.badge.person.crop")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(CRColor.accent)
                        .frame(width: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Review \(count) \(count == 1 ? "ball" : "balls")").font(CRFont.headline)
                            .foregroundStyle(CRColor.textPrimary)
                        Text("Check what we saw and label runs. Skills and insights update as you go.")
                            .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(CRColor.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .crCard(padding: CRSpacing.s)
            .accessibilityHint("Opens a deck of balls to confirm or correct")
            .accessibilityIdentifier("skills.review")
        }
    }
}
