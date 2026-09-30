#if DEBUG
import Foundation
import CRContract
import CRScoring

/// Debug-only launch flags for deterministic screenshots of the Me tab, e.g.
/// `-tab me -seedMeProfile -openMeSettings`
///
/// - `-clearMeProfile`: removes the profile (first-run state). Runs before seeding.
/// - `-seedMeProfile`: saves an example profile linked to the example player with the most runs,
///   loading the example teams first if the roster is empty.
/// - `-editMeProfile`: opens the profile sheet.
/// - `-openMeSettings`: opens Settings. `-openMeVideos`: opens Settings › My videos.
///   `-openAccount`: opens Account (see `AccountDebug` for the account flags).
/// - `-meScope mine|examples`: picks which sessions the progress section uses.
/// - `-meScrollTo progress|match`: scrolls to a section.
enum MeDebug {
    struct Launch {
        var path: [MeRoute] = []
        var editProfile = false
        var scope: MeProgressScope?
    }

    private static var didRun = false
    private static var args: [String] { ProcessInfo.processInfo.arguments }

    private static func value(_ name: String) -> String? {
        guard let i = args.firstIndex(of: name), i + 1 < args.count, !args[i + 1].hasPrefix("-") else { return nil }
        return args[i + 1]
    }

    static var scrollTarget: String? { value("-meScrollTo") }

    static func prepare(profiles: MeProfileStore, scoring: ScoringStore) -> Launch? {
        guard !didRun else { return nil }
        didRun = true
        if args.contains("-clearMeProfile") { profiles.reset() }
        if args.contains("-seedMeProfile") {
            if scoring.players.isEmpty { scoring.loadExampleData() }
            let linked = scoring.players.max {
                scoring.batting($0.id).runs < scoring.batting($1.id).runs
            }
            profiles.save(MeProfile(name: linked?.name ?? "Sam Carter", battingHand: .right, level: .club,
                                    format: .t20, role: .batter, linkedPlayerID: linked?.id))
        }
        var launch = Launch()
        if args.contains("-openMeSettings") { launch.path = [.settings] }
        if args.contains("-openMeVideos") { launch.path = [.settings, .videos] }
        if args.contains("-openAccount") { launch.path = [.account] }
        launch.editProfile = args.contains("-editMeProfile")
        launch.scope = value("-meScope").flatMap { raw in
            switch raw.lowercased() {
            case "mine": .mine
            case "examples": .examples
            default: nil
            }
        }
        return launch
    }
}
#endif
