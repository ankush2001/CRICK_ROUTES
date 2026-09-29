import SwiftUI
import PhotosUI
import CRScoring
import CRDesign

/// Where an import landed, so the caller can open it.
enum ShareImportOutcome: Equatable {
    case team(TeamID)
    /// A read-only snapshot: open its scorecard.
    case snapshot(String)
    /// Scoring handed to this phone: open the scoring screen.
    case scoring(String)
}

/// Applies scanned payloads to this phone's stores. No UI; errors are plain sentences.
@MainActor
struct ShareImporter {
    let env: AppEnvironment

    func importTeam(_ share: TeamShare, mode: TeamShare.ImportMode) -> ShareImportOutcome {
        let store = env.scoring
        let plan = share.plan(mode, roster: store.players, teams: store.teams, newTeamID: { TeamID(ScoringStore.newID("t")) })
        for p in plan.newPlayers { store.save(p) }
        store.save(plan.team)
        return .team(plan.team.id)
    }

    /// Why a snapshot can't replace this phone's copy (nil if it can).
    func snapshotConflict(_ match: Match) -> String? {
        guard let local = env.scoring.match(match.id), env.canScore(local) else { return nil }
        return "You're scoring this match on this phone. A shared copy can't replace it; hand scoring over instead if someone else should score."
    }

    func importSnapshot(_ match: Match) -> ShareImportOutcome? {
        guard snapshotConflict(match) == nil else { return nil }
        env.scoring.save(match)
        env.matchAccess.set(.snapshot, for: match.id)
        return .snapshot(match.id)
    }

    func importHandover(_ match: Match, info: HandoverInfo) -> ShareImportOutcome {
        var match = match
        if let me = env.currentAccountID {
            match.config.ownerAccountID = match.config.ownerAccountID ?? info.fromAccountID ?? me
            match.config.scorerAccountIDs = [me]
        }
        env.scoring.save(match)
        env.matchAccess.set(.receivedHandover, for: match.id)
        return .scoring(match.id)
    }

    static func describe(_ error: Error) -> String {
        switch error as? ShareCodeError {
        case .notACrickRoutesCode: "That isn't a Crick Routes code. Scan the QR from Share in the other phone's Crick Routes."
        case .checksumMismatch: "The code didn't read cleanly. Hold the phone steady, or ask for the link and paste it."
        case .unsupportedVersion: "This code was made by a newer Crick Routes. Update the app, then scan it again."
        case .unknownKind: "This code is for something this version of Crick Routes can't import yet. Update the app."
        case let .tooLarge(length, _): "That's too long to be a Crick Routes code (\(length) characters)."
        case .malformed, .unencodable, nil: "The code is damaged or incomplete. Ask for a new one."
        }
    }
}

/// Presents `ScanShareCodeSheet` with `.sheet(item:)`.
struct ScanRequest: Identifiable {
    let id = UUID()
    var code: String?
}

/// Teams › Scan QR and Matches › Scan QR: camera, photo or paste → preview → import.
struct ScanShareCodeSheet: View {
    /// What to open after importing.
    let onImported: (ShareImportOutcome) -> Void

    /// `initialCode` (debug launches, or a code handed over by another screen) is read at once.
    init(onImported: @escaping (ShareImportOutcome) -> Void, initialCode: String? = nil) {
        self.onImported = onImported
        guard let initialCode else { return }
        do {
            _payload = State(initialValue: try ShareCode.decode(initialCode))
        } catch {
            _error = State(initialValue: ShareImporter.describe(error))
        }
    }

    enum Source: String, CaseIterable, Identifiable {
        case camera = "Camera", photo = "Photo", paste = "Paste"
        var id: String { rawValue }
    }

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var source: Source = QRCode.hasCamera ? .camera : .paste
    @State private var pasted = ""
    @State private var photo: PhotosPickerItem?
    @State private var payload: SharePayload?
    @State private var error: String?
    @State private var cameraNote: String?
    @State private var scanID = 0

    var body: some View {
        NavigationStack {
            Group {
                if let payload {
                    SharePreview(payload: payload) { outcome in
                        dismiss()
                        onImported(outcome)
                    } onRescan: {
                        self.payload = nil
                        scanID += 1
                    }
                } else {
                    reader
                }
            }
            .background(CRColor.background)
            .navigationTitle(payload == nil ? "Scan QR" : "Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.tint(CRColor.textPrimary) }
            }
        }
        .tint(CRColor.accent)
    }

