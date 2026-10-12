# Crick Routes

Cricket match scoring and on-device batting analysis, built as one **React Native + Expo mobile app** for Android and iPhone. Shared screens and domain logic use TypeScript. Native Swift and Kotlin modules provide camera access, video processing, platform pose detection, backup decoding and export.

**Start with [mobile setup](mobile/README.md) or [handoff](docs/HANDOFF.md).** Android has a verified standalone ARM64 test APK; iOS Simulator cloud compilation has been submitted; physical iPhone validation is pending Apple signing and a local Xcode installation. Standard Expo Go cannot load the custom modules: use an Expo development build or standalone app.

## Develop

Use Node 24 and pnpm 11.25.0. From the repository root:

```sh
pnpm install --frozen-lockfile
pnpm typecheck
pnpm test
pnpm --filter @crick-routes/mobile test:screens
pnpm --filter @crick-routes/mobile lint
pnpm --filter @crick-routes/mobile android
```

The Android command requires a configured Android SDK and JDK. See [mobile/README.md](mobile/README.md) for development-client, standalone and EAS workflows. Firebase is optional; local scoring and analysis do not require provisioning. Follow [Firebase setup](firebase/EXPO_SETUP.md) when enabling cloud features.

## Repository layout

| Path | Purpose |
|---|---|
| `mobile/src/app/` | Expo Router routes: Home, Analysis, Matches, Teams, Me and supporting flows |
| `mobile/src/features/`, `mobile/src/data/` | React Native screens, SQLite persistence, identities, backups and Firebase adapters |
| `packages/core/` | Shared TypeScript scoring, statistics, contracts, camera timing, pose and ball mathematics |
| `mobile/modules/cr-analysis/` | Maintained native Expo module: Swift/iOS and Kotlin/Android, plus bounded legacy LZFSE decoding |
| `contract/` | Versioned analysis/scoring schemas, configuration and golden fixtures |
| `ios/` | Preserved SwiftUI reference client and Swift packages; the Expo iOS module reuses original engine sources |
| `android/` | Preserved Kotlin scoring/reference client; distinct from generated `mobile/android/` |
| `firebase/` | Firestore rules, emulator tests, live-follow hosting and development setup script |
| `docs/migration/` | Current implementation, test evidence and unresolved release acceptance |
| `ml/`, `design/`, `marketing/` | Research/evaluation, design assets and unpublished draft material |

## Current acceptance

The migration and retained branch histories are merged into `main` (PR #44); 29 redundant branch references were removed after ancestry checks. New work uses short-lived branches targeting `main`.

Local checks passed: **232 TypeScript tests (132 core + 100 mobile), 6 scoring-screen tests, types, lint, Expo Doctor 21/21, contract validation, both-platform JS exports and frozen installation**. Native evidence includes 16 Android JVM tests, 5 emulator tests, 620 original Swift core tests and 14 host Swift adapter tests. The standalone Android test build launched without Metro; scoring, restart persistence and undo were verified. It uses a test-only debug signing key. GitHub Actions is blocked by account billing and is not reported as passing.

This is source consolidation with substantial implementation, not full release acceptance. Physical high-frame-rate and labelled accuracy checks, iPhone runtime validation, complete legacy account/session/video/journal migration, and Firebase provisioning/provider testing remain. See [parity](docs/migration/parity.md), [validation](docs/migration/validation.md), [legacy data](docs/migration/legacy-local-data.md) and the [account-deletion recovery gap](firebase/EXPO_SETUP.md#current-provisioning-and-recovery-status). Optional ideas live in [future.md](future.md); required migration gaps remain in the acceptance ledger.

Real analytics must show eligibility, sample size, confidence and unavailable measurements honestly. Simulated fixtures are labelled; never substitute them for real processing. Analysis contract 1.3 and scoring contract 0.4 remain the compatibility authorities.

## Configuration

Do not commit credentials, downloaded Firebase SDK configuration or signing keys. The temporary app identity `app.crickroutes.migration` preserves original installations; change it only after upgrade/import acceptance. Root Makefile iOS commands target the preserved SwiftUI app, not the Expo app.
