import SwiftUI
import CRContract
import CRScoring
import CRDesign

/// Sheet for creating or editing the profile.
struct MeProfileEditor: View {
    let store: MeProfileStore
    let players: [ScoringPlayer]
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MeProfile

    init(store: MeProfileStore, players: [ScoringPlayer]) {
        self.store = store
        self.players = players.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        _draft = State(initialValue: store.profile ?? MeProfile())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Your name", text: $draft.name)
                        .textContentType(.name)
                        .submitLabel(.done)
                    Picker("Batting hand", selection: $draft.battingHand) {
                        Text("Right").tag(BattingHand.right)
                        Text("Left").tag(BattingHand.left)
                    }
                    .pickerStyle(.segmented)
                    .listRowSeparator(.hidden)
                }
                Section("Cricket") {
                    Picker("Playing level", selection: $draft.level) {
                        ForEach(MeProfile.Level.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Preferred format", selection: $draft.format) {
                        ForEach(MeProfile.Format.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Role", selection: $draft.role) {
                        ForEach(PlayerRole.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
                Section {
                    Picker("This is me", selection: $draft.linkedPlayerID) {
                        Text("Not linked").tag(PlayerID?.none)
                        ForEach(players) { p in
                            Text(ExampleData.isExample(p.id) ? "\(p.name) (example)" : p.name).tag(PlayerID?.some(p.id))
                        }
                    }
                    .disabled(players.isEmpty)
                } header: {
                    Text("Match stats")
                } footer: {
                    Text(players.isEmpty
                         ? "Add yourself as a player in the Teams tab, then link that player here to see your match stats on Me."
                         : "Pick the roster player who is you. Their runs and wickets from scored matches then show on Me.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(CRColor.background)
            .navigationTitle(store.profile == nil ? "Set up your profile" : "Edit profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.save(draft)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .tint(CRColor.accent)
    }
}
