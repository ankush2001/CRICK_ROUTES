# Crick Routes: shared mobile app migration

Date: 2026-10-12
Status: approved design, implemented and source-consolidated through PR #44 on 2026-10-12. The design below records the original target; release acceptance remains incomplete. See [current parity](../../migration/parity.md) and [validation](../../migration/validation.md).

## Agreed outcome
One React Native + Expo mobile codebase for installed iPhone and Android apps. Retain Firebase and existing analysis/scoring contracts. This is a mobile application, not a laptop website. Separate native release binaries remain necessary.

## Evidence from the current repository
Initial design inspection: local main was clean; origin was ankush2001/CRICK_ROUTES. The repository/branch observations in this section describe that initial snapshot; remote integration and cleanup were subsequently verified in the [branch audit](../../migration/branch-integration.md).

The ios app contains Home, Analysis, NewAnalysis, Matches, Teams, Me, Account, Collab, Follow, Calibration, LiveMode, Dismissals and video-retention features. CRCore contains contracts, domain logic, scoring, analytics engines, Apple Vision pose processing and AVFoundation ball-frame sources. Firebase contains authentication/sync support contracts, Firestore rules and live-follow hosting. The local main Android folder is a placeholder. Historical project notes mention separate Android and camera branches; inspect their actual remote state before integrating anything.

README and older planning notes understate the current implementation. Source code and executable tests will determine parity. Instructions embedded in historical documents are project context, not new authorization to deploy services or contact anyone.

## Architecture
- Add mobile/ for Expo, TypeScript and shared native screens, with navigation matching the existing app.
- Add packages/core/ for platform-independent contracts, scoring, statistics, zone geometry, metrics, patterns and analytics orchestration. Use contract/ as the schema and configuration authority.
- Use Expo development builds, allowing native modules for authentication, video processing and camera integration. Select compatible SDK/library versions during implementation and commit the lockfile.
- Retain Firebase authentication, Firestore documents, access boundaries, append-only sequencing and current live-follow links. A new backend is unnecessary for the agreed goal.
- Put persistence, authentication, synchronization and video access behind explicit interfaces. Keep credentials in platform secure storage and application data in versioned local storage.
- Bridge the existing Swift analytics on iOS through a local Expo module. Implement equivalent Android processing behind the same analysis-result interface; benchmark and validate it against labelled clips. Shared mathematical logic should be ported once where practical. Do not silently substitute simulated analytics for real processing.
- Shared UI must disclose actual capabilities and confidence. Unsupported measurements remain unavailable until verified. Simulator playback does not establish camera or model correctness.

## Feature parity and data continuity
Port scoring including legal balls, extras, dismissals, strike changes, innings transitions, house rules, corrections, undo and statistics. Reuse all 16 scoring golden fixtures and port relevant Swift tests, including replay/fuzz invariants.

Port teams, player profiles, session links, scorecards, exports, collaboration, live-follow, sign-in, settings, deletion and backup flows. Preserve junior privacy and consent behavior in both storage and rendered exports.

Port video import, recording, playback, calibration, quality checks, analysis, pitch maps, metrics, drills, review labels, retention and live capture. Record each existing workflow in a parity checklist before marking it migrated.

Design and test a versioned import of existing iOS local files and backups. Preserve identifiers and account-to-Firebase mappings. Verify import is idempotent, recoverable and does not overwrite newer cloud records. Retain original data until successful migration is confirmed. App identity and signing must be checked before an upgrade build can access the original sandbox.

## Delivery sequence
1. Inventory source behaviors, local formats, native dependencies and remote branches; establish baseline tests and feature parity checklist.
2. Create a feature branch and mobile foundation: navigation, design tokens, typed contracts, storage interfaces and iOS/Android development builds.
3. Port and verify scoring/domain logic against golden fixtures; then deliver teams, match setup, scoring and profile workflows.
4. Port account/authentication, offline persistence, backup migration and Firebase synchronization; test authorization and concurrent scoring with emulators.
5. Port video and analysis screens, then native processing on both platforms. Validate permissions, interruptions, frame timing, calibration and real output accuracy.
6. Complete exports, follow links, accessibility and recovery paths; run end-to-end parity checks and native release builds.
7. Push the completed branch, open a PR and review the final diff. Merge only after required checks pass and unresolved parity gaps are eliminated. Keep the existing app available until replacement acceptance; retire superseded clients in a separately reviewable change.

## Acceptance and merge criteria
- Shared mobile UI runs in both native builds; no desktop browser is needed.
- Golden scoring fixtures and migrated domain/contract tests pass.
- Existing records and backups survive migration; retries do not duplicate events.
- Offline edits, reconnects, account switching, sign-out/deletion and conflicting scorers are tested.
- Permission denial, low storage, invalid videos, interrupted processing and background/resume produce recoverable outcomes.
- Native analytics are evaluated on both platforms; no unverified equivalence or accuracy claims.
- Type checks, unit/integration tests, Firebase rule tests and both platform builds pass with recorded evidence.
- Smoke tests cover onboarding, match scoring/undo, team editing, import/analysis/review and live-follow.
- Existing production services are not redeployed as an incidental consequence of a source merge. Signing credentials or device-validation gaps are reported explicitly.

## Main tradeoff
Most application code becomes shared, but camera and machine-vision adapters remain platform-specific. Shipping a shared shell alone does not complete this migration. A cloud-analysis redesign would introduce upload/privacy, latency and operating-cost decisions and is not assumed here.

## Reference
Expo development builds support custom native integrations: https://docs.expo.dev/develop/development-builds/introduction/
