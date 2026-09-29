import SwiftUI
import CRDomain
import CRScoring
import CRDesign

/// "Who's batting?" row on the Session step. Optional: "Not set" never blocks analysis.
struct BatterRow: View {
    let flow: NewAnalysisFlow
    @Environment(AppEnvironment.self) private var env
    @State private var picking = false
    @State private var meID: String? = MeProfileStore().profile?.linkedPlayerID?.rawValue

    var body: some View {
        Button { picking = true } label: {
            HStack(spacing: CRSpacing.s) {
                if let player {
                    PlayerAvatar(player: player, color: env.scoring.color(for: player.id), size: 36)
                } else {
                    Image(systemName: "person.crop.circle.badge.questionmark")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(CRColor.textSecondary)
                        .frame(width: 36, height: 36)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                    Text(subtitle).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(CRColor.textTertiary)
            }
            .contentShape(Rectangle())
            .crCard(padding: CRSpacing.s)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Who's batting: \(title)")
        .accessibilityHint("Links this video to a player's profile")
        .sheet(isPresented: $picking) {
            BatterPicker(selected: flow.setup.batterID, meID: meID) { flow.chooseBatter($0) }
                .presentationDetents([.medium, .large])
        }
    }

    private var player: ScoringPlayer? { flow.setup.batterID.flatMap { env.scoring.player(PlayerID($0)) } }

    private var title: String {
        guard let player else { return "Not set" }
        return player.id.rawValue == meID ? "\(player.name) (me)" : player.name
    }

    private var subtitle: String {
        player == nil
            ? "Optional. Pick a player to show this session on their profile."
            : "This session will show on their player profile."
    }
}

/// Me, not set, or any roster player (searchable).
struct BatterPicker: View {
    let selected: String?
    let meID: String?
    let onPick: (String?) -> Void
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                if search.isEmpty {
                    Section {
                        if let me {
                            row(id: me.id.rawValue, title: "Me", detail: me.name, avatar: me)
                        }
                        row(id: nil, title: "Not set", detail: "The analysis works the same either way.", avatar: nil)
                    }
                }
                Section {
                    if env.scoring.players.isEmpty {
                        Text("No players yet. Add players in the Teams tab to link sessions to them.")
                            .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                            .listRowBackground(CRColor.surface)
                    } else if filtered.isEmpty {
                        Text("No player matches \"\(search)\".")
                            .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                            .listRowBackground(CRColor.surface)
                    }
                    ForEach(filtered) { p in
                        row(id: p.id.rawValue, title: p.name, detail: p.detailLine, avatar: p)
                    }
                } header: {
                    if !env.scoring.players.isEmpty { Text("Players") }
                }
            }
            .scrollContentBackground(.hidden)
            .background(CRColor.background)
            .searchable(text: $search, prompt: "Search players")
            .navigationTitle("Who's batting?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.tint(CRColor.textPrimary) }
            }
        }
        .tint(CRColor.accent)
    }

    private var me: ScoringPlayer? { meID.flatMap { env.scoring.player(PlayerID($0)) } }

    private var filtered: [ScoringPlayer] {
        let sorted = env.scoring.players.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return SessionLinks.search(sorted, query: search, name: \.name)
    }

    private func row(id: String?, title: String, detail: String, avatar: ScoringPlayer?) -> some View {
        let isSelected = id == selected
        return Button {
            onPick(id)
            dismiss()
        } label: {
            HStack(spacing: CRSpacing.s) {
                if let avatar {
                    PlayerAvatar(player: avatar, color: env.scoring.color(for: avatar.id), size: 32)
                } else {
                    Image(systemName: "minus.circle").font(.system(size: 20)).foregroundStyle(CRColor.textTertiary)
                        .frame(width: 32, height: 32)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).foregroundStyle(CRColor.textPrimary)
                    Text(detail).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(CRColor.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .listRowBackground(CRColor.surface)
    }
}
