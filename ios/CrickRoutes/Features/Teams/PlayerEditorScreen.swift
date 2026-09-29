import SwiftUI
import CRContract
import CRScoring
import CRDesign

/// Create or edit a player: name, role, batting hand, bowling style and teams.
struct PlayerEditorScreen: View {
    let playerID: PlayerID?
    var onDelete: () -> Void

    /// State is seeded here from the store, so it can't be lost if the sheet re-renders.
    init(playerID: PlayerID?, store: ScoringStore, onDelete: @escaping () -> Void = {}) {
        self.playerID = playerID
        self.onDelete = onDelete
        if let playerID, let p = store.player(playerID) {
            _name = State(initialValue: p.name)
            _role = State(initialValue: p.role)
            _hand = State(initialValue: p.battingHand == .unknown ? nil : p.battingHand)
            _bowling = State(initialValue: p.bowlingStyle)
            _memberOf = State(initialValue: Set(store.teams(containing: playerID).map(\.id)))
        }
    }

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var role: PlayerRole?
    @State private var hand: BattingHand?
    @State private var bowling: BowlingStyle?
    @State private var memberOf: Set<TeamID> = []
    @State private var confirmDelete = false
    @FocusState private var nameFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .focused($nameFocused)
                        .font(CRFont.headline)
                } footer: {
                    Text("Everything except the name is optional.")
                }
                .listRowBackground(CRColor.surface)

                Section("Details") {
                    Picker("Role", selection: $role) {
                        Text("Not set").tag(PlayerRole?.none)
                        ForEach(PlayerRole.allCases, id: \.self) { Text($0.title).tag(PlayerRole?.some($0)) }
                    }
                    Picker("Bats", selection: $hand) {
                        Text("Not set").tag(BattingHand?.none)
                        Text("Right-hand").tag(BattingHand?.some(.right))
                        Text("Left-hand").tag(BattingHand?.some(.left))
                    }
                    Picker("Bowls", selection: $bowling) {
                        Text("Not set").tag(BowlingStyle?.none)
                        ForEach(BowlingStyle.allCases, id: \.self) { Text($0.title).tag(BowlingStyle?.some($0)) }
                    }
                }
                .tint(CRColor.textSecondary)
                .listRowBackground(CRColor.surface)

                if !env.scoring.teams.isEmpty {
                    Section {
                        ForEach(env.scoring.teams) { team in
                            Toggle(isOn: Binding(get: { memberOf.contains(team.id) },
                                                 set: { if $0 { memberOf.insert(team.id) } else { memberOf.remove(team.id) } })) {
                                HStack(spacing: CRSpacing.xs) {
                                    Circle().fill(Color(teamHex: team.colorHex)).frame(width: 10, height: 10).accessibilityHidden(true)
                                    Text(team.name)
                                }
                            }
                            .tint(CRColor.accent)
                        }
                    } header: {
                        Text("Teams")
                    } footer: {
                        Text("New members join at the end of the batting order.")
                    }
                    .listRowBackground(CRColor.surface)
                }

                if playerID != nil {
                    Section {
                        Button("Delete player", role: .destructive) { confirmDelete = true }
                            .foregroundStyle(CRColor.Contact.beaten)
                    }
                    .listRowBackground(CRColor.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(CRColor.background)
            .navigationTitle(playerID == nil ? "New player" : "Edit player")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.tint(CRColor.textPrimary) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .tint(CRColor.accent)
                        .disabled(trimmedName.isEmpty)
                }
            }
            .confirmationDialog("Delete \(trimmedName.ifEmpty("this player"))?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete player", role: .destructive) { delete() }
            } message: {
                Text("They'll be removed from your players and teams. Their past matches keep their stats: those scorecards won't change.")
            }
        }
        .tint(CRColor.accent)
        .onAppear(perform: load)
    }

    private func load() {
        if playerID == nil { nameFocused = true }
    }

    private func save() {
        let id = playerID ?? PlayerID(ScoringStore.newID("p"))
        env.scoring.save(ScoringPlayer(id: id, name: trimmedName, role: role, battingHand: hand, bowlingStyle: bowling))
        for var team in env.scoring.teams {
            let isMember = team.playerIDs.contains(id)
            if memberOf.contains(team.id) && !isMember {
                team.playerIDs.append(id)
                env.scoring.save(team)
            } else if !memberOf.contains(team.id) && isMember {
                team.playerIDs.removeAll { $0 == id }
                env.scoring.save(team)
            }
        }
        dismiss()
    }

    private func delete() {
        guard let playerID else { return }
        env.scoring.deletePlayer(playerID)
        dismiss()
        onDelete()
    }
}
