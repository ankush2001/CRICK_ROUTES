# Team board

Work is split into **workstreams**. Each one has an owner, a branch and a set of directories it
owns. Agents (or people) work in parallel in separate git worktrees. The integrator (Claude, in
the main session) reviews each branch, merges it to `main` and updates [CHANGELOG.md](../CHANGELOG.md).

## Workstreams

| # | Stream | Owner | Branch | Owns | Depends on | Status |
|---|---|---|---|---|---|---|
| A | Batting analytics: skill metrics, drills, Review Deck | agent `analytics` | `feature/batting-analytics` | `CRDomain/Metrics*`, `CRDomain/Drills*`, `contract/config/{metrics,drills}.v1.json`, `Features/Analysis/{Skills*,Drill*,ReviewDeck*}` | — | 🟡 in progress |
| B | Scoring engine (`CRScoring`) + golden fixtures | agent `scoring-core` | `feature/scoring-engine` | `CRCore/Sources/CRScoring`, `CRCore/Tests/CRScoringTests`, `contract/scoring/` | [SCORING.md](SCORING.md) §3–4, §7 | 🟡 in progress |
| C | Match scoring UI (setup, scoring pad, scorecard) | wave 2 | `feature/scoring-ui` | `Features/Matches/` | B | ⚪ waiting on B |
| D | Teams, players, career stats & leaderboards UI | wave 2 | `feature/teams-stats-ui` | `Features/Teams/` | B | ⚪ waiting on B |
| E | Android foundation (Kotlin/Compose) | later | `feature/android-foundation` | `android/` | contract | ⚪ not started |

Status key: ⚪ not started · 🟡 in progress · 🔵 in review · 🟢 merged

## Workspaces

`git worktree` can't be used while the repo lives in iCloud-synced `~/Documents`: git's
bulk object reads fail with `mmap failed: Operation canceled`. Until the repo moves (to
`~/Developer/CRICK_ROUTES` or a GitHub clone), each stream gets a baseline copy of `main`
under `~/Developer/crick-routes-worktrees/<stream>`, commits there, and the integrator
imports the commits with `git format-patch` / `git am`.

## Shared files (integrator only)

These are edited only while merging, so parallel branches don't conflict:
`Package.swift` (except stream B, which adds its own target), `App/CrickRoutesApp.swift` (tabs),
`App/AppEnvironment.swift`, `Makefile`, `CHANGELOG.md`, `docs/PLAN.md`.

## Rules for every contributor

1. Stay inside your owned directories. If you need a shared file changed, describe the change in your final report.
2. The Xcode project uses **synchronized folders**: new Swift files under `ios/CrickRoutes/` are picked up automatically. Never edit `project.pbxproj` by hand; regenerate it with `ios/tools/gen_pbxproj.py`.
3. The repo lives in iCloud-synced `~/Documents`, so **build output must go outside it**:
   `swift test --scratch-path $TMPDIR/cr-<you>/pkg` and `xcodebuild … -derivedDataPath $TMPDIR/cr-<you>/dd`.
4. Tests come with the code, using Swift Testing (`import Testing`). All existing tests must still pass (`make test`).
5. Keep the product's honesty rules: cautious wording, show confidence and sample size, and never invent numbers the data doesn't support.
6. Small, logical commits with clear messages, ending with the `Co-Authored-By` trailer.
7. Final report: what you built, how you verified it, anything not done, and any shared-file changes needed.
