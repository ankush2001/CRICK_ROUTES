import SwiftUI
import CRDomain
import CRDesign

/// Observation → why it may matter → what to try, always with its evidence.
struct InsightCard: View {
    let insight: PatternInsight
    /// The drill behind "Try this". `nil` hides the drill button.
    var drill: Drill? = nil
    let onWatch: () -> Void
    var onDrill: (Drill) -> Void = { _ in }
    @State private var expanded = false

    private var isFocus: Bool { insight.kind == .focusArea }
    private var tint: Color { isFocus ? CRColor.warning : CRColor.Contact.middled }

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            HStack {
                CRMicroLabel(isFocus ? "Focus area" : "Strength", color: tint)
                Spacer()
                CRConfidencePill(.init(insight.confidence), detail: "\(insight.confidence.rawValue.capitalized) · \(insight.stats.sampleSize) balls")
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
                                .padding(.horizontal, 14).frame(minHeight: 40)
                                .overlay(Capsule().stroke(CRColor.surfaceStroke, lineWidth: 1))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens the full drill")
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            HStack {
                Button(action: onWatch) {
                    Label("Watch the \(insight.evidenceDeliveryIds.count) balls", systemImage: "play.rectangle.on.rectangle")
                }
                .buttonStyle(CRSecondaryButtonStyle())
                Spacer()
                Button {
                    withAnimation(CRMotion.sheet) { expanded.toggle() }
                } label: {
                    Label(expanded ? "Less" : "Why & drill", systemImage: expanded ? "chevron.up" : "chevron.down")
                        .font(CRFont.caption)
                        .foregroundStyle(CRColor.textSecondary)
                }
                .buttonStyle(.plain)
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
