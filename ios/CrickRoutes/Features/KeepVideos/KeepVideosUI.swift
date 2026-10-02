import SwiftUI
import UIKit
import CRContract
import CRDesign

// MARK: - Save to Photos

/// One "Save to Photos" at a time, with its progress and outcome. Owned by the screen that shows it.
@Observable
final class PhotoSaveJob {
    enum State: Equatable {
        case idle
        /// Photos gives no progress for one video, so the UI shows the size and an indeterminate spinner.
        case saving(bytes: Int64?)
        case saved
        case failed(SaveToPhotosError)
    }

    private(set) var state: State = .idle
    @ObservationIgnored private let saver: any PhotoLibrarySaving

    init(saver: any PhotoLibrarySaving = PhotoSavers.shared) { self.saver = saver }

    var isSaving: Bool { if case .saving = state { true } else { false } }

    func start(videoURL: URL?) {
        guard !isSaving else { return }
        guard let videoURL else { state = .failed(.missingVideo); return }
        state = .saving(bytes: SessionExport.size(of: videoURL))
        Task {
            do throws(SaveToPhotosError) {
                try await SaveToPhotos(saver: saver).save(videoAt: videoURL)
                state = .saved
            } catch {
                state = .failed(error)
            }
        }
    }

    func dismiss() { if !isSaving { state = .idle } }
}

/// Shows a saving banner while a `PhotoSaveJob` runs, then a confirmation or a friendly error.
struct PhotoSaveFeedback: ViewModifier {
    let job: PhotoSaveJob
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if case .saving(let bytes) = job.state {
                    HStack(spacing: CRSpacing.s) {
                        ProgressView().tint(CRColor.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(bytes.map { "Saving \(SaveToPhotosError.bytes($0)) to Photos…" } ?? "Saving to Photos…")
                                .font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                            if let bytes, bytes >= 200_000_000 {
                                Text("Big videos can take a minute. You can keep using the app.")
                                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                            }
                        }
                    }
                    .padding(CRSpacing.m)
                    .crGlass(in: RoundedRectangle(cornerRadius: 16))
                    .padding(CRSpacing.m)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("photos.saving")
                }
            }
            .alert(alertTitle, isPresented: Binding(get: { alertShown }, set: { if !$0 { job.dismiss() } })) {
                if case .failed(let error) = job.state, error.offersSettings,
                   let url = URL(string: UIApplication.openSettingsURLString) {
                    Button("Open Settings") { openURL(url); job.dismiss() }
                }
                Button("OK", role: .cancel) { job.dismiss() }
            } message: {
                Text(alertMessage)
            }
    }

    private var alertShown: Bool {
        switch job.state {
        case .saved, .failed: true
        default: false
        }
    }

    private var alertTitle: String {
        switch job.state {
        case .saved: "Saved to Photos"
        case .failed(let error): error.title
        default: ""
        }
    }

    private var alertMessage: String {
        switch job.state {
        case .saved: "The video is now in your Photos library too. The app keeps its own copy."
        case .failed(let error): error.message
        default: ""
        }
    }
}

extension View {
    func photoSaveFeedback(_ job: PhotoSaveJob) -> some View { modifier(PhotoSaveFeedback(job: job)) }
}

// MARK: - The session menu (analysis screen)

/// The analysis screen's "…" menu: Save video to Photos (only when there's a video) and Export session.
struct SessionKeepMenu: View {
    let hasVideo: Bool
    let onSaveToPhotos: () -> Void
    let onExport: () -> Void

    var body: some View {
        Menu {
            if hasVideo {
                Button(action: onSaveToPhotos) { Label("Save video to Photos", systemImage: "square.and.arrow.down") }
                    .accessibilityIdentifier("analysis.saveToPhotos")
            }
            Button(action: onExport) { Label("Export session…", systemImage: "square.and.arrow.up") }
                .accessibilityIdentifier("analysis.export")
        } label: {
            Label("Session options", systemImage: "ellipsis.circle")
        }
        .accessibilityIdentifier("analysis.menu")
    }
}

extension SessionExport.Input {
    /// A session the user made on this phone.
    init(record: SessionRecord, store: LocalSessionStore) {
        let video = store.videoURL(for: record)
        self.init(sessionId: record.id,
                  title: record.result.map(FixtureSessionRepository.title(for:)) ?? "Your video",
                  createdAt: record.createdAt, result: record.result,
                  videoURL: FileManager.default.fileExists(atPath: video.path) ? video : nil,
                  isExample: false)
    }

    /// Any session the analysis screen can open, including bundled examples.
    init(result: AnalysisResult, env: AppEnvironment) {
        if let record = env.store.record(result.sessionId) {
            self.init(record: record, store: env.store)
            self.result = result
        } else {
            self.init(sessionId: result.sessionId, title: FixtureSessionRepository.title(for: result),
                      createdAt: result.createdAt, result: result,
                      videoURL: env.sessions.videoURL(for: result.sessionId), isExample: true)
        }
    }
}

