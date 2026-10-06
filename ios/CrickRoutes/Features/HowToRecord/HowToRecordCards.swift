import SwiftUI
import CRContract
import CRDesign

/// "What do you want to measure?": three cards, one per goal. A goal that isn't ready shows
/// "Coming soon" and can't be picked (none today). Picking a goal sets the session's camera position.
struct GoalPicker: View {
    let selected: RecordingGoal?
    let onPick: (RecordingGoal) -> Void

    var body: some View {
        VStack(spacing: CRSpacing.xs) {
            ForEach(RecordingGoal.allCases) { goal in
                card(goal)
            }
        }
    }

    private func card(_ goal: RecordingGoal) -> some View {
        let isSelected = selected == goal
        return Button { onPick(goal) } label: {
            HStack(alignment: .top, spacing: CRSpacing.s) {
                Image(systemName: goal.symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isSelected ? CRColor.accent : CRColor.textSecondary)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    CRAdaptiveStack(spacing: CRSpacing.xs) {
                        Text(goal.title).font(CRFont.headline)
                            .foregroundStyle(goal.isAvailable ? CRColor.textPrimary : CRColor.textSecondary)
                        if !goal.isAvailable {
                            Text("Coming soon").font(CRFont.micro).textCase(.uppercase)
                                .foregroundStyle(CRColor.textSecondary)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(CRColor.surfaceStroke, in: Capsule())
                        }
                    }
                    Text(goal.subtitle).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(CRColor.accent)
                        .accessibilityHidden(true)
                }
            }
            .padding(CRSpacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous)
                .stroke(isSelected ? CRColor.accent : CRColor.surfaceStroke, lineWidth: isSelected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!goal.isAvailable)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(goal.isAvailable ? "" : "Not available yet")
        .accessibilityIdentifier("goal.\(goal.rawValue)")
    }
}

/// Where the phone goes for the chosen goal: the diagram, the numbers, and a way into the guide.
struct SetupCard: View {
    let setup: CameraSetup
    /// The goal's own needs on top of the setup (Speed: 240 fps, the ball in view to the bounce).
    var note: String? = nil
    let openGuide: () -> Void
    @State private var showWhy = false

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            CRMicroLabel("Where the phone goes · \(setup.title)")
            SetupDiagram(setup: setup)
            VStack(alignment: .leading, spacing: CRSpacing.xs) {
                ForEach(setup.facts, id: \.label) { fact in
                    Label {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(fact.label).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                            Text(fact.value).font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } icon: {
                        Image(systemName: fact.symbol).foregroundStyle(CRColor.accent)
                            .frame(width: 24)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if let why = setup.whyNote {
                Button { withAnimation(CRMotion.select) { showWhy.toggle() } } label: {
                    Label("Why so high?", systemImage: showWhy ? "chevron.up" : "chevron.down")
                        .font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.accent)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityValue(showWhy ? "Shown" : "Hidden")
                if showWhy {
                    Text(why).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let note {
                Label(note, systemImage: "speedometer")
                    .font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("setupCard.goalNote")
            }
            Button(action: openGuide) { Label("How to record", systemImage: "book") }
                .buttonStyle(CRSecondaryButtonStyle())
                .accessibilityIdentifier("setupCard.howToRecord")
            // The calibration step itself runs after the video is recorded or picked (CalibrationScreen).
            if setup == .behindBowler {
                Label(CameraSetup.calibrationNext, systemImage: "scope")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("setupCard.calibrationNext")
            }
        }
        .crCard()
    }
}

/// Before you record (HOW_TO_RECORD.md §8). Ticks are optional and never block recording;
/// "Skip" folds it away.
struct ChecklistCard: View {
    @Binding var checklist: RecordingChecklist

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            HStack {
                CRMicroLabel("Before you record")
                Spacer()
                Button(checklist.isSkipped ? "Show" : "Skip") {
                    withAnimation(CRMotion.select) { checklist.isSkipped.toggle() }
                }
                .font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.accent)
                .frame(minHeight: 44)
                .accessibilityIdentifier("checklist.skip")
                .accessibilityLabel(checklist.isSkipped ? "Show checklist" : "Skip checklist")
            }
            if checklist.isSkipped {
                Text(checklist.summary).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            } else {
                ForEach(RecordingChecklist.Item.allCases) { item in
                    row(item)
                }
                Text(checklist.expectation).font(CRFont.caption)
                    .foregroundStyle(checklist.tickedCount > 0 && !checklist.allTicked ? CRColor.warning : CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .crCard()
    }

    private func row(_ item: RecordingChecklist.Item) -> some View {
        let on = checklist.isTicked(item)
        return Button { checklist.toggle(item) } label: {
            HStack(alignment: .top, spacing: CRSpacing.s) {
                Image(systemName: on ? "checkmark.square.fill" : "square")
                    .font(.system(size: 20)).foregroundStyle(on ? CRColor.accent : CRColor.textTertiary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    Text(item.detail).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("checklist.item.\(item.rawValue)")
    }
}
