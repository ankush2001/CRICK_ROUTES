import SwiftUI
import PhotosUI
import AVKit
import CRContract
import CRDomain
import CRDesign
import CRCamera

// MARK: - Step 2: pick or record

struct SourceStep: View {
    @Bindable var flow: NewAnalysisFlow
    @State private var pickerItem: PhotosPickerItem?
    @State private var recording = false
    @State private var recordingLive = false
    @State private var showingGuide = false
    @State private var importingFromCamera = false
    @State private var pickingFile = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.l) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Add your batting video").font(CRFont.title).foregroundStyle(CRColor.textPrimary)
                    Text("A whole net session works best — we'll find each ball.").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                }

                ChecklistCard(checklist: $flow.checklist)

                Button { recording = true } label: {
                    SourceCard(title: "Record with Capture Coach", subtitle: "Framing guides and slow-mo settings for the best analysis.",
                               symbol: "video.fill", available: CaptureCoachView.isCameraAvailable,
                               unavailableNote: "No camera on this device")
                }
                .buttonStyle(.plain)
                .disabled(!CaptureCoachView.isCameraAvailable)

                if flow.setup.cameraPosition == .behindBowler {
                    Button { recordingLive = true } label: {
                        SourceCard(title: "Live mode (beta)", subtitle: "Speed and length after each ball while you record at 240 fps. Calibrate first; the full analysis runs when you stop.",
                                   symbol: "gauge.with.dots.needle.67percent", available: LiveCaptureController.isCameraAvailable,
                                   unavailableNote: "No camera on this device")
                    }
                    .buttonStyle(.plain)
                    .disabled(!LiveCaptureController.isCameraAvailable)
                    .accessibilityIdentifier("source.liveMode")
                }

                PhotosPicker(selection: $pickerItem, matching: .videos, preferredItemEncoding: .current) {
                    SourceCard(title: "Choose from library", subtitle: "Pick a video you've already filmed.",
                               symbol: "photo.on.rectangle", available: true)
                }
                .buttonStyle(.plain)

                Button { importingFromCamera = true } label: {
                    SourceCard(title: "Import from camera", subtitle: "An Osmo Nano or other action camera: by cable, card reader or the camera's app.",
                               symbol: "camera.on.rectangle", available: true)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("source.importFromCamera")

                if let p = flow.copyProgress {
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: p).tint(CRColor.accent)
                        Text("Copying the clip… \(Int((p * 100).rounded()))%. The original stays on the camera.")
                            .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }

                if flow.isImporting {
                    HStack(spacing: CRSpacing.s) {
                        ProgressView().tint(CRColor.accent)
                        Text("Reading video…").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    }
                }
                if let error = flow.importError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(CRFont.callout).foregroundStyle(CRColor.warning)
                }

                Button { showingGuide = true } label: {
                    Label("How to record", systemImage: "book")
                }
                .buttonStyle(CRSecondaryButtonStyle())
                .accessibilityIdentifier("source.howToRecord")
            }
            .padding(CRSpacing.m)
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let movie = try? await item.loadTransferable(type: PickedMovie.self) {
                    // Camera clips are recognised by name and metadata; anything else imports as before.
                    await flow.importCameraClip(at: movie.url, originalName: movie.originalName)
                } else {
                    flow.reportPickerFailure()
                }
                pickerItem = nil
            }
        }
        .sheet(isPresented: $showingGuide) { HowToRecordSheet() }
        .sheet(isPresented: $importingFromCamera) {
            CameraImportSheet(pickFiles: { importingFromCamera = false; pickingFile = true },
                              pickPhotos: $pickerItem)
                .presentationDetents([.medium, .large])
        }
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.movie]) { result in
            if case .success(let url) = result { Task { await flow.importFromFiles(url) } }
        }
        .fullScreenCover(isPresented: $recordingLive) {
            LiveModeScreen(setup: flow.setup, zones: flow.zones) { outcome in
                recordingLive = false
                if let outcome { Task { await flow.finishLive(outcome) } }
            }
        }
        .fullScreenCover(isPresented: $recording) {
            CaptureCoachView(cameraPosition: flow.setup.cameraPosition) { url in
                recording = false
                if let url { Task { await flow.importVideo(at: url, origin: .recorded) } }
            }
        }
    }

}

private struct SourceCard: View {
    let title: String
    let subtitle: String
    let symbol: String
    let available: Bool
    var unavailableNote: String?

    var body: some View {
        HStack(spacing: CRSpacing.m) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(available ? CRColor.onAccent : CRColor.textTertiary)
                .frame(width: 52, height: 52)
                .background(available ? CRColor.accent : CRColor.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(CRFont.headline).foregroundStyle(available ? CRColor.textPrimary : CRColor.textTertiary)
                Text(available ? subtitle : (unavailableNote ?? subtitle)).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(CRColor.textTertiary)
        }
        .crCard()
    }
}

