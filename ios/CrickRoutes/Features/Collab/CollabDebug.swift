#if DEBUG
import Foundation
import UIKit
import CRContract
import CRScoring

/// Debug-only launch flags for screenshots of scoring collaboration (stream J), e.g.
/// `-tab matches -demoLiveMatch -demoShots -openScoring -openFieldMap`
///
/// - `-demoShots`: adds deterministic placements to every stored ball with runs off the bat
///   that has none (demo and example matches), so wagon wheels have data.
/// - `-demoLeftHander`: makes the live demo match's current striker a left-hander.
/// - `-shotMode always|boundaries|never`: the "ask where the ball went" setting.
/// - `-openFieldMap`: on the scoring screen, opens the field map for the last ball with runs.
/// - `-openMatchShare match|handover`: on the scoring screen, opens that share QR.
/// - `-viewOnly snapshot|handedOver`: marks the live match view only on this phone.
/// - `-clearViewOnly`: removes every view-only mark.
/// - `-openTeamShare`: on a team's page (`-openTeam <i>`), opens its share QR.
/// - `-scanCode <code>`, `-scanCodeFile <path>`, `-scanImage <path>`: opens Scan QR on the
///   current tab (`-tab matches|teams`) with that code, the code in a text file, or the first
///   QR found in an image file (the photo path, without the picker).
/// - `-exportShareCode team|match|handover <dir>`: writes `<kind>.txt` and `<kind>.png` for the
///   first team / live match into `<dir>` (to feed `-scanImage` or `simctl addmedia`).
@MainActor
enum CollabDebug {
    private static var didPrepareMatches = false
    private static var didPrepareTeams = false
    private static let args = ProcessInfo.processInfo.arguments

    static func flag(_ name: String) -> Bool { args.contains(name) }

    static func value(_ name: String) -> String? {
        guard let i = args.firstIndex(of: name), i + 1 < args.count, !args[i + 1].hasPrefix("-") || Int(args[i + 1]) != nil else { return nil }
        return args[i + 1]
    }

    struct MatchesLaunch {
        var path: [MatchRoute]?
        var scanCode: String?
    }

    static func prepareMatches(env: AppEnvironment) -> MatchesLaunch? {
        guard !didPrepareMatches else { return nil }
        didPrepareMatches = true
        prepareCommon(env: env)
        var launch = MatchesLaunch()
        if LaunchOptions.tab == "matches" { launch.scanCode = scanCode() }
        return launch.path == nil && launch.scanCode == nil ? nil : launch
    }

    /// The code to open Scan QR with on the Teams tab, if any.
    static func prepareTeams(env: AppEnvironment) -> String? {
        guard !didPrepareTeams else { return nil }
        didPrepareTeams = true
        prepareCommon(env: env)
        return LaunchOptions.tab == "teams" ? scanCode() : nil
    }

    private static func prepareCommon(env: AppEnvironment) {
        if let mode = value("-shotMode").flatMap(ShotPromptMode.init(rawValue:)) {
            DataLocation.defaults.set(mode.rawValue, forKey: ShotPromptMode.storageKey)
        }
        if flag("-demoShots") { addDemoShots(env.scoring) }
        if flag("-demoLeftHander"), var live = env.scoring.liveMatch, let striker = try? live.state().striker,
           let i = live.players.firstIndex(where: { $0.id == striker }) {
            live.players[i].battingHand = .left
            env.scoring.save(live)
        }
        if flag("-clearViewOnly") { for id in env.matchAccess.entries.keys { env.matchAccess.set(nil, for: id) } }
        if let raw = value("-viewOnly"), let access = MatchAccessStore.Access(rawValue: raw), let live = env.scoring.liveMatch {
            env.matchAccess.set(access, for: live.id)
        }
        if let kind = value("-exportShareCode"), let i = args.firstIndex(of: "-exportShareCode"), i + 2 < args.count {
            export(kind: kind, to: URL(fileURLWithPath: args[i + 2]), env: env)
        }
    }

    private static func scanCode() -> String? {
        if let code = value("-scanCode") { return code }
        if let path = value("-scanCodeFile") { return try? String(contentsOfFile: path, encoding: .utf8) }
        if let path = value("-scanImage"), let image = UIImage(contentsOfFile: path) {
            return QRCode.messages(in: image).first ?? "no QR code found in \(path)"
        }
        return nil
    }

    /// For `ScoringPad`: the field map request for the last ball with runs off the bat.
    static func fieldMapRequest(_ session: ScoringSession) -> ShotRequest? {
        guard flag("-openFieldMap") else { return nil }
        let events = session.match.events
        guard let i = events.lastIndex(where: { if case let .ball(b) = $0 { b.batRuns > 0 && b.extra == nil } else { false } }),
              case let .ball(ball) = events[i] else { return nil }
        var copy = session.match
        copy.setShot(ShotPlacement(angleDeg: 0, distance: .inner), forEventAt: i)
        let batter = copy.placedShots().last?.batter ?? session.state.striker ?? "?"
        return ShotRequest(eventIndex: i, batter: batter, runs: ball.batRuns, boundary: ball.isBoundary)
    }

    static var matchShareKind: ShareKind? { value("-openMatchShare").flatMap(ShareKind.init(rawValue:)) }

    // MARK: Demo placements

    /// Spreads shots around the field by runs: boundaries through cover and mid-wicket,
    /// singles square, twos into the gaps. Deterministic per ball index.
    static func addDemoShots(_ store: ScoringStore) {
        for var match in store.matches {
            var changed = false
            for (i, event) in match.events.enumerated() {
                guard case let .ball(ball) = event, ball.shot == nil, ball.extra == nil, ball.batRuns > 0 else { continue }
                let angles: [Int] = switch ball.batRuns {
                case 6: [-35, -60, 10, -150, 55]
                case 4: [60, 95, -70, 140, 30, -110]
                case 1: [-95, 85, -20, 25, -130, 120]
                default: [70, -55, 150, -160, 40]
                }
                let angle = angles[(i * 7) % angles.count] + ((i * 13) % 11) - 5
                let distance: ShotDistance = ball.isBoundary ? .boundary : ball.batRuns == 1 ? .inner : .outer
                var shot = ShotPlacement(angleDeg: angle, distance: distance)
                shot.type = ball.batRuns == 6 ? .loft : shot.region.defaultShot
                if match.setShot(shot, forEventAt: i) { changed = true }
            }
            if changed { store.save(match) }
        }
    }

    // MARK: Export

    private static func export(kind raw: String, to dir: URL, env: AppEnvironment) {
        guard let kind = ShareKind(rawValue: raw) else { return }
        let payload: SharePayload?
        switch kind {
        case .team:
            payload = env.scoring.teams.first.map { .team(TeamShare(team: $0, players: env.scoring.players(in: $0))) }
        case .match:
            payload = (env.scoring.liveMatch ?? env.scoring.matchesByDate.first).map { .match($0) }
        case .handover:
            payload = (env.scoring.liveMatch ?? env.scoring.matchesByDate.first).map { .handover($0, HandoverInfo(fromAccountID: env.currentAccountID)) }
        }
        guard let payload, let code = try? ShareCode.encode(payload, maxLength: nil) else { NSLog("[collab] nothing to export for \(raw)"); return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? code.write(to: dir.appendingPathComponent("\(raw).txt"), atomically: true, encoding: .utf8)
        if let png = QRCode.image(for: code)?.pngData() { try? png.write(to: dir.appendingPathComponent("\(raw).png")) }
        NSLog("[collab] exported \(raw) (\(code.utf8.count) chars) to \(dir.path)")
    }
}
#endif
