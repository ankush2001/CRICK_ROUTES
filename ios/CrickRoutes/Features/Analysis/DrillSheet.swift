import SwiftUI
import CRDomain
import CRDesign

/// The full drill as a bottom sheet: why, setup, steps, target and what to watch for.
struct DrillSheet: View {
    let catalog: SkillsCatalog
    @State var drill: Drill
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: CRSpacing.l) {
                    header
                    targetRow
                    section("Setup") {
                        Text(drill.setup).font(CRFont.body).foregroundStyle(CRColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    section("Steps") { steps }
                    section("Watch for") {
                        VStack(alignment: .leading, spacing: CRSpacing.xs) {
                            ForEach(drill.track, id: \.self) { item in
                                Label { Text(item) } icon: { Image(systemName: "checkmark.circle") }
                                    .font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    section("You'll need") { tags(drill.equipment, symbol: nil) }
                    let helps = drill.improvesMetricIds.compactMap(catalog.metricTitle)
                    if !helps.isEmpty {
                        section("Helps with") { tags(helps, symbol: "chart.bar.fill") }
                    }
                    alsoTry
                }
                .padding(CRSpacing.m)
                .padding(.bottom, CRSpacing.l)
            }
            .background(CRColor.background)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.font(CRFont.headline)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(CRColor.background)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel("Drill · \(drill.focus)")
            Text(drill.title).font(CRFont.title).foregroundStyle(CRColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(drill.why).font(CRFont.body).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var targetRow: some View {
        HStack(alignment: .top, spacing: CRSpacing.l) {
            VStack(alignment: .leading, spacing: 2) {
                CRMicroLabel("Target")
                Text(drill.target).font(CRFont.number(20, weight: .bold)).foregroundStyle(CRColor.textPrimary)
            }
            if let minutes = drill.durationMinutes {
                VStack(alignment: .leading, spacing: 2) {
                    CRMicroLabel("Time")
                    Text("\(minutes) min").font(CRFont.number(20, weight: .bold)).foregroundStyle(CRColor.textPrimary)
                }
            }
            Spacer(minLength: 0)
        }
        .crCard()
        .accessibilityElement(children: .combine)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            ForEach(Array(drill.steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: CRSpacing.s) {
                    Text("\(i + 1)")
                        .font(CRFont.number(13, weight: .bold))
                        .foregroundStyle(CRColor.textPrimary)
                        .frame(width: 24, height: 24)
                        .background(CRColor.surface, in: Circle())
                        .overlay(Circle().stroke(CRColor.surfaceStroke, lineWidth: 1))
                    Text(step).font(CRFont.body).foregroundStyle(CRColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Step \(i + 1). \(step)")
            }
        }
    }

    @ViewBuilder
    private var alsoTry: some View {
        let others = catalog.drills.drills.filter {
            $0.id != drill.id && !Set($0.improvesMetricIds).isDisjoint(with: drill.improvesMetricIds)
        }
        if !others.isEmpty {
            section("Also try") {
                VStack(spacing: CRSpacing.xs) {
                    ForEach(others.prefix(3)) { other in
                        Button { drill = other } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(other.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                                    Text(other.focus).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(CRColor.textTertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .crCard(padding: CRSpacing.s)
                    }
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            Text(title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func tags(_ items: [String], symbol: String?) -> some View {
        // Wraps onto new lines; plain labels, not buttons.
        DrillTagLayout(spacing: CRSpacing.xs) {
            ForEach(items, id: \.self) { item in
                HStack(spacing: 5) {
                    if let symbol { Image(systemName: symbol).imageScale(.small) }
                    Text(item)
                }
                .font(CRFont.caption)
                .foregroundStyle(CRColor.textPrimary)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(CRColor.surface, in: Capsule())
                .overlay(Capsule().stroke(CRColor.surfaceStroke, lineWidth: 1))
            }
        }
    }
}

/// Minimal wrapping layout for tags.
struct DrillTagLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(proposal.width ?? .infinity, subviews)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(bounds.width, subviews) {
            var x = bounds.minX
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ maxWidth: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > maxWidth, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let r = rows.count - 1
            rows[r].width += rows[r].indices.isEmpty ? size.width : size.width + spacing
            rows[r].height = max(rows[r].height, size.height)
            rows[r].indices.append(i)
        }
        return rows
    }
}
