import SwiftUI
import PhotosUI
import CRContract
import CRDesign
import CRCamera

// Camera Link phase 1 screens (docs/CAMERA_LINK.md §7). Brand names only describe compatibility;
// no camera maker's logos or product photos (SF Symbols only).

/// "Import from camera": the routes that work for the Osmo Nano, which has no control API.
struct CameraImportSheet: View {
    let pickFiles: () -> Void
    @Binding var pickPhotos: PhotosPickerItem?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button(action: pickFiles) {
                        CameraRouteRow("Files: cable or card reader", "Vision Dock → USB-C → iPhone, or the dock's microSD card in a reader. Fastest, and keeps the original file.",
                              symbol: "cable.connector")
                    }
                    .accessibilityIdentifier("cameraImport.files")
                    PhotosPicker(selection: $pickPhotos, matching: .videos, preferredItemEncoding: .current) {
                        CameraRouteRow("Photos", "After downloading with the camera's app (DJI Mimo) or importing to Photos.",
                              symbol: "photo.on.rectangle")
                    }
                    .onChange(of: pickPhotos) { _, item in if item != nil { dismiss() } }
                } footer: {
                    Text("We copy the clip into Crick Routes; the original stays where it is. Film in Slow Motion 1080p 8× with the Standard (Dewarp) view for the best pitch map.")
                }
            }
            .navigationTitle("Import from camera")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

}

private struct CameraRouteRow: View {
    let title: String, detail: String, symbol: String
    init(_ title: String, _ detail: String, symbol: String) { self.title = title; self.detail = detail; self.symbol = symbol }

    var body: some View {
        HStack(alignment: .top, spacing: CRSpacing.s) {
            Image(systemName: symbol).foregroundStyle(CRColor.accent).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text(detail).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// The one question: "Was this filmed in slow motion?" Remembered per camera.
struct SlowMotionPrompt: View {
    let question: NewAnalysisFlow.SlowMotionQuestion
    let answer: (SlowMotionAnswer) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                Text("Was this filmed in slow motion?").font(CRFont.title).foregroundStyle(CRColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("This \(question.cameraName) clip plays at \(Int(question.fileFPS.rounded())) fps. Slow-motion clips are saved slowed down, so we need the real speed to time the ball. We'll remember your answer for this camera.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(SlowMotionAnswer.allCases) { a in
                    Button { answer(a) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.title).font(CRFont.headline)
                            Text(detail(a)).font(CRFont.caption)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(CRSecondaryButtonStyle())
                    .accessibilityIdentifier("slowmo.\(a.rawValue)")
                }
            }
            .padding(CRSpacing.m)
        }
    }

    private func detail(_ a: SlowMotionAnswer) -> String {
        let fps = Int(question.fileFPS.rounded())
        switch a {
        case .eightTimes: return "Recorded at \(fps * 8) fps (the Osmo Nano's 1080p slow motion)"
        case .fourTimes: return "Recorded at \(fps * 4) fps"
        case .normal: return "Recorded at \(fps) fps"
        case .notSure: return "We'll treat it as normal speed. The pitch map then needs a slow-motion clip."
        }
    }
}

/// The check screen's camera rows: capture rate (with "Change") and the lens note.
struct CameraClipRows: View {
    let camera: CapturedClipInfo
    let onChangeSlowMotion: () -> Void
    let onLens: (LensMode) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRMicroLabel("Camera")
            HStack(alignment: .top, spacing: CRSpacing.s) {
                Image(systemName: "camera").foregroundStyle(CRColor.accent).frame(width: 24).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(camera.summary).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                        .accessibilityIdentifier("camera.summary")
                    if let why = camera.rateExplanation {
                        Text(why).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    }
                }
                Spacer(minLength: 0)
                if camera.camera.isDJI {
                    Button("Change", action: onChangeSlowMotion).font(CRFont.callout)
                        .accessibilityLabel("Change slow motion")
                }
            }
            .crCard(padding: CRSpacing.s)

            if camera.camera.isActionCamera {
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    HStack {
                        Text("Field of view").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                        Spacer()
                        Menu {
                            Picker("Field of view", selection: Binding(get: { camera.lensMode }, set: onLens)) {
                                Text("Standard (Dewarp)").tag(LensMode.standard)
                                Text("Wide").tag(LensMode.wide)
                                Text("Not sure").tag(LensMode.unknown)
                            }
                        } label: {
                            Text(lensTitle).font(CRFont.callout).foregroundStyle(CRColor.accent)
                        }
                    }
                    if let note = camera.lensNote {
                        Label(note, systemImage: "exclamationmark.triangle.fill")
                            .font(CRFont.caption).foregroundStyle(CRColor.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .crCard(padding: CRSpacing.s)
            }
        }
    }

    private var lensTitle: String {
        switch camera.lensMode {
        case .standard: "Standard (Dewarp)"
        case .wide: "Wide"
        default: "Not sure"
        }
    }
}

/// Home's dismissible card: "New Osmo Nano clip — analyse?".
struct ImportCameraCard: View {
    let card: ImportCard
    let analyse: () -> Void
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            HStack(alignment: .top) {
                Label(card.title, systemImage: "camera.on.rectangle")
                    .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(action: dismiss) { Image(systemName: "xmark").foregroundStyle(CRColor.textTertiary) }
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Dismiss")
                    .accessibilityIdentifier("cameraCard.dismiss")
            }
            Text(card.newest.createdAt.formatted(date: .abbreviated, time: .shortened) + " · " + card.newest.fileName)
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            Button("Analyse", action: analyse)
                .buttonStyle(CRPrimaryButtonStyle())
                .accessibilityIdentifier("cameraCard.analyse")
        }
        .crCard()
    }
}

/// Me › Settings › Cameras: the opt-in for the import card.
struct CameraLinkSettingsSection: View {
    @Environment(AppEnvironment.self) private var env
    @State private var on = false
    @State private var deniedNote: String?

    var body: some View {
        Section {
            Toggle("Look for new camera clips", isOn: Binding(get: { on }, set: { newValue in
                on = newValue
                Task {
                    deniedNote = await env.cameraLink.setLookForNewClips(newValue)
                    on = env.cameraLink.lookForNewClips
                }
            }))
            .accessibilityIdentifier("settings.lookForCameraClips")
            if let deniedNote {
                Text(deniedNote).font(CRFont.caption).foregroundStyle(CRColor.warning)
            }
        } header: {
            Text("Cameras")
        } footer: {
            Text(CameraLinkSettings.photosNote)
        }
        .onAppear { on = env.cameraLink.lookForNewClips }
    }
}
