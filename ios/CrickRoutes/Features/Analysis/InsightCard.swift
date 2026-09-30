import SwiftUI
import CRDomain
import CRDesign

/// Observation → why it may matter → what to try, always with its evidence.
struct InsightCard: View {
    let insight: PatternInsight
    /// The drill behind "Try this". `nil` hides the drill button.
    var drill: Drill? = nil
    /// Made by the simulated engine: the badge and a "Simulated" tag say so.
    var simulated = false
    let onWatch: () -> Void
    var onDrill: (Drill) -> Void = { _ in }
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isFocus: Bool { insight.kind == .focusArea }
    private var tint: Color { isFocus ? CRColor.warning : CRColor.Contact.middled }

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRAdaptiveStack {
                CRMicroLabel(isFocus ? "Focus area" : "Strength", color: tint)
                Spacer(minLength: 0)
                CRFitRow(spacing: CRSpacing.xxs) {
                    ConfidenceBadge(insight: insight, simulated: simulated)
                    if simulated { CRSimulatedTag() }
                }
            }
            Text(insight.title).font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
            Text(insight.observation).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if expanded {
                VStack(alignment: .leading, spacing: CRSpacing.s) {
                    block("What it suggests", insight.interpretation)
                    block("Why it may matter", insight.impact)
                    block("Try this", insight.recommendation)
                    if let drill {
                        Button { onDrill(drill) } label: {
                            Label("Drill: \(drill.title)", systemImage: "figure.cricket")
                                .font(CRFont.callout.weight(.semibold))
                                .foregroundStyle(CRColor.textPrimary)
                                .padding(.horizontal, 14).frame(minHeight: 44)
                                .overlay(Capsule().stroke(CRColor.surfaceStroke, lineWidth: 1))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens the full drill")
                    }
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }

            CRAdaptiveStack {
                Button(action: onWatch) {
                    Label("Watch the \(insight.evidenceDeliveryIds.count) balls", systemImage: "play.rectangle.on.rectangle")
                }
                .buttonStyle(CRSecondaryButtonStyle())
                Spacer(minLength: 0)
                Button {
                    withAnimation(CRMotion.sheet) { expanded.toggle() }
                } label: {
                    Label(expanded ? "Less" : "Why & drill", systemImage: expanded ? "chevron.up" : "chevron.down")
                        .font(CRFont.caption)
                        .foregroundStyle(CRColor.textSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(expanded ? "Show less" : "Why it matters and a drill")
                .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            }
        }
        .crCard()
    }

    private func block(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            CRMicroLabel(title)
            Text(text).font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
