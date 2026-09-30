import SwiftUI
import CRContract
import CRDomain
import CRScoring
import CRDesign

/// Video sessions linked to one player (via "Who's batting?"), evaluated for the profile.
struct PlayerTechniqueData {
    /// Linked, analysed sessions, newest first.
    var sessions: [SessionSummary] = []
    /// Up to three measured skills from the newest session.
    var latestHighlights: [SkillMetricResult] = []
    var latestIsSimulated = false
    /// Trends for the highlighted skills that were measured in two or more sessions.
    var trends: [SkillTrend] = []
    /// `false` when the metrics config couldn't be read.
    var available = true

    static func load(env: AppEnvironment, playerID: PlayerID) async -> PlayerTechniqueData {
        let summaries = (try? await env.sessions.sessions()) ?? []
        let linked = SessionLinks.sessions(for: playerID.rawValue, in: summaries.map(MeProgressData.linkable))
        let byID = Dictionary(summaries.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var data = PlayerTechniqueData(sessions: linked.compactMap { byID[$0.id] })
        guard !data.sessions.isEmpty else { return data }
        guard let config = MeProgressData.metricsConfig else { data.available = false; return data }

        let evaluator = SkillMetricEvaluator(config: config, zones: env.zones)
        var snapshots: [ProgressSnapshot] = []
        for (i, s) in data.sessions.enumerated() {
            guard let result = try? await env.sessions.result(for: s.id) else { continue }
            let outcomes = evaluator.evaluate(result)
            if i == 0 {
                data.latestHighlights = SkillHighlights.top(outcomes)
                data.latestIsSimulated = result.engine.isSimulated
            }
            let session = ProgressSession(id: s.id, date: s.date, title: s.title,
                                          isSimulated: result.engine.isSimulated, isExample: false)
            snapshots.append(ProgressSnapshot(session: session, metrics: outcomes, insights: []))
        }
        // Someone's profile, so "the first … session" rather than "your".
        let highlighted = data.latestHighlights.map(\.metricId)
        data.trends = ProgressBuilder.trends(from: snapshots, metrics: config.metrics, perspective: .neutral)
            .filter { highlighted.contains($0.metricId) && $0.points.count > 1 }
            .sorted { highlighted.firstIndex(of: $0.metricId)! < highlighted.firstIndex(of: $1.metricId)! }
            .prefix(2).map { $0 }
        return data
    }
}

/// "Technique (video analysis)" on the player profile: sessions linked to this player, the newest
/// one's strongest measured skills, and small trends when there's more than one session.
struct PlayerTechniqueSection: View {
    let player: ScoringPlayer
    @Environment(AppEnvironment.self) private var env
    @State private var data: PlayerTechniqueData?

    var body: some View {
        Group {
            if let data {
                if data.sessions.isEmpty {
                    emptyState
                } else {
                    VStack(alignment: .leading, spacing: CRSpacing.s) {
                        summaryCard(data)
                        ForEach(data.trends) { SkillTrendCard(trend: $0) }
                        sessionsList(data.sessions)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(CRSpacing.l).crCard()
            }
        }
        .task(id: env.sessionsVersion) { data = await PlayerTechniqueData.load(env: env, playerID: player.id) }
    }

    private var firstName: String { player.name.split(separator: " ").first.map(String.init) ?? player.name }

    private func header(sample: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Technique (video)").font(CRFont.title2).foregroundStyle(CRColor.textPrimary).accessibilityAddTraits(.isHeader)
            Spacer()
            if let sample { Text(sample).font(CRFont.caption).foregroundStyle(CRColor.textSecondary) }
        }
    }

    private func summaryCard(_ data: PlayerTechniqueData) -> some View {
        let latest = data.sessions[0]
        return VStack(alignment: .leading, spacing: CRSpacing.s) {
            header(sample: StatText.plural(data.sessions.count, "video session", "video sessions"))
            HStack(alignment: .firstTextBaseline) {
                CRMicroLabel("Latest · \(latest.date.formatted(.dateTime.day().month()))")
                Spacer()
                if data.latestIsSimulated { CRSimulatedTag() }
            }
            if !data.available {
                Text("Skill definitions couldn't be loaded, so no skills are shown.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            } else if data.latestHighlights.isEmpty {
                Text("The latest session didn't have enough clear balls to measure a skill.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: CRSpacing.xs) {
                    ForEach(data.latestHighlights) { HighlightRow(result: $0, simulated: data.latestIsSimulated) }
                }
                Text("Top measured skills in that session, out of 100. Each uses only that session's balls.")
                    .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            NavigationLink(value: SessionRoute(id: latest.id)) {
                Label("Open latest analysis", systemImage: "play.rectangle")
            }
            .buttonStyle(CRSecondaryButtonStyle())
        }
        .crCard()
    }

    private func sessionsList(_ sessions: [SessionSummary]) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel("Video sessions")
                .padding(.top, CRSpacing.xs)
            ForEach(sessions) { SessionRow(session: $0, showsBatter: false) }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            header(sample: nil)
            HStack(alignment: .top, spacing: CRSpacing.s) {
                Image(systemName: "video.badge.waveform")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(CRColor.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(CRColor.turf, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("No video sessions linked yet").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    Text("Analyse a video and pick \(player.name) under \"Who's batting?\". Their footwork, contact and other skills will show here next to their match stats.")
                        .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            Button { env.startAnalysis(batterID: player.id.rawValue) } label: {
                Label("Analyse a video of \(firstName)", systemImage: "video.badge.plus")
            }
            .buttonStyle(CRSecondaryButtonStyle())
        }
        .crCard()
    }
}

/// One skill: name, score, and the sample and confidence behind it.
private struct HighlightRow: View {
    let result: SkillMetricResult
    let simulated: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(result.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    .accessibilitySortPriority(3)
                ConfidenceBadge(metric: result, simulated: simulated)
                    .accessibilitySortPriority(1)
            }
            Spacer()
            if case .score(let score) = result.value {
                Text("\(score)").crNumberFont(22, weight: .bold).foregroundStyle(CRColor.textPrimary)
                    .accessibilityLabel("\(score) out of 100")
                    .accessibilitySortPriority(2)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
    }
}
