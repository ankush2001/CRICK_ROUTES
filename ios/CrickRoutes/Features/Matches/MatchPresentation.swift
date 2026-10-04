import SwiftUI
import CRScoring
import CRDesign

/// Display text for scoring values. Pure formatting of engine output; no cricket rules.
enum MatchText {
    /// "45-3"
    static func score(_ inn: InningsState) -> String { "\(inn.runs)-\(inn.wickets)" }

    /// "HOM 45-3 (8.2)"
    static func scoreLine(_ inn: InningsState, in match: Match) -> String {
        "\(match.team(inn.battingTeam)?.shortName ?? inn.battingTeam.rawValue) \(score(inn)) (\(inn.oversText))"
    }

    static func rate(_ value: Double?) -> String {
        value.map { String(format: "%.2f", $0) } ?? "—"
    }

    static func strikeRate(_ value: Double?) -> String {
        value.map { String(format: "%.1f", $0) } ?? "—"
    }

    /// "1.2-0-9-1" (overs-maidens-runs-wickets).
    static func figures(_ line: BowlerLine) -> String {
        "\(line.oversText)-\(line.maidens)-\(line.runsConceded)-\(line.wickets)"
    }

    /// "T20", "T10" or "8 overs"; a house-rules match says so first: "Box · 6 overs",
    /// "Gully · 5 overs", "House rules · 8 overs" (Cycle 2 #6).
    static func format(_ config: MatchConfig) -> String {
        let overs = switch config.oversPerInnings {
        case 10, 20: "T\(config.oversPerInnings)"
        case 1: "1 over"
        default: "\(config.oversPerInnings) overs"
        }
        guard config.usesHouseRules else { return overs }
        let tag = switch config.format {
        case .box?: "Box"
        case .gully?: "Gully"
        default: "House rules"
        }
        return "\(tag) · \(overs)"
    }

    /// Short label for a ball chip: "•", "1", "4", "W", "wd", "wd+1", "nb+4", "2b", "1lb".
    static func chip(_ ball: BallEvent) -> String {
        var base: String
        switch ball.extra {
        case .wide: base = ball.extraRuns > 0 ? "wd+\(ball.extraRuns)" : "wd"
        case .noBall:
            let runs = ball.batRuns + ball.extraRuns
            base = runs > 0 ? "nb+\(runs)" : "nb"
        case .bye: base = "\(ball.extraRuns)b"
        case .legBye: base = "\(ball.extraRuns)lb"
        case nil: base = ball.batRuns == 0 ? "•" : "\(ball.batRuns)"
        }
        if let wall = ball.wall { base = wallChip(wall) + (ball.batRuns > 0 ? "\(ball.batRuns)" : "") }
        guard ball.wicket != nil else { return base }
        if ball.extra == nil && ball.batRuns == 0 && ball.wall == nil { return "W" }
        return base + " W"
    }

    /// "SW", "BW", "RF": a wall or roof hit on a ball chip.
    static func wallChip(_ wall: WallZone) -> String {
        switch wall {
        case .sideWall: "SW"
        case .backWall: "BW"
        case .roof: "RF"
        }
    }

    /// Spoken form of a ball chip for VoiceOver.
    static func spoken(_ ball: BallEvent) -> String {
        var parts: [String] = []
        switch ball.extra {
        case .wide: parts.append(ball.extraRuns > 0 ? "wide plus \(ball.extraRuns)" : "wide")
        case .noBall: parts.append(ball.batRuns + ball.extraRuns > 0 ? "no ball plus \(ball.batRuns + ball.extraRuns)" : "no ball")
        case .bye: parts.append("\(ball.extraRuns) \(ball.extraRuns == 1 ? "bye" : "byes")")
        case .legBye: parts.append("\(ball.extraRuns) \(ball.extraRuns == 1 ? "leg bye" : "leg byes")")
        case nil:
            if ball.isBoundary { parts.append(ball.batRuns == 6 ? "six" : "four") }
            else if ball.batRuns == 0 && ball.wicket == nil { parts.append("dot ball") }
            else if ball.batRuns > 0 { parts.append("\(ball.batRuns) \(ball.batRuns == 1 ? "run" : "runs")") }
        }
        if let wall = ball.wall { parts.append("off the \(wall.name)") }
        if ball.wicket != nil { parts.append("wicket") }
        return parts.joined(separator: ", ")
    }

    /// "c Ravi b Sam", "run out (Ravi)", "not out", "retired hurt".
    static func dismissal(_ line: BatterLine, in match: Match) -> String {
        guard let w = line.dismissal else { return line.retiredHurt ? "retired hurt" : line.retiredAtCap ? "retired not out" : "not out" }
        let bowler = line.dismissedBy.map(match.name(of:))
        let fielder = w.fielder.map(match.name(of:))
        switch w.kind {
        case .bowled: return "b \(bowler ?? "—")"
        case .caught:
            if let f = w.fielder, f == line.dismissedBy { return "c & b \(bowler ?? "—")" }
            return fielder.map { "c \($0) b \(bowler ?? "—")" } ?? "caught b \(bowler ?? "—")"
        case .lbw: return "lbw b \(bowler ?? "—")"
        case .runOut: return fielder.map { "run out (\($0))" } ?? "run out"
        case .stumped: return fielder.map { "st \($0) b \(bowler ?? "—")" } ?? "stumped b \(bowler ?? "—")"
        case .hitWicket: return "hit wicket b \(bowler ?? "—")"
        case .retiredOut: return "retired out"
        case .obstructingField: return "obstructing the field"
        }
    }

