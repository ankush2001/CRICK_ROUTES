import SwiftUI
import CRScoring
import CRDesign

/// Navigation inside the Teams tab.
enum TeamsRoute: Hashable {
    case team(TeamID)
    case player(PlayerID)
    case scorecard(String)
}

/// Editors, presented as sheets.
enum TeamsSheet: Identifiable, Hashable {
    case newTeam
    case editTeam(TeamID)
    case newPlayer
    case editPlayer(PlayerID)

    var id: String {
        switch self {
        case .newTeam: "newTeam"
        case .editTeam(let id): "team-\(id.rawValue)"
        case .newPlayer: "newPlayer"
        case .editPlayer(let id): "player-\(id.rawValue)"
        }
    }
}

extension Color {
    /// A team colour from "#RRGGBB" (grey if unreadable).
    init(teamHex: String) {
        var hex = teamHex.trimmingCharacters(in: .whitespaces)
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 6, let v = UInt32(hex, radix: 16) else { self = .gray; return }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

/// Initials in a circle of the player's team colour.
struct PlayerAvatar: View {
    let player: ScoringPlayer
    var color: Color = CRColor.textTertiary
    var size: CGFloat = 40

    var body: some View {
        Text(player.initials)
            .font(.system(size: max(12, size * 0.36), weight: .bold, design: .rounded))
            .foregroundStyle(CRColor.textPrimary)
            .frame(width: size, height: size)
            .background(color.opacity(0.28), in: Circle())
            .overlay(Circle().stroke(color.opacity(0.8), lineWidth: 1.5))
            .accessibilityHidden(true)
    }
}

/// Marks example data so it's never mistaken for a real team.
struct ExampleTag: View {
    var body: some View {
        Text("Example")
            .font(CRFont.micro).tracking(0.4).textCase(.uppercase)
            .foregroundStyle(CRColor.simulated)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(CRColor.simulated.opacity(0.14), in: Capsule())
            .accessibilityLabel("Example data")
    }
}

/// W / L / T squares for recent results. Letter and colour together, never colour alone.
struct ResultStrip: View {
    let results: [Character]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(results.enumerated()), id: \.offset) { _, r in
                Text(String(r))
                    .crNumberFont(12, weight: .bold)
                    .foregroundStyle(r == "W" ? CRColor.onAccent : CRColor.textPrimary)
                    .frame(width: 22, height: 22)
                    .background(color(r), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Recent results: " + results.map { r in r == "W" ? "won" : r == "L" ? "lost" : "tied" }.joined(separator: ", "))
    }

    private func color(_ r: Character) -> Color {
        switch r {
        case "W": CRColor.Contact.middled
        case "L": CRColor.Contact.beaten.opacity(0.75)
        default: CRColor.surfaceStroke
        }
    }
}

/// A labelled number in a stats grid. Missing values arrive as "—".
struct StatCell: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .crNumberFont(19, weight: .semibold)
                .foregroundStyle(value == StatText.none ? CRColor.textTertiary : CRColor.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label).font(CRFont.caption).foregroundStyle(CRColor.textSecondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value == StatText.none ? "not available" : value)")
    }
}

/// Plain search field (the Teams home hides the navigation bar, so no `.searchable`).
struct TeamsSearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: CRSpacing.xs) {
            Image(systemName: "magnifyingglass").foregroundStyle(CRColor.textTertiary)
            TextField(prompt, text: $text)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .foregroundStyle(CRColor.textPrimary)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(CRColor.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .font(CRFont.body)
        .padding(.horizontal, CRSpacing.s)
        .frame(minHeight: 44)
        .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1))
    }
}

extension ScoringStore {
    /// Roster teams the player belongs to, in roster order.
    func teams(containing player: PlayerID) -> [ScoringTeam] {
        teams.filter { $0.playerIDs.contains(player) }
    }

    /// Colour of the player's first team, for avatars.
    func color(for player: PlayerID) -> Color {
        teams(containing: player).first.map { Color(teamHex: $0.colorHex) } ?? CRColor.textTertiary
    }

    /// W/L/T letters for the team's most recent completed matches, oldest first.
    func recentResults(for team: TeamID, limit: Int = 5) -> [Character] {
        let letters: [Character] = matchesByDate
            .filter { $0.config.teamA == team || $0.config.teamB == team }
            .compactMap { match in
                guard let result = state(of: match)?.result else { return nil }
                guard let winner = result.winner else { return "T" }
                return winner == team ? "W" : "L"
            }
        return Array(letters.prefix(limit).reversed())
    }

    // MARK: Example data

    var hasExampleData: Bool {
        teams.contains { ExampleData.isExample($0.id) }
            || players.contains { ExampleData.isExample($0.id) }
            || matches.contains { ExampleData.isExample(matchID: $0.id) }
    }

    /// Adds the example teams, players and matches (replacing any earlier copy of them).
    func loadExampleData(now: Date = Date()) {
        let content = ExampleData.make(now: now)
        for player in content.players { save(player) }
        for team in content.teams { save(team) }
        for match in content.matches { save(match) }
    }

    /// Removes every example team, player and match. The user's own data is untouched.
    func removeExampleData() {
        for match in matches where ExampleData.isExample(matchID: match.id) { deleteMatch(match.id) }
        for team in teams where ExampleData.isExample(team.id) { deleteTeam(team.id) }
        for player in players where ExampleData.isExample(player.id) { deletePlayer(player.id) }
    }
}

/// A grid of `StatCell`s: four across, two across at accessibility text sizes.
struct StatGrid: View {
    let items: [(String, String)]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: CRSpacing.s, alignment: .topLeading),
                                 count: typeSize.isAccessibilitySize ? 2 : 4),
                  alignment: .leading, spacing: CRSpacing.s) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                StatCell(value: item.0, label: item.1)
            }
        }
    }
}
