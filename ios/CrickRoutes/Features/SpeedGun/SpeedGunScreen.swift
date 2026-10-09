import SwiftUI
import CRContract
import CRDomain
import CRScoring
import CRDesign

/// Speed gun (beta), full screen: the quick setup card, then live mode with the bowler's HUD, then
/// the spell summary. Opened from Analyse and from a bowler's player profile.
struct SpeedGunScreen: View {
    /// The player whose profile opened it (else the Me profile's player).
    var bowlerID: String? = nil
    let onClose: () -> Void
    @Environment(AppEnvironment.self) private var env
    @State private var model: SpeedGunModel?

    var body: some View {
        Group {
            if let model {
                switch model.stage {
                case .setup:
                    NavigationStack { SpeedGunSetupView(model: model, onClose: onClose) }
                case .live:
                    LiveModeScreen(setup: model.flow.setup, zones: model.zones, speedGun: model.options, demo: SpeedGunDebug.demo) { outcome in
                        if let outcome { Task { await model.finishLive(outcome) } } else { model.cancelLive() }
                    }
                case .summary:
                    NavigationStack { SpeedGunSummaryView(model: model, onClose: onClose) }
                }
            } else {
                CRColor.background.ignoresSafeArea()
            }
        }
        .tint(CRColor.accent)
        .task { if model == nil { model = SpeedGunModel(env: env, bowlerID: bowlerID) } }
    }
}

// MARK: - Setup card

