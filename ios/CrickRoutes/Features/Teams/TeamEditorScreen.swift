import SwiftUI
import CRScoring
import CRDesign

/// Create or edit a team: name, short name, colour, squad and batting order.
/// New players typed here are saved to the roster only when the team is saved.
struct TeamEditorScreen: View {
    let teamID: TeamID?
    var onDelete: () -> Void

    /// State is seeded here from the store, so it can't be lost if the sheet re-renders.
    init(teamID: TeamID?, store: ScoringStore, onDelete: @escaping () -> Void = {}) {
        self.teamID = teamID
        self.onDelete = onDelete
        if let teamID, let team = store.team(teamID) {
            _name = State(initialValue: team.name)
            _shortName = State(initialValue: team.shortName)
            _shortNameEdited = State(initialValue: team.shortName != TeamNaming.suggestShortName(team.name))
            _colorHex = State(initialValue: team.colorHex)
            _squad = State(initialValue: team.playerIDs)
        } else {
            _colorHex = State(initialValue: TeamPalette.suggestion(avoiding: store.teams).hex)
        }
    }

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var shortName = ""
    /// Follows the name until the user types their own short name.
    @State private var shortNameEdited = false
    @State private var colorHex: String
    @State private var squad: [PlayerID] = []
    /// Players created in this editor, not yet in the store.
    @State private var drafts: [PlayerID: ScoringPlayer] = [:]
    @State private var newPlayerName = ""
    @State private var pickingPlayers = false
    @State private var confirmDelete = false
    /// Mobile numbers changed in this editor (empty = removed), saved with the team. Local only.
    @State private var draftPhones: [PlayerID: String] = [:]
    @State private var pickingContact = false
    @State private var phoneFor: PlayerID?
    @State private var phoneText = ""
    @State private var inviting: InviteTarget?
    @FocusState private var focus: Field?

    private enum Field { case name, short, newPlayer }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var effectiveShortName: String {
        let s = shortName.trimmingCharacters(in: .whitespaces).uppercased()
        return s.isEmpty ? TeamNaming.suggestShortName(trimmedName) : s
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Team") {
                    TextField("Team name", text: $name)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .font(CRFont.headline)
                        .focused($focus, equals: .name)
                        .onChange(of: name) { _, new in
                            if !shortNameEdited { shortName = TeamNaming.suggestShortName(new) }
                        }
                    HStack {
                        Text("Short name").foregroundStyle(CRColor.textSecondary)
                        Spacer()
                        TextField("Auto", text: Binding(get: { shortName }, set: { v in
                            shortName = String(v.uppercased().filter { !$0.isWhitespace }.prefix(4))
                            shortNameEdited = true
                        }))
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .crNumberFont(17, weight: .bold)
                        .focused($focus, equals: .short)
                        .frame(maxWidth: 90)
                    }
                    colorPicker
                }
                .listRowBackground(CRColor.surface)