    private var reader: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            Picker("Read from", selection: $source) {
                ForEach(Source.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            switch source {
            case .camera: camera
            case .photo: photoPicker
            case .paste: paste
            }

            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(CRFont.callout).foregroundStyle(CRColor.Contact.beaten)
                    .accessibilityAddTraits(.isStaticText)
            }
            Spacer(minLength: 0)
        }
        .padding(CRSpacing.m)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                    error = "That photo couldn't be opened."
                    return
                }
                let found = QRCode.messages(in: image)
                if let code = found.first(where: { $0.hasPrefix(ShareCode.prefix) }) ?? found.first { read(code) }
                else { error = "No QR code found in that photo. Crop it closer, or paste the link." }
                photo = nil
            }
        }
    }

    @ViewBuilder
    private var camera: some View {
        if QRCode.hasCamera, cameraNote == nil {
            QRScannerView(onCode: read, onUnavailable: { cameraNote = $0 })
                .id(scanID)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous).stroke(CRColor.accent.opacity(0.6), lineWidth: 2))
                .accessibilityLabel("Camera viewfinder")
                .accessibilityHint("Point it at a Crick Routes QR code")
            Text("Point the camera at the QR code on the other phone.").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
        } else {
            ContentUnavailableView {
                Label("No camera", systemImage: "camera.metering.unknown")
            } description: {
                Text(cameraNote ?? "This device has no camera. Pick a photo or screenshot of the code, or paste its link.")
            } actions: {
                Button("Use a photo") { source = .photo }
                Button("Paste a link") { source = .paste }
            }
        }
    }

    private var photoPicker: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            Text("Pick a photo or screenshot that shows the QR code.").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            PhotosPicker(selection: $photo, matching: .images) {
                Label("Choose photo", systemImage: "photo.on.rectangle")
            }
            .buttonStyle(CRPrimaryButtonStyle())
        }
    }

    private var paste: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            Text("If the other phone shared a link (crickroutes://import?…), paste it here.")
                .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            PasteButton(payloadType: String.self) { strings in
                if let s = strings.first { pasted = s; read(s) }
            }
            .labelStyle(.titleAndIcon)
            TextField("crickroutes://import?…", text: $pasted, axis: .vertical)
                .lineLimit(3...6)
                .font(.system(.footnote, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(CRSpacing.s)
                .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
            Button("Read code") { read(pasted) }
                .buttonStyle(CRSecondaryButtonStyle())
                .disabled(pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func read(_ text: String) {
        do {
            payload = try ShareCode.decode(text)
            error = nil
        } catch {
            self.error = ShareImporter.describe(error)
            scanID += 1
        }
    }
}

/// What a scanned code contains, and the choices for it.
private struct SharePreview: View {
    let payload: SharePayload
    let onImported: (ShareImportOutcome) -> Void
    let onRescan: () -> Void

    @Environment(AppEnvironment.self) private var env

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                switch payload {
                case let .team(share): team(share)
                case let .match(match): snapshot(match)
                case let .handover(match, info): handover(match, info)
                }
                Button("Scan a different code", action: onRescan)
                    .font(CRFont.callout.weight(.semibold))
                    .tint(CRColor.textSecondary)
                    .frame(maxWidth: .infinity)
            }
            .padding(CRSpacing.m)
        }
    }

    private var importer: ShareImporter { ShareImporter(env: env) }

    // MARK: Team

    private func team(_ share: TeamShare) -> some View {
        let existing = env.scoring.teams
        // Suggest the same team (shared before) or one with the same name first.
        let suggested = existing.first { $0.id == share.team.id }
            ?? existing.first { $0.name.caseInsensitiveCompare(share.team.name) == .orderedSame }
        return VStack(alignment: .leading, spacing: CRSpacing.m) {
            HStack(spacing: CRSpacing.s) {
                TeamShortBadge(team: share.team)
                Text(share.team.name).font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
            }
            VStack(alignment: .leading, spacing: 0) {
                CRMicroLabel("\(share.players.count) players · batting order")
                ForEach(Array(share.players.enumerated()), id: \.element.id) { i, p in
                    HStack(spacing: CRSpacing.s) {
                        Text("\(i + 1)").crNumberFont(14, weight: .bold).foregroundStyle(CRColor.textTertiary).frame(width: 22)
                        Text(p.name).foregroundStyle(CRColor.textPrimary)
                        Spacer()
                        Text(p.detailLine).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    }
                    .padding(.vertical, 6)
                    .accessibilityElement(children: .combine)
                }
            }
            .crCard(padding: CRSpacing.s)

            if let suggested {
                Button { onImported(importer.importTeam(share, mode: .merge(into: suggested.id))) } label: {
                    Label("Merge into \(suggested.name)", systemImage: "arrow.triangle.merge")
                }
                .buttonStyle(CRPrimaryButtonStyle())
                Text("Players already in \(suggested.name) (same name) are kept; the others are added.")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            }
            Button { onImported(importer.importTeam(share, mode: .newTeam)) } label: {
                Label("Import as a new team", systemImage: "plus")
            }
            .buttonStyle(suggestedStyle(primary: suggested == nil))
            let others = existing.filter { $0.id != suggested?.id }
            if !others.isEmpty {
                Menu {
                    ForEach(others) { t in
                        Button(t.name) { onImported(importer.importTeam(share, mode: .merge(into: t.id))) }
                    }
                } label: {
                    Label("Merge players into another team", systemImage: "person.2.badge.plus")
                        .font(CRFont.callout.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func suggestedStyle(primary: Bool) -> AdaptiveButtonStyle {
        AdaptiveButtonStyle(primary: primary)
    }

    // MARK: Matches

    private func matchSummary(_ match: Match) -> some View {
        let state = try? match.state()
        return VStack(alignment: .leading, spacing: CRSpacing.xs) {
            Text(match.title).font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
            Text("\(MatchText.format(match.config)) · \(match.config.date.formatted(date: .abbreviated, time: .omitted))")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            if let state {
                ForEach(Array(state.innings.enumerated()), id: \.offset) { _, inn in
                    Text(MatchText.scoreLine(inn, in: match)).crNumberFont(17, weight: .bold).foregroundStyle(CRColor.textPrimary)
                }
                Text(match.headline(state)).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .crCard()
        .accessibilityElement(children: .combine)
    }

    private func snapshot(_ match: Match) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            matchSummary(match)
            Label("View only: you'll see the scorecard as it was when shared. It doesn't update live.", systemImage: "eye")
                .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            if let conflict = importer.snapshotConflict(match) {
                Text(conflict).font(CRFont.callout).foregroundStyle(CRColor.warning)
            } else {
                Button {
                    if let outcome = importer.importSnapshot(match) { onImported(outcome) }
                } label: {
                    Label(env.scoring.match(match.id) == nil ? "Open scorecard" : "Update and open scorecard", systemImage: "list.bullet.rectangle")
                }
                .buttonStyle(CRPrimaryButtonStyle())
            }
        }
    }

    private func handover(_ match: Match, _ info: HandoverInfo) -> some View {
        let localBalls = env.scoring.match(match.id)?.events.count
        return VStack(alignment: .leading, spacing: CRSpacing.m) {
            matchSummary(match)
            Label("Scoring is being handed to you (\(info.issuedAt.formatted(date: .omitted, time: .shortened))).", systemImage: "arrow.left.arrow.right.circle")
                .font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
            if let localBalls, localBalls > match.events.count {
                Text("This phone's copy has more recorded events than the code. Taking over replaces it with the code's copy.")
                    .font(CRFont.callout).foregroundStyle(CRColor.warning)
            }
            Button { onImported(importer.importHandover(match, info: info)) } label: {
                Label("Take over scoring", systemImage: "pencil.circle.fill")
            }
            .buttonStyle(CRPrimaryButtonStyle())
            Text("The other phone should stop scoring now. Without a server the app can't enforce that, so agree who scores.")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
        }
    }
}

/// Primary or secondary look, picked at runtime.
struct AdaptiveButtonStyle: ButtonStyle {
    let primary: Bool
    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if primary {
            CRPrimaryButtonStyle().makeBody(configuration: configuration)
        } else {
            CRSecondaryButtonStyle().makeBody(configuration: configuration).frame(maxWidth: .infinity)
        }
    }
}
