# Handoff: start here in a new chat / new machine

Read this first, then **[COMPANY.md](COMPANY.md) (the named agent team and the three owners)**, **[NEXT.md](NEXT.md) (what to do next, and the user's latest decisions)**, [PLAN.md](PLAN.md) (decisions log), [TEAM.md](TEAM.md) (workflow),
[SCORING.md](SCORING.md) (scoring spec), [DESIGN.md](DESIGN.md) and [PROGRESS.md](PROGRESS.md).
State as of **2026-09-30**.

## What Crick Routes is
A native iOS (SwiftUI) cricket app with an Android (Kotlin/Compose) version planned. It has two halves that will meet in one player profile:
1. **Video batting analysis:** pick or record → quality check → upload → analysis → pitch map, ball card, skills, insights, drills, Review Deck. The analytics engine is **simulated** (`MockAnalyticsEngine`) behind a versioned contract (`contract/`), so a real CV engine can replace it without UI changes.
2. **Match scoring and stats** (CricHeroes-style): event-sourced `CRScoring` engine, Matches tab (scoring pad, scorecards), and Teams tab (teams, players, career stats, leaderboards).

## Built so far (git tags)
`m0-plan` → `m1-contract` → `m2-domain-core` → `m3-design-system` → `m4-ios-foundation` →
`m5-video-workflow` → `m6-scoring-engine` → `m7-batting-analytics` → `m8-match-scoring` (PR #1) →
`m9-teams-stats` (PR #2) → `m10-home-live-match` (PR #3) → `m11-me-tab` (PR #4) →
`m12-video-player-link` (PR #5) → `m13-polish` (PR #6) → `m14-accounts` (PR #7) →
`m15-scoring-collab` (PR #8). 290 Swift tests plus contract validation. Details are in [CHANGELOG.md](../CHANGELOG.md).

## Repo map
| Path | What |
|---|---|
| `contract/` | Analysis contract (schema, zone/pattern/metric/drill configs, fixtures) and `contract/scoring/` (match JSON schema plus 11 golden matches). Shared with Android. |
| `ios/Packages/CRCore` | Pure Swift (Foundation only): `CRContract`, `CRDomain`, `CREngines`, `CRScoring`, with tests |
| `ios/Packages/CRDesign` | Design tokens and SwiftUI components |
| `ios/CrickRoutes/` | App: `App/` (tabs, `AppEnvironment` composition root), `Data/` (stores, auth), `Features/{Home,Analysis,NewAnalysis,Matches,Teams,Me,Account,Collab}` |
| `ios/CrickRoutesTests/`, `ios/CrickRoutesUITests/` | App unit tests (hosted, Swift Testing) and UI tests (XCTest); `make test-app` / `make test-ui` |
| `ios/tools/` | `gen_pbxproj.py` (regenerates the Xcode project; files are auto-included via synchronized folders), `make_test_clips.sh` |
| `.github/workflows/ci.yml`, `firebase.yml` | CI on code PRs and pushes to main: contract validation, `swift test`, app build and app unit tests on macOS. UI tests only on request (`run-ui-tests` label or a manual run). Docs-only changes skip CI; `firebase.yml` runs the rules tests on Ubuntu. See [TESTING.md › CI cost](TESTING.md#ci-cost) |

## How work gets done (works from anywhere)
1. Branch `feature/<thing>` from `main` (a git worktree locally, or a cloud session).
2. Build it and write tests. Keep `CRCore` pure so its tests run anywhere.
3. Push and open a PR. **GitHub Actions** runs every test and builds the app on a Mac runner, so no local Mac is needed to verify.
4. Merge when CI is green. Update [CHANGELOG.md](../CHANGELOG.md) (annotated tag `mN-…`), [TEAM.md](TEAM.md) and [PROGRESS.md](PROGRESS.md).

The repo is private and on GitHub Free, so **auto-merge is unavailable**: merge by hand with `gh pr merge <n> --merge`. macOS CI minutes are limited (about 200/month on free) and **ran out on 2026-10-04**: a code PR run takes about 5 minutes, about 12 with UI tests. Run `make test-app` and `make test-ui` locally before merging; while minutes are out, the founder approved verifying locally and merging (option 3).

**What still needs the Mac:** the iOS simulator (`make run-ios`) and installing on the iPhone (`make run-device`, free Apple ID team `DWUYVNLF2K`, device `00008150-001C1D543638C01C`; apps expire after 7 days). Installing on a phone without the Mac needs **TestFlight**, which requires a paid Apple Developer account.

## Commands (`make help`)
`make test` · `make test-app` · `make test-ui` · `make test-all` · `make build-ios` · `make run-ios` (iPhone 17 Pro simulator) · `make run-device` · `make clips` · `make changes`

## Environment notes (the developer Mac)
- The repo lives at `~/Developer/CRICK_ROUTES`. **Never** put it in iCloud-synced `~/Documents`: code signing breaks, and git worktrees and clones hang.
- The disk is tight (226 GB, about 14 GB free after cleanup). Build output goes to `$TMPDIR`; delete stream build folders after merging. Connecting the iPhone adds about 13 GB of Xcode device support.
- One simulator only: "iPhone 17 Pro" on iOS 27 (C7E7F7DA-8CA1-492C-B363-7D977CACEC3D). The iOS 17.5 and 18.3 runtimes were removed.
- Xcode 27 has no Simulator.app; it's DeviceHub.app inside Xcode.

## Next up
See **[NEXT.md](NEXT.md)**:
- finish and merge the app-tests PR (stream K);
- **L** market analysis: done, see **[MARKET.md](MARKET.md)** (personas, competitors, prioritised backlog for stream O);
- **M** Firebase backend with Google and phone sign-in, sync and live following;
- **N** real on-device pose analysis, then trained models and AI coaching (with data-licence guardrails);
- **O** continuous UX, uniqueness and improvement work.

## House rules
- Honest analytics: show sample sizes and confidence, say "not measurable" rather than guess, and never give a single overall score. Simulated data is always labelled.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`; PR bodies end with the Claude Code line.
