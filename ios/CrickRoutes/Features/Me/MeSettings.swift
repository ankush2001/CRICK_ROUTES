import SwiftUI
import CRContract
import CRDomain
import CRDesign

/// Settings: analysis defaults, videos and storage, privacy, about.
struct MeSettingsScreen: View {
    let profileStore: MeProfileStore
    @Environment(AppEnvironment.self) private var env
    @AppStorage(SessionSetup.defaultBattingHandKey) private var defaultHand: String = BattingHand.right.rawValue
    @AppStorage(AnalysisEngineChoice.key) private var engineChoice: String = AnalysisEngineChoice.default.rawValue
    @AppStorage(KeepVideosSettings.autoSaveRecordingsKey) private var autoSavePhotos = false
    @State private var totalBytes: Int64 = 0
    @State private var videoCount = 0
    @State private var confirmReset = false
    @State private var showWelcome = false

    var body: some View {
        List {
            Section("Account") {
                NavigationLink(value: MeRoute.account) {
                    if let account = env.auth.currentAccount {
                        HStack(spacing: CRSpacing.s) {
                            AccountAvatar(account, size: 28)
                            LabeledContent(account.displayName, value: "Signed in")
                        }
                    } else {
                        LabeledContent("Guest", value: "Sign in or create")
                    }
                }
            }

            Section {
                Picker("New analyses start as", selection: $defaultHand) {
                    Text("Right-handed").tag(BattingHand.right.rawValue)
                    Text("Left-handed").tag(BattingHand.left.rawValue)
                }
            } header: {
                Text("Analysis")
            } footer: {
                Text("The batting hand already picked when you set up a new analysis. You can still change it per session.")
            }

            Section {
                Picker("Analysis engine", selection: $engineChoice) {
                    ForEach(AnalysisEngineChoice.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .accessibilityIdentifier("settings.engine")
            } footer: {
                Text(engineChoice == AnalysisEngineChoice.onDevice.rawValue
                     ? "New analyses track your body on this phone: first movement, stride, head stability and balance, each with how sure it is. Filmed from behind the bowler with the pitch calibrated, they also estimate each ball's length and its speed as a likely range (both beta). Line isn't measured yet. Accuracy is still being checked."
                     : "New analyses use example data, not your video. Choose On-device (beta) to measure your own movement.")
            }

            Section {
                Label("On this phone, inside the app; not in iCloud backup", systemImage: "iphone")
                    .font(CRFont.callout)
                    .accessibilityIdentifier("settings.videosWhere")
                NavigationLink(value: MeRoute.videos) {
                    LabeledContent("My videos", value: "\(videoCount)")
                }
                .accessibilityIdentifier("settings.myVideos")
                LabeledContent("Storage used", value: ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file))
            } header: {
                Text("Videos and storage")
            } footer: {
                Text("Deleting the app deletes your videos. To keep one, open My videos and tap Save to Photos, or export the session.")
            }

            Section {
                Toggle("Also save new recordings to Photos", isOn: $autoSavePhotos)
                    .accessibilityIdentifier("settings.autoSavePhotos")
            } footer: {
                Text(KeepVideosSettings.storageNote)
            }

            CameraLinkSettingsSection()

            Section {
                NavigationLink {
                    MeBackupsScreen()
                } label: {
                    Label("Backups", systemImage: "externaldrive")
                }
                .accessibilityIdentifier("settings.backups")
            } header: {
                Text("Teams and matches")
            } footer: {
                Text("Automatic backups of your teams, players and matches, kept on this phone only.")
            }

            Section("Privacy") {
                Label("Your videos stay on this phone. Analysis runs here, and nothing is uploaded.", systemImage: "lock.shield")
                Label("Your profile, sessions and matches are stored only in this app. Deleting the app deletes them.", systemImage: "iphone")
                Label("Accounts are local to this phone. No email or phone number is needed, and none is sent anywhere.", systemImage: "person.crop.circle.badge.checkmark")
                Label("Videos are excluded from iCloud backups because they're large.", systemImage: "icloud.slash")
            }
            .font(CRFont.callout)

            Section("Help") {
                NavigationLink {
                    HowToRecordGuide()
                } label: {
                    Label("How to record", systemImage: "video.badge.checkmark")
                }
                .accessibilityIdentifier("settings.howToRecord")
                NavigationLink {
                    OurPromiseScreen()
                } label: {
                    Label("Our promise", systemImage: "hand.raised")
                }
                .accessibilityIdentifier("settings.ourPromise")
                Button {
                    showWelcome = true
                } label: {
                    Label(WelcomeText.replay, systemImage: "sparkles.rectangle.stack")
                }
                .accessibilityIdentifier("settings.showWelcome")
            }

            Section("About") {
                LabeledContent("Version", value: Self.version)
                CRAdaptiveStack {
                    Text("Analysis runs on this iPhone (beta); example sessions use simulated data")
                    Spacer(minLength: 0)
                    CRSimulatedTag()
                }
                Text("Example sessions, and analyses made with the simulated engine, come from example data, not from your video. On-device (beta) analyses are measured from your video on this phone.")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }

            if profileStore.profile != nil {
                Section {
                    Button("Reset profile", role: .destructive) { confirmReset = true }
                } footer: {
                    Text("Clears your name, level and \"This is me\" link. Videos, matches and players are kept.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(CRColor.background)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showWelcome) {
            WelcomePager.replay { showWelcome = false }
        }
        .confirmationDialog("Reset your profile?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset profile", role: .destructive) { profileStore.reset() }
        }
        .task(id: env.sessionsVersion) { refresh() }
    }

    private func refresh() {
        videoCount = env.store.all().count
        totalBytes = env.store.totalStorageBytes()
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}

/// The user's own sessions with their size, each deletable, plus "delete all".
struct MeVideosScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var records: [SessionRecord] = []
    @State private var sizes: [String: Int64] = [:]
    @State private var unreadable = 0
    @State private var pendingDelete: SessionRecord?
    @State private var confirmDeleteAll = false
    @State private var photoJob = PhotoSaveJob()
    @State private var exporting: SessionExport.Input?

    var body: some View {
        List {
            if unreadable > 0 {
                UnreadableSessionsBanner(count: unreadable)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
            if records.isEmpty {
                ContentUnavailableView("No videos of yours", systemImage: "video.slash",
                                       description: Text("Videos you analyse appear here. The bundled examples use no space you can free."))
                    .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(records) { rec in
                        row(rec)
                            .swipeActions(edge: .leading) {
                                Button { saveToPhotos(rec) } label: { Label("Save to Photos", systemImage: "square.and.arrow.down") }
                                    .tint(CRColor.accent)
                            }
                            .swipeActions {
                                // No destructive role: that removes the row before the user confirms.
                                Button { pendingDelete = rec } label: { Label("Delete", systemImage: "trash") }
                                    .tint(CRColor.Contact.beaten)
                            }
                            .contextMenu {
                                Button { saveToPhotos(rec) } label: { Label("Save to Photos", systemImage: "square.and.arrow.down") }
                                Button { exporting = SessionExport.Input(record: rec, store: env.store) } label: {
                                    Label("Export session…", systemImage: "square.and.arrow.up")
                                }
                                Button(role: .destructive) { pendingDelete = rec } label: { Label("Delete…", systemImage: "trash") }
                            }
                    }
                } footer: {
                    Text("Tap the download button to save a video to Photos; the app keeps its copy too. Touch and hold a video to export it, or swipe left to delete it. Deleting removes the video file and its analysis from this phone.")
                }
                Section {
                    Button(role: .destructive) { confirmDeleteAll = true } label: {
                        Label("Delete all my videos and analyses", systemImage: "trash")
                            .foregroundStyle(CRColor.Contact.beaten)
                    }
                } footer: {
                    Text("Bundled examples, players and scored matches are not affected.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(CRColor.background)
        .navigationTitle("My videos")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !records.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Text(ByteCountFormatter.string(fromByteCount: sizes.values.reduce(0, +), countStyle: .file))
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
            }
        }
        .confirmationDialog(pendingDelete.map { "Delete \"\(title($0))\" from \($0.createdAt.formatted(date: .abbreviated, time: .shortened))?" } ?? "",
                            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible, presenting: pendingDelete) { rec in
            Button("Delete video and analysis", role: .destructive) { delete([rec.id]) }
        } message: { _ in
            Text("This can't be undone.")
        }
        .confirmationDialog("Delete all \(records.count) of your videos and their analyses?",
                            isPresented: $confirmDeleteAll, titleVisibility: .visible) {
            Button("Delete all (\(ByteCountFormatter.string(fromByteCount: sizes.values.reduce(0, +), countStyle: .file)))", role: .destructive) {
                env.store.deleteAll()
                env.sessionsDidChange()
                reload()
            }
        } message: {
            Text("This can't be undone. The bundled examples stay.")
        }
        .task(id: env.sessionsVersion) { reload() }
        .sheet(item: $exporting) { ExportSessionSheet(input: $0) }
        .photoSaveFeedback(photoJob)
    }

    private func saveToPhotos(_ rec: SessionRecord) {
        photoJob.start(videoURL: SessionExport.Input(record: rec, store: env.store).videoURL)
    }

    private func row(_ rec: SessionRecord) -> some View {
        HStack(spacing: CRSpacing.s) {
            rowSummary(rec)
            Button { saveToPhotos(rec) } label: {
                Image(systemName: "square.and.arrow.down")
                    .font(.body.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(CRColor.accent)
            .disabled(photoJob.isSaving)
            .accessibilityLabel("Save to Photos")
            .accessibilityIdentifier("videos.saveToPhotos")
        }
    }

    private func rowSummary(_ rec: SessionRecord) -> some View {
        HStack(spacing: CRSpacing.s) {
            Image(systemName: rec.stage == .done ? "video.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(rec.stage == .done ? CRColor.accent : CRColor.warning)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title(rec)).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text("\(rec.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(status(rec))")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            Spacer()
            Text(ByteCountFormatter.string(fromByteCount: sizes[rec.id] ?? 0, countStyle: .file))
                .font(CRFont.caption.monospacedDigit()).foregroundStyle(CRColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Export session") { exporting = SessionExport.Input(record: rec, store: env.store) }
        .accessibilityAction(named: "Delete") { pendingDelete = rec }
    }

    private func title(_ rec: SessionRecord) -> String {
        rec.result.map(FixtureSessionRepository.title(for:)) ?? "Your video"
    }

    private func status(_ rec: SessionRecord) -> String {
        switch rec.stage {
        case .done: rec.result.map { "\($0.deliveries.count) balls" } ?? "Analysed"
        case .uploading: "Saving didn't finish"
        case .analysing: "Analysis didn't finish"
        case .failed: "Analysis failed"
        }
    }

    private func delete(_ ids: [String]) {
        ids.forEach(env.store.delete)
        env.sessionsDidChange()
        reload()
    }

    private func reload() {
        #if DEBUG
        KeepVideosDebug.seedIfAsked(store: env.store)
        #endif
        records = env.store.all()
        unreadable = env.store.unreadableCount()
        sizes = Dictionary(uniqueKeysWithValues: records.map { ($0.id, env.store.storageBytes(for: $0)) })
    }
}