// MARK: - Step 3: preview & quality check

struct PreviewStep: View {
    let flow: NewAnalysisFlow
    @State private var player: AVPlayer?
    @State private var calibrating: CalibrationModel?

    var body: some View {
        if let video = flow.video {
            ScrollView {
                VStack(alignment: .leading, spacing: CRSpacing.l) {
                    VideoPlayer(player: player)
                        .aspectRatio(video.metadata.isPortrait ? 9 / 16 : 16 / 9, contentMode: .fit)
                        .frame(maxHeight: 420)
                        .background(Color.black)
                        .clipShape(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
                        .overlay {
                            if player == nil, let thumb = video.thumbnail {
                                Image(uiImage: thumb).resizable().scaledToFit()
                                    .clipShape(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
                            }
                        }

                    HStack(spacing: CRSpacing.l) {
                        CRStat(video.metadata.durationText, label: "length", size: 24)
                        CRStat("\(Int(video.metadata.fps.rounded()))", label: "fps", size: 24)
                        CRStat(video.metadata.resolutionText, label: "quality", size: 24)
                        CRStat(video.metadata.sizeText, label: "size", size: 24)
                    }

                    if let camera = video.camera, camera.camera != .unknown {
                        CameraClipRows(camera: camera, onChangeSlowMotion: { flow.changeSlowMotion() },
                                       onLens: { flow.setLensMode($0) })
                    }

                    VStack(alignment: .leading, spacing: CRSpacing.s) {
                        CRMicroLabel("What this video can tell us")
                        ForEach(video.report.issues) { issue in
                            IssueRow(issue: issue)
                        }
                    }

                    VStack(spacing: CRSpacing.s) {
                        if video.report.canAnalyse, flow.needsCalibration {
                            // Pitch map: tap-to-calibrate on a still from this video, then analyse.
                            Button { player?.pause(); calibrating = flow.makeCalibrationModel() } label: {
                                Label("Next: calibrate the pitch", systemImage: "scope")
                            }
                            .buttonStyle(CRPrimaryButtonStyle())
                            .accessibilityIdentifier("preview.calibrate")
                            Text("Tap the stumps and creases at both ends so length can be measured. You can skip it.")
                                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button("Choose a different video") { flow.discardVideo() }
                                .buttonStyle(CRSecondaryButtonStyle())
                        } else if video.report.canAnalyse {
                            Button { flow.startPipeline() } label: {
                                Label("Analyse", systemImage: "sparkles")
                            }
                            .buttonStyle(CRPrimaryButtonStyle())
                            Button("Choose a different video") { flow.discardVideo() }
                                .buttonStyle(CRSecondaryButtonStyle())
                        } else {
                            Button { flow.discardVideo() } label: {
                                Label("Choose a different video", systemImage: "photo.on.rectangle")
                            }
                            .buttonStyle(CRPrimaryButtonStyle())
                        }
                    }
                    .padding(.bottom, CRSpacing.xxl)
                }
                .padding(CRSpacing.m)
            }
            .onAppear { player = AVPlayer(url: video.url) }
            .onDisappear { player?.pause() }
            .fullScreenCover(item: $calibrating) { model in
                CalibrationScreen(model: model) { outcome in
                    calibrating = nil
                    if let outcome { flow.finishCalibration(outcome) }
                }
            }
        }
    }
}

private struct IssueRow: View {
    let issue: VideoQualityIssue

    var body: some View {
        HStack(alignment: .top, spacing: CRSpacing.s) {
            Image(systemName: symbol).foregroundStyle(tint).font(.system(size: 17, weight: .semibold)).frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(issue.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text(issue.detail).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .crCard(padding: CRSpacing.s)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch issue.severity {
        case .info: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .blocking: "xmark.octagon.fill"
        }
    }

    private var tint: Color {
        switch issue.severity {
        case .info: CRColor.Contact.middled
        case .warning: CRColor.warning
        case .blocking: CRColor.Contact.beaten
        }
    }
}

// MARK: - Step 4: save + analysis pipeline (all on this phone; nothing is uploaded)

struct PipelineStep: View {
    let flow: NewAnalysisFlow
    let openSession: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.l) {
                header
                VStack(spacing: 0) {
                    row(title: uploadTitle, state: uploadRowState, detail: uploadDetail, progress: uploadFraction)
                    ForEach(AnalysisStage.allCases, id: \.self) { stage in
                        row(title: stage.message.replacingOccurrences(of: "…", with: ""), state: state(of: stage), detail: nil, progress: nil)
                    }
                }
                .crCard(padding: CRSpacing.s)

                if let r = flow.reconciliation { LiveReconciliationCard(reconciliation: r) }
                photosCopyNote
                footer
            }
            .padding(CRSpacing.m)
        }
    }

    // MARK: Header / footer

    /// "Also save new recordings to Photos" (Me › Settings): what happened to the Photos copy.
    @ViewBuilder private var photosCopyNote: some View {
        switch flow.photosCopy {
        case .none: EmptyView()
        case .saving:
            Label("Saving a copy to Photos…", systemImage: "photo.on.rectangle")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
        case .saved:
            Label("A copy is also in Photos.", systemImage: "checkmark.circle")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .accessibilityIdentifier("pipeline.photosSaved")
        case .failed(let error):
            Label("\(error.title): the copy in Photos wasn't made. Your video is safe in the app, and you can save it later from the analysis menu.", systemImage: "exclamationmark.triangle")
                .font(CRFont.caption).foregroundStyle(CRColor.warning)
        }
    }

    @ViewBuilder private var header: some View {
        switch (flow.upload, flow.analysis) {
        case (.failed(let error), _):
            titleBlock("Interrupted", Self.interruptedMessage(error), symbol: "exclamationmark.triangle.fill", tint: CRColor.warning)
        case (_, .failed(let message)):
            titleBlock("Analysis stopped", message, symbol: "exclamationmark.triangle.fill", tint: CRColor.warning)
        case (_, .finished(let result)):
            finishedHeader(result)
        default:
            VStack(alignment: .leading, spacing: CRSpacing.s) {
                titleBlock("Analysing on this phone", "Keep the app open. This usually takes under a minute.", symbol: nil, tint: CRColor.accent)
                if flow.engineChoice == .simulated {
                    HStack(alignment: .top, spacing: CRSpacing.xs) {
                        CRSimulatedTag()
                        Text("The simulated engine shows example deliveries, not ones measured from your video.")
                            .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    /// The video step never sends anything anywhere, so an interruption is never "offline".
    static func interruptedMessage(_ error: UploadError) -> String {
        switch error {
        case .networkUnavailable:
            "Saving your video was interrupted. It's safe on this phone. Retry, or start over if it keeps happening."
        case .fileMissing, .rejected:
            error.message
        }
    }

    @ViewBuilder private var footer: some View {
        switch (flow.upload, flow.analysis) {
        case (.failed, _), (_, .failed):
            VStack(spacing: CRSpacing.s) {
                Button { flow.retry() } label: { Label("Retry", systemImage: "arrow.clockwise") }
                    .buttonStyle(CRPrimaryButtonStyle())
                Button("Start over") { flow.startOver() }.buttonStyle(CRSecondaryButtonStyle())
            }
        case (_, .finished(let result)):
            VStack(spacing: CRSpacing.s) {
                if result.status != .failed {
                    Button { openSession(result.sessionId) } label: { Label("Open analysis", systemImage: "chart.dots.scatter") }
                        .buttonStyle(CRPrimaryButtonStyle())
                }
                Button("Analyse another video") { flow.startOver() }.buttonStyle(CRSecondaryButtonStyle())
            }
        default:
            Button("Cancel") { flow.cancel(); flow.back() }
                .buttonStyle(CRSecondaryButtonStyle())
                .frame(maxWidth: .infinity)
        }
    }

    private func finishedHeader(_ r: AnalysisResult) -> some View {
        let ok = r.status == .completed
        let failed = r.status == .failed
        let text: String = switch r.status {
        case .completed: "\(r.deliveries.count) deliveries found."
        case .insufficientData: r.warnings.first { $0.code == .insufficientDeliveries }?.message ?? "Not enough deliveries to find patterns."
        case .lowConfidence: "\(r.deliveries.count) deliveries found, but the video limits how sure we can be."
        case .partiallyAnalyzed: "\(r.deliveries.count) deliveries found. Some measurements weren't possible."
        case .failed: [r.failure?.message, r.failure?.recovery].compactMap { $0 }.joined(separator: " ")
        default: ""
        }
        return VStack(alignment: .leading, spacing: CRSpacing.s) {
            titleBlock(failed ? "Couldn't analyse" : "Analysis ready", text,
                       symbol: ok ? "checkmark.circle.fill" : (failed ? "xmark.octagon.fill" : "exclamationmark.circle.fill"),
                       tint: ok ? CRColor.Contact.middled : (failed ? CRColor.Contact.beaten : CRColor.warning))
            if !failed {
                ConfidenceBadge(session: r)
            }
            if r.engine.isSimulated {
                HStack(alignment: .top, spacing: CRSpacing.xs) {
                    CRSimulatedTag()
                    Text("Your video is real; the deliveries and insights are simulated for this demo and don't describe your batting yet.")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
            } else if AnalysisEngineChoice.isOnDevice(r.engine) {
                HStack(alignment: .top, spacing: CRSpacing.xs) {
                    OnDeviceBetaTag()
                    Text(failed
                         ? "Nothing was measured, and nothing was made up."
                         : "Measured from your body movement on this phone. The ball isn't tracked yet, and accuracy hasn't been checked against labelled clips.")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
            }
        }
    }

    private func titleBlock(_ title: String, _ subtitle: String, symbol: String?, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: CRSpacing.xs) {
                if let symbol { Image(systemName: symbol).foregroundStyle(tint) }
                Text(title).font(CRFont.title).foregroundStyle(CRColor.textPrimary)
            }
            Text(subtitle).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Rows

    enum RowState { case pending, active, done, failed }

    private func row(title: String, state: RowState, detail: String?, progress: Double?) -> some View {
        HStack(spacing: CRSpacing.s) {
            ZStack {
                switch state {
                case .pending: Circle().stroke(CRColor.surfaceStroke, lineWidth: 2)
                case .active:
                    if let progress {
                        Circle().stroke(CRColor.surfaceStroke, lineWidth: 3)
                        Circle().trim(from: 0, to: progress).stroke(CRColor.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    } else {
                        ProgressView().controlSize(.small).tint(CRColor.accent)
                    }
                case .done: Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(CRColor.accent)
                case .failed: Image(systemName: "exclamationmark.circle.fill").font(.system(size: 22)).foregroundStyle(CRColor.warning)
                }
            }
            .frame(width: 24, height: 24)
            .animation(CRMotion.select, value: progress)

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(CRFont.body)
                    .foregroundStyle(state == .pending ? CRColor.textTertiary : CRColor.textPrimary)
                if let detail { Text(detail).font(CRFont.caption).foregroundStyle(CRColor.textSecondary).monospacedDigit() }
            }
            Spacer()
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityValue(accessibilityValue(state))
    }

    private func accessibilityValue(_ s: RowState) -> String {
        switch s { case .pending: "Waiting"; case .active: "In progress"; case .done: "Done"; case .failed: "Failed" }
    }

    /// The simulated `VideoUploader` step: the video is kept in the app, not sent anywhere.
    static let saveStepTitle = "Saving video on this phone"
    private var uploadTitle: String { Self.saveStepTitle }

    private var uploadRowState: RowState {
        switch flow.upload {
        case .idle: .pending
        case .running: .active
        case .failed: .failed
        case .done: .done
        }
    }

    private var uploadFraction: Double? {
        if case .running(let p) = flow.upload { return p.fraction }
        return nil
    }

    private var uploadDetail: String? {
        switch flow.upload {
        case .running(let p):
            switch p.phase {
            case .preparing: return "Starting…"
            case .finalizing: return "Finishing up…"
            default: return "\(Int(p.fraction * 100))%"
            }
        case .failed: return "Interrupted"
        default: return nil
        }
    }

    private func state(of stage: AnalysisStage) -> RowState {
        switch flow.analysis {
        case .idle: return .pending
        case .failed: return .failed
        case .finished(let r):
            // A failed result stops after detection; later stages never ran.
            if r.status == .failed { return stage <= .detectingDeliveries ? (stage == .detectingDeliveries ? .failed : .done) : .pending }
            return .done
        case .running(let p):
            guard let current = p.stage else { return .pending }
            return stage < current ? .done : (stage == current ? .active : .pending)
        }
    }
}

/// After live mode: how the full analysis compares with what was shown after each ball. The full
/// analysis is the one kept; a ball whose value changed is marked "updated" with the new value.
struct LiveReconciliationCard: View {
    let reconciliation: LiveReconciliation

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            HStack(spacing: CRSpacing.xs) {
                Text("Live vs full analysis").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                BetaChip()
            }
            let confirmed = reconciliation.rows.filter { !$0.isUpdated }.count
            Text("\(confirmed) of \(reconciliation.rows.count) live \(reconciliation.rows.count == 1 ? "ball" : "balls") confirmed. The full analysis is the one kept.")
                .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(reconciliation.updated) { row in
                Label(LiveReconciliation.text(row), systemImage: "arrow.triangle.2.circlepath")
                    .font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if reconciliation.postOnlyBallCount > 0 {
                Text("The full analysis found \(reconciliation.postOnlyBallCount) more \(reconciliation.postOnlyBallCount == 1 ? "ball" : "balls") than live mode showed.")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
        }
        .crCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("pipeline.liveReconciliation")
    }
}
