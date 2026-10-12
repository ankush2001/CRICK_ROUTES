import SwiftUI
import CRContract
import CRDomain
import CRScoring
import CRDesign
import CRCamera

struct HomeScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var sessions: [SessionSummary] = []
    @State private var latest: AnalysisModel?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.l) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(greeting).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    Text("Your batting").font(CRFont.largeTitle).foregroundStyle(CRColor.textPrimary)
                }

                if let card = env.cameraLink.card {
                    ImportCameraCard(card: card, analyse: {
                        env.cameraLink.analyse()
                        env.selectedTab = .analyse
                    }, dismiss: { env.cameraLink.dismiss() })
                }

                if let live = env.scoring.liveMatch {
                    HomeLiveMatchCard(match: live, state: env.scoring.state(of: live), canScore: env.canScore(live)) { env.resumeScoring(live.id) }
                }

                if let latest { latestCard(latest) }

                Button { env.selectedTab = .analyse } label: {
                    Label("Start analysis", systemImage: "video.badge.plus")
                }
                .buttonStyle(CRPrimaryButtonStyle())

                if let focus = latest?.insights.first(where: { $0.kind == .focusArea }) {
                    VStack(alignment: .leading, spacing: CRSpacing.xs) {
                        CRMicroLabel("Training focus", color: CRColor.warning)
                        Text(focus.title).font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                        Text(focus.recommendation).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    }
                    .crCard()
                }

                CRSectionHeader("Recent sessions")
                VStack(spacing: CRSpacing.xs) {
                    if sessions.isEmpty {
                        Text("Your analysed sessions will show here.")
                            .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                            .crCard()
                    }
                    ForEach(sessions.prefix(4)) { SessionRow(session: $0) }
                }
            }
            .padding(CRSpacing.m)
        }
        .background(CRColor.background)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: SessionRoute.self) { SessionAnalysisRoute(sessionId: $0.id) }
        // Camera Link: new camera clips in Photos (only with the opt-in on; checked on open).
        .task { await env.cameraLink.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            Task { await env.cameraLink.refresh() }
        }
        .task(id: env.sessionsVersion) {
            sessions = (try? await env.sessions.sessions()) ?? []
            if let s = sessions.first(where: { $0.status == .completed }), s.id != latest?.result.sessionId,
               let r = try? await env.sessions.result(for: s.id) {
                latest = AnalysisModel(result: r, zones: env.zones, patterns: env.patterns)
            }
        }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        default: "Good evening"
        }
    }

    private func insightSummary(_ m: AnalysisModel) -> String {
        let focus = m.insights.filter { $0.kind == .focusArea }.count
        let strengths = m.insights.count - focus
        return "\(focus) focus \(focus == 1 ? "area" : "areas") · \(strengths) \(strengths == 1 ? "strength" : "strengths")"
    }

    private func latestCard(_ m: AnalysisModel) -> some View {
        let summary = sessions.first { $0.id == m.result.sessionId }
        return NavigationLink(value: summary.map { SessionRoute(id: $0.id) }) {
            CRAdaptiveStack(alignment: .top, spacing: CRSpacing.m) {
                VStack(alignment: .leading, spacing: CRSpacing.s) {
                    CRMicroLabel("Latest session")
                    Text(FixtureSessionRepository.title(for: m.result)).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    Text(m.result.createdAt.formatted(.dateTime.weekday(.wide).day().month()))
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    Spacer(minLength: 0)
                    CRStat("\(m.deliveries.count)", label: "deliveries analysed", size: 40)
                    Text(insightSummary(m))
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    // Inside a link, so the badge doesn't open its own explanation here.
                    CRFitRow(spacing: CRSpacing.xxs) {
                        ConfidenceBadge(session: m.result, explains: false)
                        if m.result.engine.isSimulated { CRSimulatedTag() }
                        if AnalysisEngineChoice.isOnDevice(m.result.engine) { OnDeviceBetaTag() }
                    }
                }
                PitchMapView(model: m, interactive: false, markerRadius: 3.2)
                    .frame(width: 128, height: typeSize.isAccessibilitySize ? 200 : nil)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .crCard()
        }
        .buttonStyle(.plain)
        .disabled(summary == nil)
    }
}

struct SessionRow: View {
    let session: SessionSummary
    /// Off where the batter is already known, such as on their own profile.
    var showsBatter = true
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        NavigationLink(value: SessionRoute(id: session.id)) {
            HStack(spacing: CRSpacing.s) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 40, height: 40)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    Text("\(session.date.formatted(.dateTime.day().month())) · \(detail)")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    if let batter {
                        Label(batter, systemImage: "person.fill")
                            .labelStyle(CompactLabelStyle())
                            .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                            .accessibilityLabel("Batter: \(batter)")
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(CRColor.textTertiary)
            }
            .crCard(padding: CRSpacing.s)
        }
        .buttonStyle(.plain)
    }

    /// The linked batter's name, when set and still on the roster.
    private var batter: String? {
        guard showsBatter else { return nil }
        return session.batterID.flatMap { env.scoring.player(PlayerID($0))?.name }
    }

    private var detail: String {
        (session.isDemo ? "Example · " : "") + statusDetail
    }

    private var statusDetail: String {
        switch session.status {
        case .uploaded: "Saving didn't finish"
        case .processing, .queued: "Analysis didn't finish"
        case .failed: "Analysis failed"
        case .insufficientData: "\(session.deliveryCount) balls · too few to analyse"
        case .lowConfidence: "\(session.deliveryCount) balls · low confidence"
        case .partiallyAnalyzed: "\(session.deliveryCount) balls · partial"
        default: "\(session.deliveryCount) balls"
        }
    }

    private var icon: String {
        switch session.status {
        case .failed: "exclamationmark.triangle.fill"
        case .lowConfidence, .insufficientData, .partiallyAnalyzed: "circle.lefthalf.filled"
        default: "figure.cricket"
        }
    }

    private var tint: Color {
        switch session.status {
        case .failed: CRColor.Contact.beaten
        case .lowConfidence, .insufficientData, .partiallyAnalyzed: CRColor.warning
        default: CRColor.accent
        }
    }
}

/// Icon and title with a tighter gap than the default label.
private struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}

struct SessionsScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var sessions: [SessionSummary] = []
    @State private var loaded = false
    @State private var unreadable = 0

    var body: some View {
        ScrollView {
            LazyVStack(spacing: CRSpacing.xs) {
                if unreadable > 0 { UnreadableSessionsBanner(count: unreadable) }
                if loaded && sessions.isEmpty {
                    ContentUnavailableView("No sessions yet", systemImage: "video.badge.plus",
                                           description: Text("Analyse a net session and it will be listed here."))
                }
                ForEach(sessions) { SessionRow(session: $0) }
            }
            .padding(CRSpacing.m)
        }
        .background(CRColor.background)
        .navigationTitle("Analysis history")
        .task(id: env.sessionsVersion) {
            sessions = (try? await env.sessions.sessions()) ?? []
            unreadable = env.store.unreadableCount()
            loaded = true
        }
    }
}

/// Saved sessions whose files couldn't be read (they're hidden, not deleted).
struct UnreadableSessionsBanner: View {
    let count: Int
    var body: some View {
        StatusBanner(title: "\(count) saved \(count == 1 ? "session" : "sessions") couldn't be read",
                     message: "\(count == 1 ? "It's" : "They're") hidden from your lists. The \(count == 1 ? "file stays" : "files stay") on this phone, so an update may be able to open \(count == 1 ? "it" : "them"). Your other sessions are fine.")
    }
}
