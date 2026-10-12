# Crick Routes Scoring — spec v0.1

> **Current context — 2026-10-12:** Scoring rules and the event contract remain the authority. The active engine is TypeScript in `packages/core/src/scoring/`, with React Native screens and revision-checked SQLite persistence in `mobile/`. Swift journal/file-store references below describe the preserved client and required legacy-import semantics. See [legacy data](migration/legacy-local-data.md).

Match scoring, teams, players and career stats, alongside video analysis. The goal is the scoring
depth people expect from apps like CricHeroes, with a much simpler scoring experience. The
product identity, flows and visuals are our own.

## 1. Product principles

| Principle | In practice |
|---|---|
| **Score with one thumb** | The scoring pad is the whole screen: big 0·1·2·3·4·6 keys, one row for extras, one Wicket key, **Undo always visible**. |
| **Never block the game** | Casual matches need no setup. Players can stay "Batter 3" and be named later. Everything works offline. |
| **Smart defaults** | Automatic strike rotation. The next bowler is asked for only at the end of an over, and the last bowler is filtered out. The new-batter prompt lists only players still to bat. |
| **Wicket in ≤ 3 taps** | Wicket → how out → (fielder / which batter, only when needed). |
| **Everything derives from events** | Scorecards, stats and results are always recomputed from the ball-by-ball events, so they can never drift apart. Undo removes the last event. |
| **Stats you can trust** | Every stat has one exact definition (§6). An average with no dismissals shows "—", never infinity. |
| **Connected to video** | Later: a scored ball can link to a video-analysis delivery, so match stats and technique share one player profile. |

**V1 scope:** local teams and players, limited-overs matches (1 innings each), ball-by-ball
scoring, live and full scorecards, match result, player career stats and simple leaderboards.

**Not in V1:** tournaments, multi-day/Test cricket, online sync and sharing, live streaming,
commentary, free hits (except as a house rule, §9), DLS.

## 2. Architecture: event sourcing

```
MatchEvent[] ──reduce──▶ MatchState (innings, batters, bowlers, needs-prompts, result)
      ▲                        │
  record / undo                ├──▶ Scorecard (batting, bowling, extras, FoW, overs)
                               └──▶ CareerStats (aggregated over many matches)
```

