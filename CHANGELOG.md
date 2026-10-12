# Changelog

Every milestone, newest first. Each entry links to its git tag, so you can see exactly what
changed with `git show <tag> --stat` or `git diff <old-tag> <new-tag>`.
Decisions and their reasons are in the log at the top of [docs/PLAN.md](docs/PLAN.md).
Who's working on what is on [docs/TEAM.md](docs/TEAM.md).

**Search the history:**
- `make changes`: the last 20 commits with tags
- `git log --oneline --grep="scoring"`: commits mentioning a word
- `git log -S"PatternEvaluator" --oneline`: commits that added or removed some code
- `git log --follow -p -- ios/CrickRoutes/Features/Analysis/PitchMapView.swift`: one file's history

## 2026-10-12 — Shared Expo source consolidation (PR #44)

- Current development moves to React Native + Expo 57 in `mobile/` and shared TypeScript in `packages/core/`; scoring, teams/profiles, analysis, camera import/live speed, sharing, storage and optional Firebase adapters are implemented. Swift/Kotlin native processing and original reference clients remain preserved.
- Camera Link, speed-gun and Android histories are integrated into `main`; 29 redundant audited branch references were removed after ancestry verification. The frozen pnpm lockfile includes tested native media dependencies.
- Local checks: 232 TypeScript tests, 6 rendered scoring tests, 16 Android JVM tests, 5 emulator tests, 620 retained Swift core tests, 14 host Swift adapter tests and 63 Firebase emulator tests. Types/lint, Expo Doctor 21/21, contract validation, both-platform JS export and frozen install passed.
- Standalone ARM64 test APK launched without Metro; score/restart/undo verified. Test-only debug signing; no store release implied. Standard Expo Go is unsupported; use development or standalone native builds.
- iPhone native build/testing is deferred. Full legacy account/session/video/journal migration, physical high-FPS/labelled accuracy, Firebase provisioning/provider checks and Auth-deletion recovery remain open. GitHub Actions is billing-blocked, not green. See [validation](docs/migration/validation.md) and [next work](docs/NEXT.md).