                Section {
                    ForEach(Array(squad.enumerated()), id: \.element) { i, id in
                        HStack(spacing: CRSpacing.s) {
                            Text("\(i + 1)").crNumberFont(15, weight: .bold).foregroundStyle(CRColor.textTertiary).frame(width: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(player(id)?.name ?? id.rawValue).foregroundStyle(CRColor.textPrimary)
                                if let p = player(id), p.role != nil || drafts[id] != nil {
                                    Text(drafts[id] != nil ? "New player" : p.detailLine)
                                        .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                                }
                                if let phone = phone(id) {
                                    Label(phone, systemImage: "iphone").font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                                        .accessibilityLabel("Mobile \(phone)")
                                }
                            }
                            Spacer(minLength: 0)
                            phoneMenu(id)
                        }
                    }
                    .onMove { squad.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { squad.remove(atOffsets: $0) }

                    HStack {
                        TextField("New player name", text: $newPlayerName)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .focused($focus, equals: .newPlayer)
                            .submitLabel(.done)
                            .onSubmit(addNewPlayer)
                        Button("Add", action: addNewPlayer)
                            .fontWeight(.semibold)
                            .disabled(newPlayerName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if !availablePlayers.isEmpty {
                        Button { pickingPlayers = true } label: {
                            Label("Add from your players", systemImage: "person.crop.circle.badge.plus")
                        }
                    }
                    Button { pickingContact = true } label: {
                        Label("Add from Contacts", systemImage: "person.crop.circle.badge.plus")
                    }
                    .background(ContactPickerPresenter(isPresented: $pickingContact, onPick: addContact))
                } header: {
                    Text("Batting order · \(StatText.plural(squad.count, "player"))")
                } footer: {
                    Text("Drag to reorder: the top two open the batting. Swipe to remove a player from the team; their stats stay. Mobile numbers stay on this phone: they're never in match files or QR codes.")
                }
                .listRowBackground(CRColor.surface)

                if teamID != nil {
                    Section {
                        Button("Delete team", role: .destructive) { confirmDelete = true }
                            .foregroundStyle(CRColor.Contact.beaten)
                    }
                    .listRowBackground(CRColor.surface)
                }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background(CRColor.background)
            .navigationTitle(teamID == nil ? "New team" : "Edit team")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.tint(CRColor.textPrimary) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .fontWeight(.semibold)
                        .disabled(trimmedName.isEmpty)
                }
            }
            .sheet(isPresented: $pickingPlayers) {
                RosterPicker(players: availablePlayers) { picked in squad.append(contentsOf: picked) }
            }
            .sheet(item: $inviting) { InviteSheet(target: $0) }
            .alert("Mobile number", isPresented: Binding(get: { phoneFor != nil }, set: { if !$0 { phoneFor = nil } })) {
                TextField("Mobile number", text: $phoneText)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
                Button("Save") { if let id = phoneFor { draftPhones[id] = PhoneNumber.clean(phoneText) }; phoneFor = nil }
                Button("Cancel", role: .cancel) { phoneFor = nil }
            } message: {
                Text("For inviting \(phoneFor.flatMap { player($0)?.name } ?? "them") to Crick Routes. It stays on this phone.")
            }
            .confirmationDialog("Delete \(trimmedName.ifEmpty("this team"))?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete team", role: .destructive) {
                    if let teamID { env.scoring.deleteTeam(teamID) }
                    dismiss()
                    onDelete()
                }
            } message: {
                Text("The players stay in your list with their stats. Past matches keep their scorecards.")
            }
        }
        .tint(CRColor.accent)
        .onAppear(perform: load)
    }

    private var colorPicker: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            Text("Colour").foregroundStyle(CRColor.textSecondary)
            HStack(spacing: 0) {
                ForEach(TeamPalette.colors, id: \.self) { swatch in
                    let selected = swatch.hex.caseInsensitiveCompare(colorHex) == .orderedSame
                    Button { colorHex = swatch.hex } label: {
                        Circle()
                            .fill(Color(teamHex: swatch.hex))
                            .frame(width: 28, height: 28)
                            .overlay(Circle().stroke(CRColor.accent, lineWidth: selected ? 3 : 0).padding(-5))
                            .overlay {
                                if selected {
                                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.black.opacity(0.7))
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(swatch.name)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func player(_ id: PlayerID) -> ScoringPlayer? { drafts[id] ?? env.scoring.player(id) }

    /// The number as edited here, else as saved (for this account).
    private func phone(_ id: PlayerID) -> String? {
        if let draft = draftPhones[id] { return draft.isEmpty ? nil : draft }
        return env.contacts.phone(for: id, accountID: env.currentAccountID)
    }

    private func phoneMenu(_ id: PlayerID) -> some View {
        Menu {
            Button { phoneText = phone(id) ?? ""; phoneFor = id } label: {
                Label(phone(id) == nil ? "Add mobile number" : "Change mobile number", systemImage: "iphone")
            }
            Button {
                inviting = InviteTarget(id: id.rawValue, name: player(id)?.name ?? "", phone: phone(id), team: trimmedName.isEmpty ? nil : trimmedName)
            } label: {
                Label("Invite to Crick Routes", systemImage: "paperplane")
            }
            if phone(id) != nil {
                Button(role: .destructive) { draftPhones[id] = "" } label: { Label("Remove number", systemImage: "trash") }
            }
        } label: {
            Image(systemName: "ellipsis.circle").font(.system(size: 20)).foregroundStyle(CRColor.textSecondary)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Contact options for \(player(id)?.name ?? "player")")
    }

    private func addContact(_ contact: PickedContact) {
        // The same person picked twice: reuse the roster player with that number or name.
        let existing = env.scoring.players.first { p in
            env.contacts.phone(for: p.id, accountID: env.currentAccountID) == contact.phone
        }
        let p = existing ?? ScoringPlayer(id: PlayerID(ScoringStore.newID("p")), name: contact.name)
        if existing == nil { drafts[p.id] = p }
        if !squad.contains(p.id) { squad.append(p.id) }
        draftPhones[p.id] = contact.phone
    }

    /// Roster players not already in the squad.
    private var availablePlayers: [ScoringPlayer] {
        env.scoring.players.filter { !squad.contains($0.id) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func load() {
        if teamID == nil { focus = .name }
    }

    private func addNewPlayer() {
        let trimmed = newPlayerName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let p = ScoringPlayer(id: PlayerID(ScoringStore.newID("p")), name: trimmed)
        drafts[p.id] = p
        squad.append(p.id)
        newPlayerName = ""
        focus = .newPlayer
    }

    private func save() {
        for id in squad { if let draft = drafts[id] { env.scoring.save(draft) } }
        for (id, phone) in draftPhones where squad.contains(id) || drafts[id] == nil {
            env.contacts.setPhone(phone, for: id, accountID: env.currentAccountID)
        }
        let team = ScoringTeam(id: teamID ?? TeamID(ScoringStore.newID("t")), name: trimmedName, shortName: effectiveShortName,
                               colorHex: colorHex, playerIDs: squad)
        env.scoring.save(team)
        dismiss()
    }
}

/// Multi-select list of roster players to add to a team.
private struct RosterPicker: View {
    let players: [ScoringPlayer]
    let onAdd: ([PlayerID]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picked: [PlayerID] = []
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(filtered) { p in
                    Button {
                        if let i = picked.firstIndex(of: p.id) { picked.remove(at: i) } else { picked.append(p.id) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.name).foregroundStyle(CRColor.textPrimary)
                                Text(p.detailLine).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                            }
                            Spacer()
                            Image(systemName: picked.contains(p.id) ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 22))
                                .foregroundStyle(picked.contains(p.id) ? CRColor.accent : CRColor.textTertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(picked.contains(p.id) ? .isSelected : [])
                    .listRowBackground(CRColor.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(CRColor.background)
            .searchable(text: $search, prompt: "Search players")
            .navigationTitle("Add players")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.tint(CRColor.textPrimary) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(picked.isEmpty ? "Add" : "Add \(picked.count)") { onAdd(picked); dismiss() }
                        .fontWeight(.semibold)
                        .disabled(picked.isEmpty)
                }
            }
        }
        .tint(CRColor.accent)
    }

    private var filtered: [ScoringPlayer] {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? players : players.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }
}
