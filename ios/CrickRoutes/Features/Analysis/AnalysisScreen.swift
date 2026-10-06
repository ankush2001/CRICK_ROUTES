import SwiftUI
import CRContract
import CRDomain
import CRDesign

/// Loads a session, then shows the analysis (or the right state if there's nothing to show).
struct SessionAnalysisRoute: View {
    let sessionId: String
    /// A ball to start at (a linked net clip, Cycle 1 #19); the first ball when nil.
    var initialDeliveryID: String? = nil
    @Environment(AppEnvironment.self) private var env
    @State private var model: AnalysisModel?
    @State private var result: AnalysisResult?
    @State private var error: Error?
    @State private var photoJob = PhotoSaveJob()
    @State private var exporting: SessionExport.Input?

    var body: some View {
        Group {
            if let model {
                AnalysisScreen(model: model)
            } else if let result, result.status == .failed {
                FailedAnalysisView(result: result)
            } else if error != nil {
                ContentUnavailableView("Couldn't open this session", systemImage: "exclamationmark.triangle",
                                       description: Text("Its saved analysis couldn't be read. Go back and try again; if it keeps happening, delete the session in Me › Settings › My videos and analyse the video again."))
            } else {
                ProgressView().tint(CRColor.accent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CRColor.background)
        .toolbar {
            // Keep your videos: Save to Photos and Export session (Features/KeepVideos).
            if let current = model?.result ?? result {
                ToolbarItem(placement: .topBarTrailing) {
                    SessionKeepMenu(hasVideo: env.sessions.videoURL(for: sessionId) != nil,
                                    onSaveToPhotos: { photoJob.start(videoURL: env.sessions.videoURL(for: sessionId)) },
                                    onExport: { exporting = SessionExport.Input(result: model?.result ?? current, env: env) })
                }
            }
        }
        .sheet(item: $exporting) { ExportSessionSheet(input: $0) }
        .photoSaveFeedback(photoJob)
        .task(id: sessionId) {
            #if DEBUG
            CalibrationDebug.seedIfAsked(store: env.store)
            #endif
            do {
                let r = try await env.sessions.result(for: sessionId)
                result = r
                if AnalysisLifecycle.hasViewableResult(r.status) {
                    let playback: PlaybackController? = env.sessions.videoURL(for: sessionId).map {
                        AVPlaybackController(url: $0, duration: r.input.durationSeconds)
                    }
                    model = AnalysisModel(result: r, zones: env.zones, patterns: env.patterns, playback: playback,
                                          catalog: SkillsCatalog.bundled(zones: env.zones), repository: env.sessions)
                    if let initialDeliveryID { model?.select(initialDeliveryID) }
                }
            } catch { self.error = error }
        }
    }
}

struct AnalysisScreen: View {
    @Bindable var model: AnalysisModel
    @State private var shownDrill: Drill?
    @State private var reviewing = false

    var body: some View {
        VStack(spacing: 0) {
            VideoStage(model: model)
                .padding(.horizontal, CRSpacing.m)
                .padding(.bottom, CRSpacing.xs)
            BallStrip(model: model)

            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: CRSpacing.l) {
                    header
                    warnings
                    Picker("View", selection: $model.panel) {
                        ForEach(AnalysisModel.Panel.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    switch model.panel {
                    case .pitchMap: pitchPanel.id("map")
                    case .deliveries: DeliveryList(model: model)
                    }

                    if let d = model.selected {
                        DeliveryCard(model: model, delivery: d)
                            .transition(.opacity)
                            .id("card")
                    }
                    if let catalog = model.catalog {
                        SkillsSection(model: model, catalog: catalog,
                                      onDrill: { shownDrill = $0 },
                                      onReview: { reviewing = true })
                            .id("skills")
                    }
                    insightsSection.id("insights")
                }
                .padding(CRSpacing.m)
                .animation(CRMotion.select, value: model.selectedID)
            }
            .task { await applyLaunchOptions(proxy) }
            }
        }
        .background(CRColor.background)
        .navigationTitle(FixtureSessionRepository.title(for: model.result))
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { model.playback.pause() }
        .sheet(item: $shownDrill) { drill in
            if let catalog = model.catalog { DrillSheet(catalog: catalog, drill: drill) }
        }
        .sheet(isPresented: $reviewing) {
            ReviewDeck(model: model, startInFixMode: LaunchOptions.reviewFix)
        }
        .overlay(alignment: .bottom) {
            if let error = model.saveError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(CRFont.caption).foregroundStyle(CRColor.warning)
                    .padding(CRSpacing.s)
                    .crGlass(in: Capsule())
                    .padding(CRSpacing.m)
            }
        }
    }