## m20-never-lose-a-match · 2026-10-01
- Never lose a match (Cycle 1 #5, Omar): every ball, undo and edit is first appended to a per-match journal, then the match file is atomically replaced. Launch recovers from the journal after a crash; damaged files are kept aside, never deleted. Per-match revisions stop the scoring pad and the edit sheet overwriting each other. Automatic local backups (newest 10, 25 MB cap) with Me → Settings → Backups to restore. Scorecard export to PDF and CSV, with edited balls marked and the change log included. Crash fuzz tests plus a kill-and-relaunch UI test (#17). Merged via PR #17.

## m19-firebase-foundation · 2026-10-01
- Firebase foundation (stream M, Zara): Firebase is optional. Without `GoogleService-Info.plist` the app runs local-only, as before. With it, "Continue with Google" signs in and links the local account and data; delete account removes cloud data too; phone sign-in is built but off until the founder approves. Firestore rules (`firebase/`): nothing public by default, append-only match events for owner and scorers only, private phone numbers, juniors shown by initials. 40 rules tests on an Ubuntu emulator job. firebase-ios-sdk 12.19.2 and GoogleSignIn 10.0.0, with no analytics or ad code linked. Setup steps are in [docs/FIREBASE.md](docs/FIREBASE.md). Merged via PR #16.

## m18-edit-past-ball · 2026-10-01
- Edit any past ball (Cycle 1 #4, Omar): corrections are appended as events, never rewriting history. Fix a ball's runs, extras, batter or bowler; change the bowler for overs; change, remove or add a dismissal; swap players after the match. Invalid edits are refused with a plain message. Change log and "Edited" marks are visible to everyone in the match; only the owner and scorers can edit. Scoring contract v0.3 (additive). Fuzz tests run about 9,000 random steps per run and found and fixed 2 bugs. Merged via PR #15.
- Founder rules: runs edits keep the batters at the ends they were recorded at, and edits may change a finished result (previewed and logged).

## m17-pose-engine-badge · 2026-09-30
- Pose engine phase 1 (stream N, Ravi): on-device Apple Vision body pose measures delivery segmentation, first movement, stride (leg lengths), head stability and balance, each with its own confidence (capped at 0.8 until the evaluation set exists). Pitch map, speed and line and length stay "not measurable". Opt-in under Me → Settings → Analysis engine → On-device (beta); Simulated stays the default. New `CRPoseVision` target, contract 1.1 (additive), [docs/ML.md](docs/ML.md). Merged via PR #14.
- Confidence badge (Cycle 1 #10, Mei): `ConfidenceBadge` ("Medium · 18 balls") on every measured number, with a "What does this mean?" sheet, a "Not measurable" style and VoiceOver text. Merged via PR #13.

## m16-app-tests · 2026-09-30
- App test targets: 112 hosted unit tests (stores, scoring session and roles, analysis model, new-analysis flow incl. a full generated-video run, teams logic, accounts, sharing) and 6 UI tests incl. a regression test for the sheet-presentation bug. `-uiTesting` sandbox keeps files, settings and Keychain apart from real data. Fix: deleting an account left players' phone numbers behind. `make test-app` / `test-ui` / `test-all`; CI runs unit tests always, UI tests on PRs. See docs/TESTING.md. Merged via PR #12.

## m15-scoring-collab · 2026-09-30
- Shot placement: after a run key, a tap-the-field map (9 regions, LHB mirrored) records angle, distance and stroke; Skip in one tap; Ask: Always / Boundaries / Never. Wagon wheels on scorecards and career scoring zones on player profiles.
- Match roles (owner / scorers, "You're scoring" vs view only), QR share and scan for teams, matches (view only) and scorer handover; add players' mobile numbers from Contacts (kept on this phone only) and send invites yourself. Contract v0.2 additive (`BallEvent.shot`, roles). Merged via PR #8.
- Integration fix: onboarding is shown instead of the app, not over it; the earlier wrapper stopped every sheet in the app from opening.

## m14-accounts · 2026-09-30
- Local accounts: first-launch onboarding (skippable guest mode), sign in / out, account switcher for shared phones, delete account and data (confirmed twice), Me profile migration, sessions stamped with the account. Sign in with Apple stubbed until a paid developer account. Merged via PR #7.

## m13-polish · 2026-09-30
- Dynamic Type everywhere (was fixed-size), VoiceOver labels/adjustable ball strip/chart descriptors, 44pt targets, Reduce Motion, contrast fixes, light-mode pass, friendly empty/error states incl. unreadable files, StatsCache (leaderboards ~120 → 4 replays). Merged via PR #6.

## m12-video-player-link · 2026-09-29
- Who's batting? picker links each video session to a player; player profiles gain a Technique section (top skills, trends, sessions); Me counts the linked player's sessions; cross-tab navigation fix. Merged via PR #5.

## m11-me-tab · 2026-09-29
- Me tab: profile with "This is me" roster link, per-skill batting progress across sessions (ball counts, confidence, honest change wording, 13 new tests), recurring focus areas, match career stats, settings with video management. Merged via PR #4.

## m10-home-live-match · 2026-09-29
- Home shows a Live match card (score, chase) that resumes scoring in one tap. Merged via PR #3 after CI + simulator check.

## m9-teams-stats · 2026-09-29
- Teams tab: teams, players (searchable), team and player editors, player profiles with batting/bowling careers, form strip and runs chart, and 5 leaderboards with qualifying rules. Example teams can be loaded and removed. Merged via PR #2 after CI + local check.

## m8-match-scoring · 2026-09-29
- Matches tab: quick match or saved teams, one-thumb scoring pad (Undo always visible), wicket in ≤3 taps, end-of-over bowler picker, innings break, result, full scorecard with share. Merged via PR #1 after GitHub CI + local simulator check.
- GitHub Actions CI on every PR/push; tabs Home · Matches · Analyse · Teams · Me; shared ScoringStore.

## m7-batting-analytics · 2026-09-29
- Skills section: 8 skill measures (footwork, head, balance, contact, shot selection, defence, attack, scoring zones), each with "how it's calculated", ball count, confidence and Evidence Reel. No single overall score.
- Drill library (9 drills) opened from insights and skills; Review Deck to confirm/correct/reject balls, saved for your own sessions.
- Validator cross-checks patterns, metrics and drills. 189 tests.

## m6-scoring-engine · 2026-09-29
- `CRScoring`: event-sourced ball-by-ball scoring (every law in docs/SCORING.md §4), scorecards, results, career stats and leaderboards.
- 11 hand-checked golden matches in `contract/scoring/` shared with Android; 89 new tests (148 total).

## m5-video-workflow · 2026-09-29
- Analyse tab: session setup → choose/record video → quality check → upload → analysis checklist.
- Capture Coach camera (highest fps, framing guides), simulated upload with cancel/retry.
- Your own footage plays in the analysis screen with frame-accurate sync.
- The mock engine fits the simulated balls to your clip's length and uses your bowlers.

## m4-ios-foundation · 2026-09-29
- Xcode project, mock analytics engine, Home and Sessions screens.
- Analysis screen: video stage, ball strip, interactive pitch map, ball card, insights with Evidence Reel.

## m3-design-system · 2026-09-29
- Floodlit design language ([docs/DESIGN.md](docs/DESIGN.md)), shared tokens, `CRDesign` package.

## m2-domain-core · 2026-09-29
- `CRCore` package: contract types, zones, left-hander geometry, analysis lifecycle, pattern engine.

## m1-contract · 2026-09-29
- Versioned analysis contract v1.0, 7 golden fixtures, schema and semantic validator.

## m0-plan · 2026-09-29
- Product and architecture plan ([docs/PLAN.md](docs/PLAN.md)).
