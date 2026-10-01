import SwiftUI
import CRScoring
import CRDesign

/// "Overs 6–8 went to the wrong bowler": pick the overs, then who really bowled them.
struct OverBowlerSheet: View {
    let matchID: String
    /// 1-based.
    let innings: Int
    let bowler: PlayerID?
    let over: Int?

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var overs: Set<Int> = []
    @State private var newBowler: PlayerID?
    @State private var loaded = false
    @State private var saveError: String?

    var body: some View {
        Group {
            if let match = env.scoring.match(matchID), let inn = (try? match.state())?.innings[safe: innings - 1] {
                content(match, inn)
            } else {
                ContentUnavailableView("Innings not found", systemImage: "questionmark.circle")
            }
        }
        .navigationTitle("Change bowler")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        }
        .background(CRColor.background)
    }

    private func content(_ match: Match, _ inn: InningsState) -> some View {
        let bowled = inn.overs.filter { !$0.balls.isEmpty }
        let edit: CorrectionEdit? = newBowler.flatMap { overs.isEmpty ? nil : .overBowler(innings: innings, overs: overs.sorted(), bowler: $0) }
        let preview = edit.map { CorrectionPreview.of($0, on: match) }
        return ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.l) {
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    CRMicroLabel("Which overs?")
                    DrillTagLayout {
                        ForEach(bowled, id: \.number) { o in
                            CRChip("Over \(o.number) · \(match.name(of: o.bowler))", isOn: overs.contains(o.number)) {
                                if overs.contains(o.number) { overs.remove(o.number) } else { overs.insert(o.number) }
                            }
                            .accessibilityIdentifier("overBowler.over.\(o.number)")
                        }
                    }
                }
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    CRMicroLabel("Who really bowled them?")
                    PlayerChoiceGrid(players: match.team(inn.bowlingTeam)?.playerIDs ?? [], name: match.name(of:), selected: newBowler) {
                        newBowler = $0
                    }
                }
                if let preview { PreviewNote(preview: preview, before: match) }
                if let saveError { ScoringMessageBanner(text: saveError) }
                Button {
                    guard let edit else { return }
                    if let problem = env.applyCorrection(edit, to: matchID) { saveError = problem } else { dismiss() }
                } label: { Label("Save change", systemImage: "checkmark") }
                    .buttonStyle(CRPrimaryButtonStyle())
                    .disabled(!(preview?.isOK ?? false))
                    .accessibilityIdentifier("overBowler.save")
            }
            .padding(CRSpacing.m)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let over { overs = [over] } else if let bowler { overs = Set(match.overs(bowledBy: bowler, innings: innings)) }
        }
    }
}

/// "Batter 3 was really Ravi", or two players the scorer mixed up: swaps them everywhere.
struct SwapPlayerSheet: View {
    let matchID: String
    let player: PlayerID

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var other: PlayerID?
    @State private var saveError: String?

    var body: some View {
        Group {
            if let match = env.scoring.match(matchID) { content(match) } else {
                ContentUnavailableView("Match not found", systemImage: "questionmark.circle")
            }
        }
        .navigationTitle("Swap player")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        }
        .background(CRColor.background)
    }

    private func content(_ match: Match) -> some View {
        let team = match.currentTeams.first { $0.playerIDs.contains(player) }
        let otherTeam = match.currentTeams.first { $0.id != team?.id && ($0.id == match.config.teamA || $0.id == match.config.teamB) }
        let squad = (team?.playerIDs ?? []).filter { $0 != player }
        let taken = Set(match.currentTeams.flatMap(\.playerIDs))
        let roster = env.scoring.players.filter { !taken.contains($0.id) && !(otherTeam?.playerIDs.contains($0.id) ?? false) }
        let adding = roster.first { $0.id == other }
        let names: (PlayerID) -> String = { id in match.player(id)?.name ?? env.scoring.player(id)?.name ?? id.rawValue }
        let preview = other.map { CorrectionPreview.of(.swapPlayers(player, $0), on: match) }
        return ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.l) {
                Text("Everything \(match.name(of: player)) did in this match (balls faced, overs bowled, catches) moves to the player you pick. If they played too, the two swap.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                if !squad.isEmpty {
                    VStack(alignment: .leading, spacing: CRSpacing.xs) {
                        CRMicroLabel("In the squad")
                        PlayerChoiceGrid(players: squad, name: names, selected: other) { other = $0 }
                    }
                }
                if !roster.isEmpty {
                    VStack(alignment: .leading, spacing: CRSpacing.xs) {
                        CRMicroLabel("From your players")
                        PlayerChoiceGrid(players: roster.map(\.id), name: names, selected: other) { other = $0 }
                    }
                }
                if let preview { PreviewNote(preview: preview, before: match) }
                if let saveError { ScoringMessageBanner(text: saveError) }
                Button {
                    guard let other else { return }
                    if let problem = env.applyCorrection(.swapPlayers(player, other), to: matchID, adding: adding) {
                        saveError = problem
                    } else {
                        dismiss()
                    }
                } label: { Label("Save change", systemImage: "checkmark") }
                    .buttonStyle(CRPrimaryButtonStyle())
                    .disabled(!(preview?.isOK ?? false))
            }
            .padding(CRSpacing.m)
        }
    }
}

/// Big two-column player buttons (the scoring pad's player grid, without a session).
struct PlayerChoiceGrid: View {
    let players: [PlayerID]
    let name: (PlayerID) -> String
    let selected: PlayerID?
    let onPick: (PlayerID) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: CRSpacing.xs), count: typeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, spacing: CRSpacing.xs) {
            ForEach(players, id: \.self) { p in
                Button { onPick(p) } label: {
                    HStack {
                        Text(name(p)).font(CRFont.headline).lineLimit(3).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if p == selected { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
                    }
                    .foregroundStyle(p == selected ? CRColor.onAccent : CRColor.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .padding(.horizontal, CRSpacing.s)
                    .background(p == selected ? CRColor.accent : CRColor.surface,
                                in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(p == selected ? .isSelected : [])
            }
        }
    }
}

/// The effect of a change before it's saved, or why it can't be made.
struct PreviewNote: View {
    let preview: CorrectionPreview
    let before: Match

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel("What changes")
            switch preview {
            case let .ok(after):
                let lines = CorrectionPreview.effects(from: before, to: after)
                if lines.isEmpty {
                    Text("The score stays the same; the players' figures move.").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                }
                ForEach(lines, id: \.self) { Text($0).font(CRFont.callout).foregroundStyle(CRColor.textPrimary) }
            case .unchanged:
                Text("Nothing would change yet.").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            case let .rejected(message):
                Label(message, systemImage: "exclamationmark.triangle.fill").font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .crCard(padding: CRSpacing.s)
    }
}