    private func applyLaunchOptions(_ proxy: ScrollViewProxy) async {
        if LaunchOptions.panel == "deliveries" { model.panel = .deliveries }
        if let i = LaunchOptions.playEvidence, model.insights.indices.contains(i) {
            model.playEvidence(model.insights[i])
            try? await Task.sleep(for: .seconds(2.5))
            model.playback.pause()
        }
        if let target = LaunchOptions.scrollTo {
            try? await Task.sleep(for: .milliseconds(300))
            proxy.scrollTo(target, anchor: .top)
        }
        if let id = LaunchOptions.openDrill, let drill = model.catalog?.drill(id) {
            shownDrill = drill
        } else if LaunchOptions.openReviewDeck {
            reviewing = true
        }
    }

    // MARK: Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRAdaptiveStack(spacing: CRSpacing.xs) {
                Text(model.result.createdAt.formatted(.dateTime.weekday(.wide).day().month()))
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                Spacer(minLength: 0)
                if model.result.engine.isSimulated { CRSimulatedTag() }
                if AnalysisEngineChoice.isOnDevice(model.result.engine) { OnDeviceBetaTag() }
            }
            CRAdaptiveStack(alignment: .bottom, spacing: CRSpacing.l) {
                CRStat("\(model.deliveries.count)", label: "deliveries", size: 34)
                CRStat("\(model.result.context.bowlers.count)", label: model.result.context.bowlers.count == 1 ? "bowler" : "bowlers", size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    ConfidenceBadge(session: model.result)
                    Text("confidence for this session").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private var warnings: some View {
        // On the user's own footage, say plainly that the analysis isn't about their video.
        let hasFootage = model.playback is AVPlaybackController
        let shown = model.result.warnings.filter { $0.code != .simulatedData || hasFootage }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: CRSpacing.xs) {
                ForEach(Array(shown.enumerated()), id: \.offset) { _, w in
                    Label(w.message, systemImage: "exclamationmark.triangle.fill")
                        .font(CRFont.callout)
                        .foregroundStyle(CRColor.textPrimary)
                        .symbolRenderingMode(.multicolor)
                }
            }
            .crCard()
        }
    }

    @ViewBuilder
    private var pitchPanel: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            if model.hasPitchData {
                filterBar
                PitchMapView(model: model)
                legend
            } else if let strip = model.lengthStrip {
                LengthStripView(model: model, strip: strip)
                if let speed = model.speedSummary { SpeedSummaryView(model: model, summary: speed) }
            } else if let speed = model.speedSummary {
                SpeedSummaryView(model: model, summary: speed)
            } else {
                filterBar
                ContentUnavailableView {
                    Label("Pitch map unavailable", systemImage: "scope")
                } description: {
                    Text("Where each ball pitched couldn't be measured from this video. Calibrate the pitch or record from a fixed camera to unlock it.")
                }
                .crCard()
            }
        }
    }

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            if let evidence = model.evidence {
                HStack {
                    Label("\(evidence.deliveryIds.count) balls · \(evidence.title)", systemImage: "play.rectangle.on.rectangle")
                        .font(CRFont.caption).foregroundStyle(CRColor.accent)
                        .lineLimit(1)
                    Spacer()
                    Button("Clear") { withAnimation(CRMotion.select) { model.clearFilters() } }
                        .font(CRFont.caption.weight(.semibold))
                }
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(CRColor.accent.opacity(0.12), in: Capsule())
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: CRSpacing.xs) {
                    CRChip("All", isOn: !model.isFiltering) { withAnimation(CRMotion.select) { model.clearFilters() } }
                    ForEach(ContactCategory.allCases) { c in
                        CRChip(c.title, isOn: model.categoryFilter.contains(c), systemImage: c.symbol) {
                            withAnimation(CRMotion.select) { model.toggle(c) }
                        }
                    }
                    CRChip("Hide low confidence", isOn: model.hideLowConfidence, systemImage: "eye.slash") {
                        withAnimation(CRMotion.select) { model.hideLowConfidence.toggle() }
                    }
                }
            }
        }
    }

    private var legend: some View {
        HStack(spacing: CRSpacing.s) {
            ForEach(ContactCategory.allCases) { c in
                Label(c.title, systemImage: c.symbol).foregroundStyle(c.color)
            }
            Spacer(minLength: 0)
        }
        .font(CRFont.micro)
        .labelStyle(CompactLabelStyle())
        .overlay(alignment: .bottomTrailing) { EmptyView() }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var insightsSection: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRSectionHeader("Insights", trailing: model.insights.isEmpty ? nil : "\(model.insights.count) found")
            if model.insights.isEmpty {
                Text(noInsightsText)
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .crCard()
            } else {
                ForEach(model.insights) { insight in
                    InsightCard(insight: insight, drill: model.catalog?.drill(insight.drillId),
                                simulated: model.result.engine.isSimulated,
                                onWatch: { withAnimation(CRMotion.select) { model.playEvidence(insight) } },
                                onDrill: { shownDrill = $0 })
                }
            }
        }
    }

    private var noInsightsText: String {
        switch model.result.status {
        case .insufficientData: "Patterns need at least 12 deliveries. Record a longer session to see focus areas."
        case .lowConfidence, .partiallyAnalyzed: "This video didn't give us enough reliable data to call any patterns. We'd rather say nothing than guess."
        default: "No clear patterns this session."
        }
    }
}

private struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) { configuration.icon.imageScale(.small); configuration.title }
    }
}

/// Plain list alternative to the pitch map (also the accessible route through the data).
struct DeliveryList: View {
    let model: AnalysisModel

    var body: some View {
        let strip = model.lengthStrip
        LazyVStack(spacing: 0) {
            ForEach(model.deliveries.filter(model.isVisible)) { d in
                let c = ContactCategory(d)
                let z = model.zones(of: d)
                let length = strip?.marker(for: d.id).map { m in
                    "Length \(CalibrationCopy.metres(m.metres))\(m.zone.map { " · \(Copy.length($0))" } ?? "") · line not measured"
                }
                Button { withAnimation(CRMotion.select) { model.select(d.id) } } label: {
                    HStack(spacing: CRSpacing.s) {
                        Text("\(d.index)").crNumberFont(15, weight: .bold).frame(width: 30, alignment: .leading)
                            .foregroundStyle(d.id == model.selectedID ? CRColor.accent : CRColor.textPrimary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d.shot?.type.map { Copy.shot($0.value) } ?? "Unknown shot").font(CRFont.headline)
                            Text(z.map { "\(Copy.length($0.length)) · \(Copy.line($0.line))" } ?? length ?? "Pitch not measured")
                                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        }
                        Spacer()
                        Image(systemName: c.symbol).foregroundStyle(c.color)
                            .accessibilityLabel(c.title)
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(CRColor.textPrimary)
                Divider().overlay(CRColor.surfaceStroke)
            }
        }
        .crCard(padding: CRSpacing.s)
    }
}

struct FailedAnalysisView: View {
    let result: AnalysisResult
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ContentUnavailableView {
            Label(result.failure?.message ?? "Analysis failed", systemImage: "person.fill.questionmark")
        } description: {
            Text(result.failure?.recovery ?? "Try again with a different video.")
        } actions: {
            Button("Try another video") {
                dismiss()
                env.selectedTab = .analyse
            }
                .buttonStyle(CRPrimaryButtonStyle())
                .frame(maxWidth: 260)
        }
        .foregroundStyle(CRColor.textPrimary)
    }
}