/// Everything a bowler needs before the camera, on one card: where the phone goes, 240 fps, the
/// ball, who's bowling, and the voice (on by default here). Then: calibrate, record.
struct SpeedGunSetupView: View {
    @Bindable var model: SpeedGunModel
    let onClose: () -> Void
    @Environment(AppEnvironment.self) private var env
    @State private var pickingBowler = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.l) {
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    CRFitRow {
                        Text("Speed gun").font(CRFont.title).foregroundStyle(CRColor.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        BetaChip()
                    }
                    Text("A speed after every ball, as a likely range. Not checked against a radar gun yet.")
                        .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                phoneCard
                section("Ball") { ballPicker }
                section("Who's bowling?") { bowlerRow }
                section("Voice") { voice }
                Label(SpeedGunCopy.heat, systemImage: "thermometer.sun")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { model.start() } label: { Label("Calibrate and record", systemImage: "scope") }
                    .buttonStyle(CRPrimaryButtonStyle())
                    .disabled(!LiveCaptureController.isCameraAvailable && !SpeedGunDebug.demo)
                    .accessibilityIdentifier("speedGun.start")
                if !LiveCaptureController.isCameraAvailable && !SpeedGunDebug.demo {
                    Text("No camera on this device.").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
            }
            .padding(CRSpacing.m)
        }
        .background(CRColor.background)
        .navigationTitle("Speed gun (beta)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close", action: onClose).tint(CRColor.textPrimary)
            }
        }
        .sheet(isPresented: $pickingBowler) {
            BowlerPickerSheet(selected: model.bowlerID) { model.bowlerID = $0 }
                .presentationDetents([.medium, .large])
        }
    }

    private var phoneCard: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRMicroLabel("Where the phone goes · Behind the bowler")
            SetupDiagram(setup: .behindBowler)
            ForEach(SpeedGunCopy.setupFacts, id: \.label) { fact in
                Label {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(fact.label).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        Text(fact.value).font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } icon: {
                    Image(systemName: fact.symbol).foregroundStyle(CRColor.accent).frame(width: 24)
                }
                .accessibilityElement(children: .combine)
            }
            Label(SpeedGunCopy.batterEnd, systemImage: "arrow.uturn.backward")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("speedGun.batterEnd")
        }
        .crCard()
    }

    private var ballPicker: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xxs) {
            Picker("Ball", selection: $model.ballType) {
                Text("Leather").tag(BallType?.some(.leather))
                Text("Tennis").tag(BallType?.some(.tennis))
                Text("Not sure").tag(BallType?.none)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("speedGun.ballType")
            Text("Speed allows for the ball's air drag. Not sure: each range is a little wider.")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var bowlerRow: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            Button { pickingBowler = true } label: {
                HStack(spacing: CRSpacing.s) {
                    if let p = model.bowler {
                        PlayerAvatar(player: p, color: env.scoring.color(for: p.id), size: 36)
                    } else {
                        Image(systemName: "person.crop.circle.badge.questionmark")
                            .font(.system(size: 20, weight: .semibold)).foregroundStyle(CRColor.textSecondary)
                            .frame(width: 36, height: 36)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.bowlerName ?? "Not set").font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                        Text(model.bowler == nil ? "Optional. Pick a player to save the spell to their sessions."
                                                 : "The spell is saved to their sessions.")
                            .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(CRColor.textTertiary)
                }
                .contentShape(Rectangle())
                .crCard(padding: CRSpacing.s)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Who's bowling: \(model.bowlerName ?? "Not set")")
            .accessibilityIdentifier("speedGun.bowler")
            Picker("Bowling", selection: $model.bowlerType) {
                Text("Pace").tag(BowlerType.pace)
                Text("Spin").tag(BowlerType.spin)
            }
            .pickerStyle(.segmented)
        }
    }

    private var voice: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            Toggle(isOn: $model.voiceOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Say each ball").font(CRFont.body).foregroundStyle(CRColor.textPrimary)
                    Text(SpeedGunCopy.voiceNote).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(CRColor.accent)
            .accessibilityIdentifier("speedGun.voice")
            if model.voiceOn {
                Picker("Words", selection: $model.voiceStyle) {
                    ForEach(SpeedGunVoice.Style.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("speedGun.voiceStyle")
                Text("You'll hear: \"\(SpeedGunCopy.voiceExample(model.voiceStyle))\"")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel(title)
            content()
        }
    }
}

/// Any roster player, or not set (the spell still works).
private struct BowlerPickerSheet: View {
    let selected: String?
    let onPick: (String?) -> Void
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                row(nil, "Not set", detail: "The speed gun works the same either way.", player: nil)
                if env.scoring.players.isEmpty {
                    Text("No players yet. Add players in the Teams tab to save spells to them.")
                        .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                        .listRowBackground(CRColor.surface)
                }
                ForEach(env.scoring.players.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { p in
                    row(p.id.rawValue, p.name, detail: p.detailLine, player: p)
                }
            }
            .scrollContentBackground(.hidden)
            .background(CRColor.background)
            .navigationTitle("Who's bowling?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.tint(CRColor.textPrimary) }
            }
        }
    }

    private func row(_ id: String?, _ title: String, detail: String, player: ScoringPlayer?) -> some View {
        Button {
            onPick(id)
            dismiss()
        } label: {
            HStack(spacing: CRSpacing.s) {
                if let player {
                    PlayerAvatar(player: player, color: env.scoring.color(for: player.id), size: 32)
                } else {
                    Image(systemName: "minus.circle").font(.system(size: 20)).foregroundStyle(CRColor.textTertiary).frame(width: 32, height: 32)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).foregroundStyle(CRColor.textPrimary)
                    Text(detail).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
                Spacer()
                if id == selected { Image(systemName: "checkmark").foregroundStyle(CRColor.accent) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(id == selected ? .isSelected : [])
        .listRowBackground(CRColor.surface)
    }
}

/// The speed gun's words (docs/LIVE_SPEED.md §10).
enum SpeedGunCopy {
    struct Fact { var label: String; var value: String; var symbol: String }

    static let setupFacts = [
        Fact(label: "Position", value: "3–4 m behind your own stumps, in line with middle stump. Both sets of stumps and creases in view.", symbol: "camera.viewfinder"),
        Fact(label: "Height", value: "2–2.5 m up on a tall tripod or light stand, weighted down. Higher means a narrower range.", symbol: "arrow.up.and.down"),
        Fact(label: "Frame rate", value: "Records at 240 fps (the chip shows the real rate). Under 120 fps there's no speed after each ball.", symbol: "speedometer"),
        Fact(label: "Then", value: "Tap the stumps and creases on the camera picture, and don't move the phone.", symbol: "scope"),
    ]

    /// The engine finds each ball from behind the bowler only (checked: `BallAnalysis.gate`).
    static let batterEnd = "From the batter's end looking back isn't supported yet: the app finds each ball from the bowler's run-up at the bottom of the picture, so the phone goes behind the bowler."

    static let heat = "Phones get hot recording 240 fps in the sun: shade the phone, take it out of its case, and stop between spells."

    static let voiceNote = "After each ball, on this phone's speaker. Quiet with the silent switch on; with VoiceOver, it reads each ball instead."

    static func voiceExample(_ style: SpeedGunVoice.Style) -> String {
        SpeedGunVoice.callout(LiveBallResult(number: 4, release: 0, speedKph: 112, speedLowKph: 104, speedHighKph: 120, publishedAt: 1), style: style)
    }
}
