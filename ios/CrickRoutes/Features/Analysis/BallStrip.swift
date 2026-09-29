import SwiftUI
import CRDesign

/// One tick per delivery, in order. Colour/shape = contact result, height = confidence.
/// Tapping a tick cues the video; the strip follows the video while it plays.
struct BallStrip: View {
    let model: AnalysisModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 4) {
                    ForEach(model.deliveries) { d in
                        tick(d).id(d.id)
                    }
                }
                .padding(.horizontal, CRSpacing.m)
                .frame(height: 64)
            }
            .onChange(of: model.selectedID) { _, id in
                guard let id else { return }
                withAnimation(CRMotion.select) { proxy.scrollTo(id, anchor: .center) }
            }
            .onAppear { if let id = model.selectedID { proxy.scrollTo(id, anchor: .center) } }
        }
        // One adjustable element for VoiceOver rather than a tiny button per ball: swipe up or
        // down to step through deliveries (the same as the pitch map).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ball strip")
        .accessibilityValue(model.selected.map { "Ball \($0.index) of \(model.deliveries.count), \(ContactCategory($0).title)" }
                            ?? "\(model.deliveries.count) deliveries")
        .accessibilityHint("Swipe up or down to move between deliveries.")
        .accessibilityAdjustableAction { direction in
            withAnimation(CRMotion.select) { model.step(direction == .increment ? 1 : -1) }
        }
    }

    private func tick(_ d: CRContractDelivery) -> some View {
        let selected = d.id == model.selectedID
        let category = ContactCategory(d)
        let visible = model.isVisible(d)
        let height = 14 + 22 * d.overallConfidence
        return Button {
            withAnimation(CRMotion.select) { model.select(d.id) }
        } label: {
            VStack(spacing: 4) {
                Text("\(d.index)")
                    .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(selected ? CRColor.accent : CRColor.textTertiary)
                    .fixedSize()
                    .frame(width: 14)
                    .opacity(selected || d.index % 6 == 1 ? 1 : 0)
                ZStack(alignment: .bottom) {
                    // Track: a faint tint of the text colour, visible on both the dark and light background.
                    RoundedRectangle(cornerRadius: 3).fill(CRColor.textPrimary.opacity(0.08)).frame(width: 12, height: 36)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(category == .left ? AnyShapeStyle(category.color.opacity(0.35)) : AnyShapeStyle(category.color))
                        .frame(width: 12, height: height)
                }
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(CRColor.accent, lineWidth: selected ? 2 : 0).padding(-2.5))
                .opacity(visible ? 1 : 0.18)
            }
            .frame(width: selected ? 20 : 14)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ball \(d.index), \(category.title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
