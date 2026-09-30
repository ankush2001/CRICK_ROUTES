import SwiftUI
import Charts
import CRContract
import CRDomain
import CRDesign

/// Evaluates every analysed session with the skill metrics and pattern rules, for the
/// progress section. The user's own sessions and the bundled examples are kept apart so a trend
/// never mixes someone else's batting with the user's.
struct MeProgressData: Equatable {
    var mine: [ProgressSnapshot] = []
    var examples: [ProgressSnapshot] = []
    var metrics: [MetricDefinition] = []
    /// `false` when the metrics config couldn't be read. The section then hides its numbers.
    var available = true
    /// The user's own sessions left out of "My sessions" because another player was batting.
    var otherBattersLeftOut = 0
    /// "My sessions" was filtered by the "This is me" player.
    var filteredByMe = false

    static let metricsConfig: MetricsConfig? = {
        do { return try BundledContract.decode(MetricsConfig.self, config: "metrics.v1") } catch {
            assertionFailure("metrics.v1.json: \(error)"); return nil
        }
    }()

    /// `meLinkedPlayerID` is the Me profile's "This is me" player. When set, "My sessions" keeps
    /// sessions batted by that player **and** sessions with no batter set: sessions recorded before
    /// batter linking existed have none, and they are almost always the user's own nets, so
    /// dropping them would erase their history. Sessions the user said were another player are
    /// left out so a teammate's video never enters their trend. See `SessionLinks.countsAsMine`.
    static func load(env: AppEnvironment, meLinkedPlayerID: String?) async -> MeProgressData {
        guard let config = metricsConfig else { return MeProgressData(available: false) }
        let evaluator = SkillMetricEvaluator(config: config, zones: env.zones)
        var data = MeProgressData(metrics: config.metrics)
        data.filteredByMe = meLinkedPlayerID != nil
        let summaries = (try? await env.sessions.sessions()) ?? []
        for s in summaries where isAnalysed(s) {
            if !s.isDemo, !SessionLinks.countsAsMine(linkable(s), meLinkedPlayerID: meLinkedPlayerID) {
                data.otherBattersLeftOut += 1
                continue
            }
            guard let result = try? await env.sessions.result(for: s.id) else { continue }
            let session = ProgressSession(id: s.id, date: s.date, title: s.title,
                                          isSimulated: result.engine.isSimulated, isExample: s.isDemo)
            let snap = ProgressSnapshot(session: session, metrics: evaluator.evaluate(result),
                                        insights: env.patterns.insights(for: result))
            if s.isDemo { data.examples.append(snap) } else { data.mine.append(snap) }
        }
        return data
    }

    static func linkable(_ s: SessionSummary) -> LinkableSession {
        LinkableSession(id: s.id, date: s.date, batterID: s.batterID, isExample: s.isDemo, isAnalysed: isAnalysed(s))
    }

    /// Sessions whose analysis finished, even if thin. Failed or unfinished ones have nothing to plot.
    static func isAnalysed(_ s: SessionSummary) -> Bool {
        switch s.status {
        case .completed, .lowConfidence, .partiallyAnalyzed, .insufficientData: s.deliveryCount > 0
        default: false
        }
    }
}

enum MeProgressScope: String, CaseIterable, Identifiable {
    case mine = "My sessions", examples = "Examples"
    var id: String { rawValue }
}

/// "Batting progress": recurring focus areas plus one small trend per skill.
struct MeProgressSection: View {
    let data: MeProgressData
    @Binding var scope: MeProgressScope
    let onAnalyse: () -> Void

