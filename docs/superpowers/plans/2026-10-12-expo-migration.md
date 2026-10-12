# Crick Routes Expo Migration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans for inline execution, or superpowers:subagent-driven-development if the user selects delegated execution. Complete tasks in dependency order.

**Goal:** Replace separate mobile implementations with a shared Expo application while preserving existing workflows, data and verified analytics.

**Architecture:** TypeScript domain modules consume the existing contract and configuration files. Expo screens use persistence, Firebase and native analytics adapters; iOS and Android share interfaces but retain platform-specific processing where required.

**Tech Stack:** React Native, Expo development builds, TypeScript, SQLite, Firebase native SDK adapters, local Expo modules, Vitest for core logic, React Native Testing Library for screens, and native-device smoke tests. Resolve and lock compatible versions before scaffolding; do not guess version compatibility.

**Spec:** `docs/superpowers/specs/2026-10-12-expo-migration-design.md` (approved design, copied from the reviewed artifact).

**Status (2026-10-12):** Approved plan; source consolidation completed through PR #44 on main. Shared features and Android native/emulator checks are implemented and verified as recorded in [validation](../../migration/validation.md). The owner deferred iPhone native testing; full legacy-data, hardware accuracy and release acceptance remain open in [parity](../../migration/parity.md). Tasks/commands below preserve the original plan rather than a current execution checklist. Actual workspace commands use pnpm, Node 24 and pnpm 11.25.0. Source baseline at the start was `4b31ed3`.

## Global constraints

- One shared mobile codebase; installed iPhone and Android apps, no website substituted for either.
- Retain Firebase authentication, Firestore documents, access boundaries, append-only sequencing and current live-follow links.
- Use contract/ as the schema and configuration authority; do not change golden expected outputs to make a port pass.
- Preserve identifiers and account-to-Firebase mappings. Retain original data until successful migration is confirmed.
- Do not silently substitute simulated analytics for real processing. Unsupported measurements remain unavailable until verified.
- Existing production services are not redeployed as an incidental consequence of a source merge.
- Camera and machine-vision adapters may remain platform-specific. Native parity is a completion requirement.
- `future.md` is reference only. Limit immediate improvements to recovery clarity, shared config loading, capability explanations, accessible layouts and correct progress dates.

## Review focus

1. A crash between accepting a score and persisting it must not lose or duplicate a delivery (Tasks 3 and 5).
2. A second import or newer cloud record must not overwrite current data (Tasks 3 and 5).
3. Account switching/deletion must cancel old subscriptions and prevent queued writes from recreating deleted records (Task 5).
4. Variable-frame-rate, rotated or interrupted video must not produce fabricated timing or accuracy (Task 7).
5. Large text, screen readers and incomplete datasets must leave scoring and evidence understandable (Tasks 4, 6 and 8).

## Delivery structure

Historical delivery used `feature/expo-migration`, with reviewable commits per task. That branch is now integrated and removed; new work branches from main. Do not merge a scaffold as a finished replacement. Preserve native clients until all acceptance criteria pass. Inspect existing remote branches before reusing changes; do not overwrite their work.

Planned directories: `mobile/` (Expo app), `packages/core/` (portable logic), `mobile/modules/cr-analysis/` (native module), `mobile/src/data/` (persistence/sync), `mobile/src/features/` (screens), `mobile/e2e/` (smoke flows), and `docs/migration/` (parity and validation evidence).

### Task 1 — Establish parity inventory and a buildable app foundation

**Files:** root `package.json` and lockfile; `mobile/package.json`, `mobile/app.config.ts`, `mobile/app/_layout.tsx`, `mobile/src/design/tokens.ts`; `packages/core/package.json`; `docs/migration/parity.md`; `.github/workflows/mobile.yml`.
**Interfaces:** core exports are independent of React/native APIs; app composition root injects adapters. Expose Home, Analysis, Matches, Teams and Me navigation matching the source app; a screen stub is explicitly incomplete in parity.md.

- [ ] Inspect remote main and relevant branches; record source feature/test inventory, storage paths, bundle identifiers, signing requirements and existing native dependencies in parity.md. Run existing contract and Swift package tests and record failures without concealing them.
- [ ] Select compatible Expo/React Native/native-library versions from official documentation; scaffold workspaces and configure scripts `typecheck`, `test`, `test:core`, `test:mobile` and `test:integration`. Keep generated native projects under mobile, separate from the existing root ios/android folders.
- [ ] Add failing navigation/token tests: all five destinations reachable, tokens equal design/tokens.json, no production Firebase writes in test mode. Run `npm run test:mobile` and confirm the new assertions fail for missing behavior.
- [ ] Implement navigation, dependency injection and token mapping. Add mobile CI checks with relevant path filters; avoid invoking old iOS builds for mobile-only changes.
- [ ] Run `npm run typecheck`, `npm run test:mobile`, `npx expo-doctor` from mobile and development builds for both platforms. Record actual build outcomes; commit the foundation.

