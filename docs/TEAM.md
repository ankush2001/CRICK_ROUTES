# Team board

Who's who (named agents, three owners, teams) is in [COMPANY.md](COMPANY.md). Work is split into **workstreams**. Each one has an owner, a branch and a set of directories it
owns. Agents (or people) work in parallel in separate git worktrees. The integrator (Claude, in
the main session) reviews each branch, merges it to `main` and updates [CHANGELOG.md](../CHANGELOG.md).

## Workstreams

| # | Stream | Owner | Branch | Owns | Depends on | Status |
|---|---|---|---|---|---|---|
| A | Batting analytics: skill metrics, drills, Review Deck | agent `analytics` | `feature/batting-analytics` | `CRDomain/Metrics*`, `CRDomain/Drills*`, `contract/config/{metrics,drills}.v1.json`, `Features/Analysis/{Skills*,Drill*,ReviewDeck*}` | — | 🟢 merged (m7) |
| B | Scoring engine (`CRScoring`) + golden fixtures | agent `scoring-core` | `feature/scoring-engine` | `CRCore/Sources/CRScoring`, `CRCore/Tests/CRScoringTests`, `contract/scoring/` | [SCORING.md](SCORING.md) §3–4, §7 | 🟢 merged (m6) |
| C | Match scoring UI (setup, scoring pad, scorecard) | agent `scoring-ui` | `feature/scoring-ui` | `Features/Matches/` | B | 🟢 merged (m8, PR #1) |
| D | Teams, players, career stats & leaderboards UI | agent `teams-stats` | `feature/teams-stats-ui` | `Features/Teams/` | B | 🟢 merged (m9, PR #2) |
| F | Me tab: profile, progress across sessions, settings (Phase 14) | agent `me-tab` | `feature/me-tab` | `Features/Me/` | A | 🟢 merged (m11, PR #4) |
| G | Link video analysis to players (Technique on profiles) | agent `video-link` | `feature/video-player-link` | `Features/NewAnalysis/`, `Features/Teams/PlayerProfile*`, `Data/LocalSessionStore.swift` | A, D, F | 🟢 merged (m12, PR #5) |
| I | Accounts: login/logout, onboarding, profile ([SOCIAL.md](SOCIAL.md)) | agent `accounts` | `feature/accounts` | `Features/Account/`, `Data/Auth*` | H | 🟢 merged (m14, PR #7) |
| J | Scoring collab: shot map, QR share/scan, roles, mobile invites ([SOCIAL.md](SOCIAL.md)) | agent `scoring-collab` | `feature/scoring-collab` | `Features/Matches/`, `Features/Teams/` (share/scan), `CRScoring` (additive) | H | 🟢 merged (m15, PR #8) |
| L | Market analysis ([MARKET.md](MARKET.md)) | Kabir (Growth) | `feature/market-analysis` | `docs/MARKET.md` | — | 🟢 merged (PR #9) |
| M | Firebase backend, sign-in, sync, live following | Zara, Leo (Platform) | `feature/firebase` | `Data/Auth*`, `Data/Sync*`, `firebase/` | founder's Firebase setup (for going live) | 🟢 foundation merged (m19, PR #16); founder sets up the console (docs/FIREBASE.md); Leo building sync and live following |
| N | Real batting analysis: pose engine, data, models, AI coach | Ravi, Nia, Kenji, Sam (Vision Lab) | `feature/pose-engine` | `CREngines/Pose*`, `ml/`, `docs/ML.md` | K merged | 🟡 phase 1 merged (m17, PR #14); next: Nia evaluation set (Cycle 2) |
| O | Improvements, new features, UI and accessibility: **[Cycle 1 plan](IDEAS.md#cycle-1-plan)** (#10 badge → #4 edit any ball → #5 never lose a match → #14 share cards → #19 "Why I got out" → #13 promise) | Mei, Theo, Ivy, Jai (Design Studio) with Omar, Priya, Lena | one `feature/<idea>` per PR | per idea | L | 🟡 Cycle 1 approved by founder; #10 badge merged (PR #13); #4 merged (m18, PR #15); #5 merged (m20, PR #17); #14 share cards in progress (Priya) |
| K | App test targets, test sandbox, unit + UI tests ([TESTING.md](TESTING.md)) | agent `app-tests` | `feature/app-tests` | `ios/CrickRoutesTests/`, `ios/CrickRoutesUITests/` | all | 🟢 merged (m16, PR #12) |
| E | Android foundation (Kotlin/Compose) | later | `feature/android-foundation` | `android/` | contract | ⚪ not started |

Status key: ⚪ not started · 🟡 in progress · 🔵 in review · 🟢 merged

## Workspaces and merging (GitHub flow)

1. Each stream works in a `git worktree` under `~/Developer/crick-routes-worktrees/<stream>`, on the branch `feature/<stream>`.
2. When the stream is done, the integrator pushes the branch and opens a **pull request** on GitHub.
3. **GitHub Actions CI** (`.github/workflows/ci.yml`) validates the contract, runs every Swift package test, builds the app and runs the app unit tests on GitHub's machines (UI tests only with the `run-ui-tests` label or a manual run; see TESTING.md › CI cost). The integrator also runs `make test` and a quick check on the simulator locally.
4. The PR is merged only when both are green.
5. The branch, the worktree and its `$TMPDIR/cr-<stream>` build files are then deleted, which keeps the Mac's disk free.

## Shared files (integrator only)

These are edited only while merging, so parallel branches don't conflict:
`Package.swift` (except stream B, which adds its own target), `App/CrickRoutesApp.swift` (tabs),
`Data/ScoringStore.swift` (shared by C and D: request additions in your report),
`App/AppEnvironment.swift`, `Makefile`, `CHANGELOG.md`, `docs/PLAN.md`.

## Rules for every contributor

1. Stay inside your owned directories. If you need a shared file changed, describe the change in your final report.
2. The Xcode project uses **synchronized folders**: new Swift files under `ios/CrickRoutes/` are picked up automatically. Never edit `project.pbxproj` by hand; regenerate it with `ios/tools/gen_pbxproj.py`.
3. Use your own build folders so parallel builds don't collide:
   `swift test --scratch-path $TMPDIR/cr-<you>/pkg` and `xcodebuild … -derivedDataPath $TMPDIR/cr-<you>/dd`.
4. **One simulator:** "iPhone 17 Pro" (C7E7F7DA-8CA1-492C-B363-7D977CACEC3D) is shared by the user and the agents, so only one agent runs at a time. Reinstall the latest `main` build (`make run-ios`) when you're done. Delete your `$TMPDIR/cr-<stream>` build folder when you finish, because disk space is tight.
5. Tests come with the code, using Swift Testing (`import Testing`). All existing tests must still pass (`make test`).
6. Keep the product's honesty rules: cautious wording, show confidence and sample size, and never invent numbers the data doesn't support.
7. Small, logical commits with clear messages, ending with the `Co-Authored-By` trailer.
8. Final report: what you built, how you verified it, anything not done, and any shared-file changes needed.