- `Match` = `MatchConfig` + `[MatchEvent]`. **State is never stored**; it is computed by replaying the events.
- `record(_:)` validates an event against the current state and throws `ScoringError` if it's illegal (for example, a delivery while a new batter is still needed).
- `undo()` removes the last event. It is always safe, because state is recomputed.
- **Editing a past ball** (contract v0.3, Cycle 1 #4): a `.correction` event is appended that references the ball, overs or players it fixes. Nothing recorded is rewritten; replay applies corrections first, so every scorecard and stat follows, and the change log is rebuilt from them. A correction that would make the match illegal is rejected with a plain reason. Rules: [contract/scoring/README.md](../contract/scoring/README.md#v03-additions).
- **Never lose a match** (Cycle 1 #5): every save is first appended to the match's journal (`MatchJournal`: one JSON line per ball, undo or correction, `fsync`'d), then the match file is replaced atomically (temp file, `fsync`, rename; `DurableFile`). At launch the app's `ScoringFiles` replays each journal: when the match file is missing, cut short, not valid JSON or older than the journal, the match comes back from the journal (a torn last line is dropped, a damaged file is moved to `Scoring/Unreadable/`). All writes go through one lock, and the scoring pad saves only on top of the revision it has seen (`ScoringStore.save(_:ifRevision:)`), so the pad and the edit sheet never overwrite each other. Rolling local backups (`ScoringBackups`, `Scoring/Backups/`, last 10, 25 MB cap, on this phone only) can be restored from Settings › Backups. The scorecard exports a PDF scorecard and a ball-by-ball CSV (`MatchExport*`), edited balls marked, change log included.
- Current shared reducer: TypeScript in `packages/core/src/scoring/`. Preserved Swift `CRScoring` and Kotlin `android/core-scoring` implementations provide compatibility references; all use the scoring golden fixtures (§7).

## 3. Swift API (module `CRScoring`) — the contract between workstreams

Names and shapes below are binding. Implementations may add helpers but must not rename these.

```swift
public struct PlayerID: Hashable, Codable, Sendable { public var rawValue: String }
public struct TeamID:   Hashable, Codable, Sendable { public var rawValue: String }

public enum PlayerRole: String, Codable, Sendable { case batter, bowler, allRounder, wicketKeeper }
public enum BowlingStyle: String, Codable, Sendable { case pace, spin, none }

public struct ScoringPlayer: Codable, Sendable, Identifiable, Hashable {
    public var id: PlayerID; public var name: String
    public var role: PlayerRole?; public var battingHand: BattingHand?   // CRContract.BattingHand
    public var bowlingStyle: BowlingStyle?
}

public struct ScoringTeam: Codable, Sendable, Identifiable, Hashable {
    public var id: TeamID; public var name: String; public var shortName: String
    public var colorHex: String; public var playerIDs: [PlayerID]
}

public struct MatchConfig: Codable, Sendable {
    public var id: String
    public var teamA: TeamID; public var teamB: TeamID
    public var oversPerInnings: Int            // e.g. 20
    public var ballsPerOver: Int = 6
    public var playersPerSide: Int             // all out at playersPerSide - 1 wickets
    public var maxOversPerBowler: Int?         // nil = no limit
    public var wideRuns: Int = 1; public var noBallRuns: Int = 1
    public var date: Date; public var venue: String?
}

public enum TossDecision: String, Codable, Sendable { case bat, bowl }
public enum ExtraKind: String, Codable, Sendable { case wide, noBall, bye, legBye }
public enum DismissalKind: String, Codable, Sendable {
    case bowled, caught, lbw, runOut, stumped, hitWicket, retiredOut, obstructingField
}

public struct Wicket: Codable, Sendable, Hashable {
    public var kind: DismissalKind
    public var batter: PlayerID          // who is out (non-striker possible for run out)
    public var fielder: PlayerID?        // catcher / run-out fielder / keeper
}

public struct BallEvent: Codable, Sendable, Hashable {
    public var batRuns: Int              // runs credited to the striker (0 for byes/leg byes/wides)
    public var extra: ExtraKind?
    public var extraRuns: Int            // runs run on byes/leg byes, or extra runs on a wide/no-ball
                                         // beyond the automatic penalty
    public var isBoundary: Bool          // batRuns 4 or 6 reached the rope
    public var wicket: Wicket?
}

public enum MatchEvent: Codable, Sendable, Hashable {
    case toss(winner: TeamID, decision: TossDecision)
    case startInnings(batting: TeamID, striker: PlayerID, nonStriker: PlayerID, bowler: PlayerID)
    case ball(BallEvent)
    case newBatter(PlayerID)
    case newBowler(PlayerID)
    case retiredHurt(PlayerID)           // not out, can return (V1: does not return)
    case swapStrike                      // manual correction
    case endInnings                      // declared / abandoned
}

public struct Match: Codable, Sendable, Identifiable {
    public var id: String { config.id }
    public var config: MatchConfig
    public var teams: [ScoringTeam]; public var players: [ScoringPlayer]
    public private(set) var events: [MatchEvent]
    public func state() throws -> MatchState
    public mutating func record(_ event: MatchEvent) throws   // validates, then appends
    public mutating func undo()                               // removes last event (no-op if empty)
}

public struct BatterLine: Sendable, Hashable {
    public var player: PlayerID; public var runs: Int; public var balls: Int
    public var fours: Int; public var sixes: Int
    public var dismissal: Wicket?; public var dismissedBy: PlayerID?   // bowler, when credited
    public var isOut: Bool { dismissal != nil }
    public var strikeRate: Double?                                      // nil when balls == 0
}

public struct BowlerLine: Sendable, Hashable {
    public var player: PlayerID; public var legalBalls: Int; public var maidens: Int
    public var runsConceded: Int; public var wickets: Int; public var wides: Int; public var noBalls: Int
    public var oversText: String          // "3.2"
    public var economy: Double?           // nil when legalBalls == 0
}

public struct Extras: Sendable, Hashable { public var wides, noBalls, byes, legByes: Int; public var total: Int }
public struct FallOfWicket: Sendable, Hashable { public var wicketNumber: Int; public var runs: Int; public var ballsIntoInnings: Int; public var batter: PlayerID }
public struct OverSummary: Sendable, Hashable { public var number: Int; public var bowler: PlayerID; public var runs: Int; public var wickets: Int; public var balls: [BallEvent] }

public struct InningsState: Sendable {
    public var battingTeam: TeamID; public var bowlingTeam: TeamID
    public var runs: Int; public var wickets: Int; public var legalBalls: Int
    public var extras: Extras
    public var batting: [BatterLine]       // in batting order
    public var bowling: [BowlerLine]       // in order of first over
    public var fallOfWickets: [FallOfWicket]
    public var overs: [OverSummary]
    public var target: Int?                // second innings only
    public var isComplete: Bool
    public var oversText: String           // "14.3"
    public var runRate: Double?
    public var requiredRunRate: Double?    // second innings only
}

public enum Prompt: Sendable, Hashable { case toss, openers, newBatter, newBowler, matchOver }

public struct MatchState: Sendable {
    public var innings: [InningsState]
    public var striker: PlayerID?; public var nonStriker: PlayerID?; public var bowler: PlayerID?
    public var prompt: Prompt?             // what the UI must ask next; nil = ready for a ball
    public var result: MatchResult?
}

public enum MatchResult: Sendable, Hashable {
    case won(team: TeamID, byRuns: Int)
    case wonByWickets(team: TeamID, wickets: Int, ballsRemaining: Int)
    case tie
    case noResult
    public func text(teams: [ScoringTeam]) -> String   // "Strikers won by 23 runs"
}

public enum ScoringError: Error, Equatable, Sendable {
    case notExpected(MatchEvent)          // e.g. .ball while prompt == .newBatter
    case unknownPlayer(PlayerID)
    case playerAlreadyOut(PlayerID)
    case bowlerCannotBowlConsecutiveOvers(PlayerID)
    case bowlerOverLimit(PlayerID)
    case invalidBall(String)              // e.g. caught off a wide, negative runs
    case matchOver
}

// Stats
public struct BattingCareer: Sendable, Hashable { matches, innings, notOuts, runs, balls, highest: Int; highestNotOut: Bool; fours, sixes, fifties, hundreds, ducks: Int; average: Double?; strikeRate: Double? }
public struct BowlingCareer: Sendable, Hashable { innings, legalBalls, runsConceded, wickets, maidens, fiveWicketHauls: Int; best: (wickets: Int, runs: Int)?; average: Double?; economy: Double?; strikeRate: Double? }
public enum CareerStats {
    public static func batting(_ player: PlayerID, in matches: [Match]) -> BattingCareer
    public static func bowling(_ player: PlayerID, in matches: [Match]) -> BowlingCareer
    public static func leaderboard(_ metric: LeaderboardMetric, players: [ScoringPlayer], matches: [Match], limit: Int) -> [(PlayerID, Double)]
}
public enum LeaderboardMetric { case runs, wickets, battingAverage, strikeRate, economy }
```
(`BowlingCareer.best` may be expressed as two fields if a tuple blocks `Hashable`.)

## 4. Laws implemented (V1)

1. **Legal ball** = not a wide and not a no-ball. An over ends after `ballsPerOver` legal balls.
2. **Wide:** the team scores `wideRuns + extraRuns`, all charged to the bowler (plus a wide count). The batter faces no ball. A wide can't be caught, bowled or LBW; run out and stumped are allowed.
3. **No-ball:** the team scores `noBallRuns + batRuns + extraRuns`. The batter is credited `batRuns` and the ball counts as faced (`balls + 1`). The bowler is charged `noBallRuns + batRuns` (byes and leg byes off a no-ball aren't charged to the bowler). Only run out and obstructing the field can dismiss.
4. **Bye / leg bye:** the team scores `extraRuns`. The batter faces the ball but gets no runs. The bowler isn't charged. It counts as a legal ball.
5. **Boundary:** `isBoundary` with `batRuns` 4 or 6 adds to the batter's fours or sixes.
6. **Strike:** the batters swap when the runs physically run (`batRuns + extraRuns`, excluding boundaries and the automatic penalty) are odd. They also swap after the last legal ball of an over (applied after the run swap).
7. **Bowler credit:** bowled, caught, LBW, stumped and hit wicket count for the bowler. Run out, retired out and obstructing the field don't.
8. **After a wicket** `prompt = .newBatter`, unless the innings is over. The new batter takes the dismissed batter's end. When caught (MCC 2022 law) the new batter takes strike, unless it was the last ball of the over.
9. **Runs on a run out** count up to the moment of dismissal (`batRuns`/`extraRuns` given in the event).
10. **Innings ends** when `wickets == playersPerSide - 1`, `legalBalls == oversPerInnings × ballsPerOver`, the target is reached (2nd innings), or `.endInnings` is recorded.
11. **Bowling limits:** the same bowler can't bowl consecutive overs. `maxOversPerBowler` is enforced when set.
12. **Maiden:** a completed over in which the bowler conceded 0 runs (byes and leg byes don't count).
13. **Result:** 2nd innings passes the target → the chasing side wins by `playersPerSide − 1 − wickets` wickets (plus balls remaining). Otherwise the side batting first wins by `target − 1 − runs` runs. Equal scores → tie.
14. **Fall of wicket** records the team score and the ball number at the time of the wicket.

## 5. Scoring UX (workstream C)

```
┌ STR 45-3 (8.2)  CRR 5.4  · Target 132 · Need 87 off 70 ┐   ← glass header, always visible
│ ▸ Asha 23 (18)   Ben 7 (9)                              │
│ Bowling: Ravi 1.2-0-9-1                                  │
│ This over: 1 · 4 · W · ·                                 │
├──────────────────────────────────────────────────────────┤
│  0   1   2   3                                           │   ← big keys
│  4   6   Wd  Nb                                          │
│  Bye LB  WICKET  ↶ Undo                                   │
└──────────────────────────────────────────────────────────┘
```
- Extras keys open a small sheet for runs (+0/+1/+2/+4) and then commit.
- Wicket → how out (grid) → fielder / which batter (only if needed) → pick the new batter.
- At the end of an over, a bottom sheet asks for the next bowler (the last bowler is greyed out) and shows the over summary.
- A haptic tap on every ball. Big boundary and wicket moments get a short volt flash.

## 6. Stat definitions

| Stat | Definition |
|---|---|
| Batting average | runs ÷ dismissals (innings − not outs); `nil` if no dismissals |
| Strike rate | runs ÷ balls × 100; `nil` if 0 balls |
| 50s / 100s | innings of 50–99 / ≥100 runs |
| Duck | dismissed for 0 |
| Bowling average | runs conceded ÷ wickets; `nil` if 0 wickets |
| Economy | runs conceded ÷ (legal balls ÷ ballsPerOver) |
| Bowling strike rate | legal balls ÷ wickets |
| Best | most wickets, then fewest runs |
| Matches | matches where the player was in either team's list |

Leaderboards apply a minimum-sample filter: averages need ≥ 3 innings, economy needs ≥ 30 legal balls.

## 7. Shared golden fixtures (parity with Android)

`contract/scoring/fixtures/*.json`, where each file is:
```jsonc
{ "description": "...", "match": { /* Match: config, teams, players, events */ },
  "expected": { "innings": [ { "runs": 143, "wickets": 6, "oversText": "20.0",
                               "extras": {...}, "batting": [...subset...], "bowling": [...] } ],
                "result": "Strikers won by 23 runs", "prompt": null } }
```
These must cover a normal T20 innings pair, wides and no-balls with runs, byes and leg byes, a run out of the non-striker, caught with a strike change, a maiden, all out, the target reached mid-over, a tie, a bowler blocked from consecutive overs, and undo.
The TypeScript core and preserved Swift/Kotlin test suites consume the golden fixtures and assert their expected scoring outcomes.

## 8. Navigation (after integration)

Tabs: **Home · Matches · Analyse · Teams · Me**
- **Matches:** live and recent matches, "New match", scorecards.
- **Analyse:** video analysis (current flow), plus the list of analysed sessions.
- **Teams:** teams and players, player profile (career stats, plus technique from video sessions).
- **Me:** your profile, batting progress and settings.

## 9. Box cricket and house rules (Cycle 2 #6, contract v0.4)

Urban box, turf and office cricket in India (docs/MARKET.md) plays short games with its own
rules. Match setup offers four **format presets**, each filling in sensible defaults that all stay
editable:

| Preset | Overs | A side | Overs per bowler | House rules |
|---|---|---|---|---|
| Standard | 20 (T20) | 11 | 4 | none (as before) |
| Box cricket | 6 | 6 | 2 | last man standing, side wall +1, back wall +2, roof = out, free hit |
| Gully / tennis ball | 5 | 8 | 2 | last man standing, retire at 25 (can return) |
| Custom | as set | as set | as set | any |

The rules (exact behaviour in [contract/scoring/README.md](../contract/scoring/README.md#v04-additions)):
balls per over; an overs-per-bowler cap (refused with "Ravi has bowled all 2 overs. Each bowler
can bowl at most 2 overs in this match. Pick someone else."); any number of players per side;
**last man standing** (the last batter bats alone and keeps strike; all out when they are out);
**wall and roof runs** (fixed runs for the side wall, back wall or roof, or out caught, e.g.
"roof = out"); **wides and no-balls** (runs per wide and no-ball, whether a no-ball is re-bowled,
an optional free hit); **retire at N runs** (retired not out, optionally allowed back once
everyone has batted).

- **Scoring pad:** one key per configured wall or roof above the keypad ("+1 Side wall",
  "OUT Roof"; the roof key says "+0" on a free hit). A "FREE HIT" mark shows by "This over", and a
  lone batter shows "Last man standing" instead of a partner. The new-batter sheet offers retired
  batters once everyone has batted, and says why.
- **Everywhere the match is shown:** the scorecard header, the share cards, the PDF and the CSV
  (plus a `wall` column) and the plain-text scorecard carry "House rules: …". Lists show
  "Box · 6 overs".
- **Stats separation:** a box, gully or house-rule match is tagged (`usesHouseRules`). Career
  stats, leaderboards, the Me card and team lists count **standard cricket only** by default.
  Leaderboards and the player profile offer "Standard only" (default), "Box and house rules" or
  "All" once a house-rule match exists. Formats are never mixed silently.