### Task 2 — Contract-compatible scoring and statistics

**Files:** `packages/core/src/contracts.ts`, `packages/core/src/scoring/{types,match,reducer,corrections,stats}.ts`; `packages/core/tests/{contracts,scoring-golden,scoring-replay,stats}.test.ts`.
**Interfaces:** types mirror scoring JSON exactly. `decodeMatch(input: unknown): Match`, `replay(match: Match): MatchState`, `record(match: Match, event: MatchEvent): Match`, `undo(match: Match): Match`, and `careerStats(matches: readonly Match[], playerId: string): CareerStats`. MatchState/CareerStats follow the Swift projections, including null/undefined conventions explicitly fixed in tests. ScoringError codes match fixture.schema.json.

- [ ] Port the golden-fixture harness: load every scoring fixture, execute `then` operations in order, assert every provided expected property, match player rows by ID, and verify expectError leaves events unchanged. Add round-trip and seeded replay tests from CRScoringTests. Run `npm run test:core -- scoring` and confirm failures.
- [ ] Implement types/validation, reducer, correction planning, immutable record/undo and statistics from CRScoring. Preserve free hits, run caps, last-man-standing, strike changes, invalid corrections and house rules.
- [ ] Run `npm run test:core -- scoring`, `npm run test:core -- stats`, `npm run typecheck`; require all current fixtures (16 at inspection) and replay tests to pass. Commit the verified port.

### Task 3 — Durable local storage and legacy import

**Files:** `mobile/src/data/{database,matchRepository,legacyImport,backupRepository}.ts`; `mobile/src/data/__tests__/{recovery,legacyImport}.test.ts`; `mobile/modules/cr-analysis/ios/LegacyDataAccess.swift` for legacy sandbox access if needed.
**Interfaces:** `MatchRepository.get(id): Promise<Match|null>` and `save(match, expectedRevision): Promise<number>`; revision mismatch is an explicit conflict. `importLegacy(sourceUri: string): Promise<ImportReport>` reports imported/skipped/conflicted/unreadable records without deleting originals. Versioned SQLite transactions persist match events, revision and outbound intent atomically.

- [ ] Build legacy fixtures from source serialization formats, including roster, match JSON, journal JSONL, accounts and session metadata. Test damaged snapshots, valid journals, partial journal tails, duplicate imports, disk errors and newer destination revisions. Run `npm run test:integration -- legacyImport recovery` and observe missing-implementation failures.
- [ ] Implement transactional repositories, migration ledger and recoverable backup import; preserve private contact separation and secure credential storage. Compare recovery behavior to ScoringFiles.swift rather than replacing it with best-effort writes.
- [ ] Run integration tests, then force termination and restart on each native build during a save/import. Verify committed events survive and incomplete transactions do not appear. Commit with recovery evidence.

### Task 4 — Usable scoring, teams and profiles

**Files:** `mobile/src/features/{home,matches,teams,profile}/` screens, view models and adjacent tests; `mobile/e2e/scoring.yaml`.
**Interfaces:** screens consume Task 2 projections and Task 3 repositories; a save succeeds before the UI confirms acceptance. Each action disables repeat submission while its transaction is pending.

- [ ] Add screen tests for setup, toss/openers, deliveries, extras, dismissals, new bowler/batter prompts, corrections, undo, innings completion, team/player edits and linked profiles. Include double taps, persistence failures, large text and screen-reader labels. Run `npm run test:mobile -- matches teams profile` and confirm failures.
- [ ] Port workflows from corresponding Swift features; derive scorecards and profile statistics from replayed state. Preserve the existing home live-match card and access roles. Render save/conflict status explicitly.
- [ ] Run component tests and the native scoring smoke flow on both platforms; restart the app and verify the same scorecard. Commit.

### Task 5 — Accounts, sync, collaboration and follow links

**Files:** `mobile/src/data/{authService,firebaseAuth,syncEngine,syncRemote,syncOutbox,accountDeletion}.ts`; `mobile/src/features/{account,collaboration,follow}/`; integration tests under `mobile/src/data/__tests__/`.
**Interfaces:** `AuthService` exposes current identity and signIn/signOut/deleteAccount; `SyncService.syncNow(): Promise<void>`, `resolveConflict(id, choice): Promise<void>`, `startLiveLink(matchId, durationSeconds): Promise<LiveLink>`, `stopLiveLink(matchId): Promise<void>`. Reuse existing document fields, cloud IDs, clientEventID sequencing, and follow-link expiry limits.