    static func kindName(_ kind: DismissalKind) -> String {
        switch kind {
        case .bowled: "Bowled"
        case .caught: "Caught"
        case .lbw: "LBW"
        case .runOut: "Run out"
        case .stumped: "Stumped"
        case .hitWicket: "Hit wicket"
        case .retiredOut: "Retired out"
        case .obstructingField: "Obstructing"
        }
    }

    /// "Wd 5, Nb 2, B 3, Lb 2"
    static func extras(_ e: Extras) -> String {
        "wd \(e.wides), nb \(e.noBalls), b \(e.byes), lb \(e.legByes)"
    }

    /// "Target 133 · Need 87 off 70" for a chase in progress, else `nil`.
    static func chase(_ inn: InningsState) -> String? {
        guard let target = inn.target else { return nil }
        guard let need = inn.runsNeeded else { return "Target \(target)" }
        return "Need \(need) off \(inn.ballsRemaining) \(inn.ballsRemaining == 1 ? "ball" : "balls")"
    }
}

extension Match {
    /// The match's result, live score line or setup state, for lists.
    var headline: String { headline(try? state()) }

    /// `headline` from an already-replayed state (lists pass the store's cached one).
    func headline(_ state: MatchState?) -> String {
        guard let state else { return "Couldn't read this match" }
        if let result = state.result { return result.text(teams: teams) }
        if let inn = state.currentInnings, !inn.isComplete, let need = inn.runsNeeded {
            let name = team(inn.battingTeam)?.name ?? inn.battingTeam.rawValue
            return "\(name) need \(need) off \(inn.ballsRemaining) \(inn.ballsRemaining == 1 ? "ball" : "balls")"
        }
        if state.prompt == .openers, state.innings.count == 1 { return "Innings break" }
        return "In progress"
    }

    var title: String {
        "\(team(config.teamA)?.name ?? config.teamA.rawValue) v \(team(config.teamB)?.name ?? config.teamB.rawValue)"
    }

    var isLive: Bool { (try? state())?.result == nil }
}

extension ScoringTeam {
    /// The team colour from "#RRGGBB" (grey if unreadable).
    var color: Color {
        var hex = colorHex.trimmingCharacters(in: .whitespaces)
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 6, let v = UInt32(hex, radix: 16) else { return Color.gray }
        return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

// MARK: - Shared views

/// One delivery in the over strip. Colour always comes with a distinct label and shape.
struct BallChip: View {
    let ball: BallEvent
    var isLatest = false
    var size: CGFloat = 34

    var body: some View {
        let label = MatchText.chip(ball)
        Text(label)
            .crNumberFont(label.count > 2 ? 12 : 15, weight: .bold)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(foreground)
            .frame(minWidth: size, minHeight: size)
            .padding(.horizontal, label.count > 2 ? 6 : 0)
            .background(background, in: shape)
            .overlay(shape.stroke(stroke, lineWidth: isLatest ? 2 : 1))
            .accessibilityLabel(MatchText.spoken(ball))
    }

    private var shape: some Shape {
        // Wickets are squares, extras are rounded rects, everything else circles.
        RoundedRectangle(cornerRadius: ball.wicket != nil ? 6 : ball.extra != nil ? 10 : size / 2, style: .continuous)
    }

    private var foreground: Color {
        if ball.wicket != nil { return CRColor.Contact.onBeaten }
        if ball.isBoundary { return CRColor.onAccent }
        if ball.extra != nil { return CRColor.warning }
        return CRColor.textPrimary
    }

    private var background: Color {
        if ball.wicket != nil { return CRColor.Contact.beaten }
        if ball.isBoundary { return CRColor.Contact.middled }
        if ball.extra != nil { return CRColor.warning.opacity(0.14) }
        return CRColor.surface
    }

    private var stroke: Color {
        if isLatest { return CRColor.accent }
        return ball.extra != nil && ball.wicket == nil ? CRColor.warning.opacity(0.5) : CRColor.surfaceStroke
    }
}

/// Team colour dot plus short name.
struct TeamBadge: View {
    let team: ScoringTeam?
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(team?.color ?? CRColor.textTertiary).frame(width: 10, height: 10)
            Text(team?.shortName ?? "—").font(CRFont.micro).tracking(0.6).foregroundStyle(CRColor.textSecondary)
        }
        .fixedSize()
        .accessibilityHidden(true)
    }
}

/// A transient, kind error banner.
struct ScoringMessageBanner: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.circle.fill")
            .font(CRFont.callout.weight(.medium))
            .foregroundStyle(CRColor.textPrimary)
            .padding(.horizontal, CRSpacing.m).padding(.vertical, CRSpacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CRColor.warning.opacity(0.18), in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous).stroke(CRColor.warning.opacity(0.5), lineWidth: 1))
            .accessibilityAddTraits(.isStaticText)
    }
}