// MARK: - Export session

/// Choose what goes in the package, then share it with the system share sheet (AirDrop, Save to Files…).
struct ExportSessionSheet: View {
    let input: SessionExport.Input
    @Environment(\.dismiss) private var dismiss
    @State private var contents: SessionExport.Contents
    @State private var package: SharedPackage?
    @State private var building = false
    @State private var error: String?

    private let videoBytes: Int64?

    init(input: SessionExport.Input) {
        self.input = input
        let bytes = SessionExport.size(of: input.videoURL)
        self.videoBytes = bytes
        _contents = State(initialValue: bytes == nil ? .dataOnly : .withVideo)
    }

    struct SharedPackage: Identifiable {
        let url: URL
        var id: String { url.path }
    }

    var body: some View {
        NavigationStack {
            List {
                if let videoBytes {
                    Section {
                        Picker("What to export", selection: $contents) {
                            Text("Video and data · \(SaveToPhotosError.bytes(videoBytes))").tag(SessionExport.Contents.withVideo)
                                .accessibilityIdentifier("export.withVideo")
                            Text("Data only (no video)").tag(SessionExport.Contents.dataOnly)
                                .accessibilityIdentifier("export.dataOnly")
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: {
                        Text("What to export")
                    } footer: {
                        if videoBytes >= SessionExport.largeVideoBytes {
                            Text("This video is big. AirDrop and saving to Files can take several minutes and need the same space again on the other device. Choose Data only to send just the analysis.")
                        }
                    }
                }

                Section("What's inside") {
                    if contents == .withVideo, let url = input.videoURL {
                        item("video.\(url.pathExtension.lowercased())", "The original video", "film")
                    } else {
                        item("No video", input.isExample ? "Example sessions don't have one" : (input.videoURL == nil ? "This session's video isn't on this phone" : "The video stays in the app"), "video.slash")
                    }
                    if let result = input.result {
                        item(SessionExport.analysisFileName, "The analysis result (contract format), from the \(SessionExport.engineLabel(result.engine)) engine", "curlybraces")
                    }
                    item(SessionExport.readmeFileName, "What's inside and which engine made it", "doc.text")
                    if let result = input.result {
                        engineNote(result.engine)
                    }
                }

                Section {
                    Button {
                        share()
                    } label: {
                        HStack {
                            Label("Share…", systemImage: "square.and.arrow.up")
                            Spacer()
                            if building { ProgressView() }
                        }
                    }
                    .disabled(building)
                    .accessibilityIdentifier("export.share")
                } footer: {
                    Text(error ?? "AirDrop it to a Mac, or choose Save to Files. The app keeps its own copy.")
                        .foregroundStyle(error == nil ? CRColor.textSecondary : CRColor.warning)
                }
            }
            .scrollContentBackground(.hidden)
            .background(CRColor.background)
            .navigationTitle("Export session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
            .sheet(item: $package) { package in
                ExportActivitySheet(items: [package.url]) { completed in
                    self.package = nil
                    if completed { dismiss() }
                }
                .ignoresSafeArea()
            }
        }
    }

    private func item(_ name: String, _ detail: String, _ symbol: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text(detail).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
        } icon: {
            Image(systemName: symbol).foregroundStyle(CRColor.accent)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func engineNote(_ engine: EngineInfo) -> some View {
        if engine.isSimulated {
            HStack(alignment: .top, spacing: CRSpacing.xs) {
                CRSimulatedTag()
                Text("The README says clearly that this analysis is simulated example data, not measured from the video.")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
        } else if AnalysisEngineChoice.isOnDevice(engine) {
            HStack(alignment: .top, spacing: CRSpacing.xs) {
                OnDeviceBetaTag()
                Text("The README says this was measured on the phone by a beta engine whose accuracy hasn't been checked yet.")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
        }
    }

    private func share() {
        building = true
        error = nil
        let input = input, contents = contents
        Task {
            let built = await Task.detached(priority: .userInitiated) { () -> Result<URL, Error> in
                let parent = SessionExport.exportsFolder
                try? FileManager.default.removeItem(at: parent)
                return Result { try SessionExport.build(input, contents: contents, in: parent) }
            }.value
            building = false
            switch built {
            case .success(let url): package = SharedPackage(url: url)
            case .failure(let e):
                let mapped = SaveToPhotosError(e)
                error = if case .notEnoughSpace = mapped {
                    "There isn't enough space on this phone to prepare the export. Free up space, or choose Data only."
                } else {
                    "The export couldn't be prepared. Your session is safe in the app. Try again."
                }
            }
        }
    }
}

/// `UIActivityViewController` for the exported folder.
struct ExportActivitySheet: UIViewControllerRepresentable {
    let items: [Any]
    let onFinish: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in onFinish(completed) }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
