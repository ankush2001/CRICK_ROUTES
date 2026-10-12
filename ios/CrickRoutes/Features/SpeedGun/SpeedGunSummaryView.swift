import SwiftUI
import CRContract
import CRDomain
import CRDesign

/// After the spell (docs/LIVE_SPEED.md §10): live values at once, then checked by the full
/// analysis (authoritative), with updated balls marked; the median and fastest with their sample
/// sizes; each ball; the balls with no speed and the fix; a save to the bowler's sessions. No
/// sharing and no leaderboards of these speeds (Maya's rules 2 and 5).
struct SpeedGunSummaryView: View {
    let model: SpeedGunModel
    let onClose: () -> Void
    @State private var confirmClose = false

    var body: some View {
        let spell = model.spell
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.m) {
                header(spell)
                checkStatus(spell)
                numbers(spell)
                if !spell.counted.isEmpty { ballList(spell) }
                if !spell.notMeasured.isEmpty { notMeasured(spell) }
                if !spell.notConfirmed.isEmpty { notConfirmed(spell) }
                Label(SpeedCopy.notChecked, systemImage: "gauge.with.dots.needle.33percent")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                actions
            }
            .padding(CRSpacing.m)
        }
        .background(CRColor.background)
        .navigationTitle("Spell summary")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { if model.canSave { confirmClose = true } else { onClose() } }
                    .tint(CRColor.textPrimary)
                    .accessibilityIdentifier("speedGunSummary.close")
            }
        }
        .confirmationDialog("Save the spell first?", isPresented: $confirmClose, titleVisibility: .visible) {
            Button(saveTitle) { model.save(); if model.savedSpell != nil { onClose() } }
            Button("Close without saving the spell", role: .destructive, action: onClose)
        } message: {
            Text("The video and the full analysis stay in History either way.")
        }
    }

    private var saveTitle: String {
        model.bowlerName.map { "Save to \($0)'s sessions" } ?? "Save spell"
    }

    // MARK: Header

    private func header(_ spell: SpeedGunSpell) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRFitRow {
                Text("Spell summary").font(CRFont.title).foregroundStyle(CRColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                BetaChip()
            }
            Text(([model.bowlerName ?? "Bowler not set", spell.ballType.map { "\($0.title) ball" },
                   spell.recordedAt.formatted(date: .abbreviated, time: .shortened)] as [String?]).compactMap { $0 }.joined(separator: " · "))
                .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private func checkStatus(_ spell: SpeedGunSpell) -> some View {
        Group {
            if let failure = model.failure {
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    Label(failure, systemImage: "exclamationmark.triangle.fill").foregroundStyle(CRColor.warning)
                    Text("These are the live values, not checked.").foregroundStyle(CRColor.textSecondary)
                    if model.flow.video != nil {
                        Button("Retry the full analysis") { model.flow.retry() }.buttonStyle(CRSecondaryButtonStyle())
                    }
                }
            } else if model.isChecking {
                HStack(spacing: CRSpacing.s) {
                    ProgressView().tint(CRColor.accent)
                    Text("Checking each ball with the full analysis on this phone. Live values until then.")
                        .foregroundStyle(CRColor.textPrimary)
                }
            } else if model.checkedBySimulation {
                Label("The full analysis on this build is simulated, so it can't check live speeds. These are the live values.",
                      systemImage: "info.circle")
                    .foregroundStyle(CRColor.textSecondary)
            } else {
                Label(spell.checkText, systemImage: spell.isReconciled ? "checkmark.seal" : "info.circle")
                    .foregroundStyle(CRColor.textPrimary)
            }
        }
        .font(CRFont.callout)
        .fixedSize(horizontal: false, vertical: true)
        .crCard(padding: CRSpacing.s)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("speedGunSummary.check")
    }

    // MARK: Numbers

    private func numbers(_ spell: SpeedGunSpell) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            Text("Speed measured for \(spell.measured.count) of \(spell.sizeText). Each speed is a likely range (95 %).")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let m = spell.median {
                statRow("Median · \(m.sampleSize) measured \(m.sampleSize == 1 ? "ball" : "balls")", m,
                        badge: ConfidenceBadge(.init(m.level), sampleSize: m.sampleSize, explains: false),
                        spoken: "Median over \(m.sampleSize) measured balls: \(m.speed.spoken)")
                    .accessibilityIdentifier("speedGunSummary.median")
            }
            if let f = spell.fastest {
                statRow("Fastest · ball \(f.ball ?? 0) of \(f.sampleSize) measured", f,
                        badge: ConfidenceBadge(value: f.confidence, explains: false),
                        spoken: "Fastest, ball \(f.ball ?? 0): \(f.speed.spoken)")
                    .accessibilityIdentifier("speedGunSummary.fastest")
            }
            if spell.median == nil {
                Text("No ball in this spell has a speed yet.").font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
            }
        }
        .crCard()
    }

    private func statRow(_ title: String, _ s: SpeedGunSpell.Stat, badge: ConfidenceBadge, spoken: String) -> some View {
        CRAdaptiveStack(alignment: .center, spacing: CRSpacing.s) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                Text(s.speed.text).crNumberFont(28, weight: .bold).foregroundStyle(CRColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            badge
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private func ballList(_ spell: SpeedGunSpell) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel("Each ball · \(spell.counted.count)")
            ForEach(spell.counted) { b in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: CRSpacing.xs) {
                        Text(SpeedGunSpell.line(b)).font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if b.check == .updated {
                            Text("Updated").font(CRFont.micro).foregroundStyle(CRColor.warning)
                                .padding(.horizontal, 6).padding(.vertical, 3)
                                .background(CRColor.warning.opacity(0.15), in: Capsule())
                        }
                        if let c = b.confidence, b.speed != nil { ConfidenceBadge(value: c, explains: false) }
                    }
                    if let note = SpeedGunSpell.note(b) {
                        Text(note).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    }
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(b))
            }
        }
        .crCard()
        .accessibilityIdentifier("speedGunSummary.balls")
    }

    private func spoken(_ b: SpeedGunSpell.Ball) -> String {
        let speed = b.speed.map { "\($0.spoken). Beta" } ?? "speed not measurable, \(SpeedCopy.reason(b.gap ?? .notMeasured))"
        return "Ball \(b.number): \(speed)." + (SpeedGunSpell.note(b).map { " \($0)." } ?? "")
    }

    private func notMeasured(_ spell: SpeedGunSpell) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRMicroLabel("Speed not measurable · \(spell.notMeasured.reduce(0) { $0 + $1.balls.count })")
            ForEach(spell.notMeasured, id: \.reason) { group in
                HStack(alignment: .top, spacing: CRSpacing.s) {
                    Image(systemName: "eye.slash").foregroundStyle(CRColor.textSecondary).frame(width: 24).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(CalibrationCopy.balls(group.balls)): \(SpeedCopy.reason(group.reason))")
                            .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Next time: \(SpeedCopy.fix(group.reason))")
                            .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("speedGunSummary.reason.\(group.reason.rawValue)")
            }
        }
        .crCard()
    }

    private func notConfirmed(_ spell: SpeedGunSpell) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel("Shown live, not found by the full analysis · \(spell.notConfirmed.count)")
            ForEach(spell.notConfirmed) { b in
                Text("Live ball \(b.liveNumber ?? b.number) · \(b.speed?.text ?? "not measured"): not counted")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .crCard()
    }

    // MARK: Save

    private var actions: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            if model.savedSpell != nil {
                Label(model.bowlerName.map { "Saved to \($0)'s sessions on this phone." } ?? "Saved with this session on this phone.",
                      systemImage: "checkmark.circle.fill")
                    .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    .accessibilityIdentifier("speedGunSummary.saved")
                Button("Done", action: onClose).buttonStyle(CRPrimaryButtonStyle())
            } else {
                Button(saveTitle) { model.save() }
                    .buttonStyle(CRPrimaryButtonStyle())
                    .disabled(!model.canSave)
                    .accessibilityIdentifier("speedGunSummary.save")
                if !model.canSave && model.failure == nil {
                    Text("Saving waits for the full analysis, so the spell kept is the checked one.")
                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
            }
            if let e = model.saveError {
                Label(e, systemImage: "exclamationmark.triangle").font(CRFont.caption).foregroundStyle(CRColor.warning)
            }
            if model.finishedResult != nil {
                NavigationLink { SessionAnalysisRoute(sessionId: model.flow.sessionId) } label: {
                    Label("Open the full analysis (length, every ball)", systemImage: "chart.xyaxis.line")
                }
                .buttonStyle(CRSecondaryButtonStyle())
            }
        }
    }
}