    private var snapshots: [ProgressSnapshot] { scope == .mine ? data.mine : data.examples }
    private var trends: [SkillTrend] { ProgressBuilder.trends(from: snapshots, metrics: data.metrics) }
    private var recurring: [RecurringPattern] { ProgressBuilder.recurringFocusAreas(from: snapshots) }
    private var anySimulated: Bool { snapshots.contains { $0.session.isSimulated } }

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRAdaptiveStack(alignment: .firstTextBaseline) {
                CRSectionHeader("Batting progress")
                if anySimulated { CRSimulatedTag() }
            }
            Picker("Sessions", selection: $scope) {
                ForEach(MeProgressScope.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if !data.available {
                note("Skill definitions couldn't be loaded, so no progress is shown.")
            } else if snapshots.isEmpty {
                emptyState
            } else {
                intro
                if !recurring.isEmpty { RecurringFocusCard(patterns: recurring, snapshots: snapshots) }
                ForEach(trends) { SkillTrendCard(trend: $0) }
                Text("Scoring zones is a spread of shot directions rather than a score, so it has no trend line.")
                    .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
            }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 4) {
            if scope == .examples {
                Label("Example sessions bundled with the app. Not your batting.", systemImage: "info.circle")
                    .font(CRFont.caption).foregroundStyle(CRColor.simulated)
            }
            if scope == .mine, data.filteredByMe {
                Text(data.otherBattersLeftOut > 0
                     ? "Your sessions and ones with no batter set. \(data.otherBattersLeftOut) with another batter \(data.otherBattersLeftOut == 1 ? "is" : "are") left out."
                     : "Your sessions and ones with no batter set.")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("\(snapshots.count) analysed \(snapshots.count == 1 ? "session" : "sessions"). A change is only stated when the first and latest sessions each have at least medium confidence and \(ProgressRules.minimumBallsToCompare) balls.")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ConfidenceKey().padding(.top, 2)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            Image(systemName: "chart.line.uptrend.xyaxis").font(.system(size: 28)).foregroundStyle(CRColor.textTertiary)
            Text("No analysed sessions of yours yet").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
            Text("Analyse a net session and your skills will start here. After two sessions with enough clear balls you'll see how they compare.")
                .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            CRFitRow {
                Button("Analyse a video", action: onAnalyse).buttonStyle(CRSecondaryButtonStyle())
                if !data.examples.isEmpty {
                    Button("See the examples") { scope = .examples }.buttonStyle(CRSecondaryButtonStyle())
                }
            }
        }
        .crCard()
    }

    private func note(_ text: String) -> some View {
        Text(text).font(CRFont.callout).foregroundStyle(CRColor.textSecondary).crCard()
    }
}

/// Focus areas flagged in two or more sessions.
struct RecurringFocusCard: View {
    let patterns: [RecurringPattern]
    let snapshots: [ProgressSnapshot]

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRMicroLabel("Recurring focus areas", color: CRColor.warning)
            ForEach(patterns) { p in
                HStack(alignment: .top, spacing: CRSpacing.s) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .foregroundStyle(CRColor.warning).frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                        Text(p.summary).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Text("Each was flagged by the session's own evidence. Open a session's insights to watch the balls.")
                .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .crCard()
    }
}

/// One skill: the honest headline, a small chart, and what can and can't be said.
struct SkillTrendCard: View {
    let trend: SkillTrend

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            VStack(alignment: .leading, spacing: CRSpacing.xs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(trend.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    Spacer()
                    if let latest = trend.points.last {
                        Text("\(latest.score)").crNumberFont(22, weight: .bold).foregroundStyle(CRColor.textPrimary)
                            .accessibilityLabel("latest \(latest.score) out of 100")
                    }
                }
                Text(trend.headline).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            // The latest number's own badge; a skill never measured shows "Not measurable".
            CRFitRow(spacing: CRSpacing.xxs) {
                if let latest = trend.points.last {
                    ConfidenceBadge(point: latest)
                    if latest.session.isSimulated { CRSimulatedTag() }
                } else {
                    ConfidenceBadge.notMeasurable()
                }
            }
            if !trend.points.isEmpty { chart }
            Text(trend.detail).font(CRFont.caption).foregroundStyle(detailColor)
                .fixedSize(horizontal: false, vertical: true)
        }
        .crCard()
    }

    private var detailColor: Color {
        if case .notComparable = trend.verdict { return CRColor.warning }
        return CRColor.textSecondary
    }

    private var chart: some View {
        Chart(Array(trend.points.enumerated()), id: \.element.id) { i, p in
            if trend.points.count > 1 {
                LineMark(x: .value("Session", i), y: .value("Score", p.score))
                    .foregroundStyle(CRColor.textSecondary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
            }
            PointMark(x: .value("Session", i), y: .value("Score", p.score))
                .symbol {
                    let size = 7 + min(CGFloat(p.sampleSize), 40) / 5
                    Group {
                        if p.confidence == .low {
                            Circle().stroke(CRColor.warning, lineWidth: 1.5)
                        } else {
                            Circle().fill(p.confidence == .high ? CRColor.textPrimary : CRColor.textSecondary)
                        }
                    }
                    .frame(width: size, height: size)
                }
                .accessibilityLabel(p.session.date.formatted(.dateTime.day().month()))
                .accessibilityValue("\(p.score), \(p.sampleSize) balls, \(p.confidence.rawValue.lowercased()) confidence")
        }
        .chartYScale(domain: 0...100)
        .chartXScale(domain: -0.5...(Double(max(trend.points.count, 2)) - 0.5))
        .chartYAxis { AxisMarks(values: [0, 50, 100]) { AxisGridLine().foregroundStyle(CRColor.surfaceStroke); AxisValueLabel() } }
        .chartXAxis {
            AxisMarks(values: Array(trend.points.indices)) { value in
                if let i = value.as(Int.self), trend.points.indices.contains(i) {
                    AxisValueLabel {
                        VStack(spacing: 0) {
                            Text(label(trend.points[i])).font(CRFont.micro)
                            Text("n=\(trend.points[i].sampleSize)").font(CRFont.micro)
                                .foregroundStyle(CRColor.textSecondary)
                        }
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(height: 120)
        .padding(.top, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(trend.title) by session")
        .accessibilityChartDescriptor(SeriesChartDescriptor(
            title: "\(trend.title) by session",
            summary: trend.headline,
            xTitle: "Session", yTitle: "Score out of 100", yRange: 0...100,
            points: trend.points.map { p in
                .init(label: p.session.date.formatted(.dateTime.day().month()), value: Double(p.score),
                      detail: "\(p.sampleSize) balls, \(p.confidence.rawValue.lowercased()) confidence")
            }))
    }

    private func label(_ p: SkillPoint) -> String {
        p.session.date.formatted(.dateTime.day().month(.abbreviated))
    }
}

/// Key for the progress chart markers.
struct ConfidenceKey: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            CRFitRow(spacing: CRSpacing.s) { items }
            Text("Bigger dot = more balls").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Filled dots are high or medium confidence; hollow dots are low confidence. Bigger dots use more balls.")
    }

    @ViewBuilder private var items: some View {
        item(Circle().fill(CRColor.textPrimary), "High")
        item(Circle().fill(CRColor.textSecondary), "Medium")
        item(Circle().stroke(CRColor.warning, lineWidth: 1.5), "Low confidence")
    }

    private func item(_ shape: some View, _ text: String) -> some View {
        HStack(spacing: 4) {
            shape.frame(width: 8, height: 8)
            Text(text).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
        }
    }
}