- [ ] Add emulator tests for two scorers appending simultaneously, retry after ambiguous acknowledgement, offline edits/reconnect, revocation, expired links, junior-name redaction, identity changes during requests and deletion with queued writes. Verify test failures with `npm run test:integration -- sync auth`.
- [ ] Implement native Firebase adapters, persisted outbox and lifecycle cancellation. Port existing conflict semantics and privacy boundaries. Google/phone sign-in configuration uses platform build configuration; no secrets committed. Missing cloud setup remains explicit local-only operation.
- [ ] Run the new integration suite and existing `npm test --prefix firebase`; test actual provider sign-in in both development builds when credentials are available. Record any credential blocker; do not label fake auth as verified. Commit.

### Task 6 — Shared analysis logic and accessible evidence screens

**Files:** `packages/core/src/analysis/{types,quality,zones,metrics,patterns,drills,progress}.ts`; `packages/core/tests/analysis.test.ts`; `mobile/src/features/{analysis,review,calibration}/`.
**Interfaces:** `evaluateAnalysis(result: AnalysisResult, config: AnalysisConfig): AnalysisViewModel`; AnalysisResult mirrors the existing schema; AnalysisViewModel includes measurement availability/reasons, confidence, sample counts and delivery evidence IDs. `AnalysisConfig` loads the shared versioned configurations once at composition time.

- [ ] Port domain test cases and all analysis fixtures; assert handedness/zone boundaries, low FPS, insufficient samples, broadcast limitations, review labels and evidence IDs. Add UI assertions for dynamic text and calendar-spaced progress points. Run `npm run test:core -- analysis` and corresponding screen tests to confirm failures.
- [ ] Implement domain evaluation and pitch map, delivery playback links, skills, drills, Review Deck and progress screens. Preserve confidence and simulated-data disclosures; unavailable inputs never become numeric zero.
- [ ] Run core and screen tests plus fixture-driven native smoke checks. Commit.

### Task 7 — Video pipeline and real analytics on both devices

**Files:** `mobile/src/features/{capture,video,live}/`; `mobile/src/data/videoRepository.ts`; `mobile/modules/cr-analysis/{src,ios,android}/`; `mobile/e2e/video.yaml`; `docs/migration/analytics-validation.md`.
**Interfaces:** `AnalysisEngine.capabilities(): Promise<Capabilities>`, `analyze(request: AnalysisRequest, signal?: AbortSignal): Promise<AnalysisResult>`; request includes local video URI, capture profile, bowlers and calibration matching source semantics. Capability output lists supported measurements with reasons; execution errors are typed and recoverable.

- [ ] Inventory Apple Vision/AVFoundation behavior and existing model assets. Define Android pose/frame adapters and benchmark a small permissioned evaluation corpus before claiming equivalence. Record model licensing and actual supported inputs; any missing corpus is an explicit validation dependency.
- [ ] Add native conformance tests for timestamps, orientation, handedness, calibration transforms, dropped frames, variable frame rates, cancellation, permission denial, background/resume, low storage and unreadable media. Confirm tests fail before adapter implementation.
- [ ] Bridge the existing Swift engine, port reusable mathematics and implement Android adapters behind the same interface. Port import/record/retention/export, calibration, live HUD and playback. Keep video local as current sync behavior promises.
- [ ] Run native unit tests and the video smoke flow on both platforms; evaluate identical labelled clips and document output/error differences, resource use and limitations. Do not close this task until real analytics and live capture satisfy parity; commit verified results.

### Task 8 — Complete parity, review and merge

**Files:** remaining features from `docs/migration/parity.md`, `mobile/e2e/`, `docs/migration/validation.md`, root README and CHANGELOG; preserve root `future.md` as reference.
**Interfaces:** existing share/backup payload compatibility and public follow-link behavior remain unchanged; new UI is the default only after acceptance.

- [ ] Add tests for export/PDF/share payloads, QR/import, dismissal links, backup restore, deletion, settings and remaining parity entries. Explicitly test junior-safe names in exported artifacts and expired follow links. Observe failures before implementing missing flows.
- [ ] Complete remaining features, accessibility and error/recovery messages. Reconcile every source inventory row with implementation and executable evidence; no untracked deferred feature counts as parity.
- [ ] Run type checks, core/screen/integration suites, existing contract/Firestore checks and both release builds. Verify upgrade/import and onboarding-through-analysis/scoring smoke flows; record exact commands and outcomes.
- [ ] Review the final diff for regressions, unused secrets, permission changes and accidental production deployment. Resolve findings and rerun affected checks.
- [ ] Push the feature branch, create and attach the PR, wait for checks, then merge once required validations pass. If credentials, signing or real-device checks remain blocked, report the precise gap and keep the PR unmerged. Do not assume historical CI-budget exceptions are current permission to bypass checks.

## Review handoff

Recommended execution: inline in this chat, in dependency order, with a final independent review. The storage/scoring/native interfaces are tightly connected; full parallel implementation would increase integration work. The user may select delegated execution instead. Written-plan review precedes product implementation under the planning skill.
