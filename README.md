> **Shared mobile development:** The React Native + Expo app is in [`mobile/`](mobile/README.md). Android native verification is recorded in [`docs/migration/validation.md`](docs/migration/validation.md); iPhone testing is deferred by the owner. Original native directories remain as preserved sources during migration. Standard Expo Go cannot load the custom native analysis modules.

# Crick Routes

An incomplete shared Expo mobile migration is in `mobile/`. See [mobile setup](mobile/README.md), [parity status](docs/migration/parity.md) and [future ideas](future.md). The existing native app remains the supported client until replacement validation passes.

Native iOS + Android cricket batting analysis.
**Video → Data → Understanding → Coaching → Improvement.**

The apps are *video-first* and *analytics-engine-independent*: both consume one versioned
`AnalysisResult` contract. V1 uses a clearly-labelled **simulated** (mock) analytics engine;
on-device pose and cloud computer-vision engines can replace it without UI changes.

**New here (or a new chat)? Start with [docs/HANDOFF.md](docs/HANDOFF.md).**

## Repository layout

| Path | Contents |
|---|---|
| `contract/` | Source of truth shared by both apps: JSON Schema, zone configs, golden fixtures, fixture generator |
| `docs/` | Product & architecture plan ([docs/PLAN.md](docs/PLAN.md)) |
| `ios/` | SwiftUI app + local Swift packages (`CRCore`, …) |
| `android/` | Kotlin / Jetpack Compose app (later phase) |

## Branching

Single trunk (`main`) with platform folders. Work happens on short-lived branches
(`feature/ios-pitch-map`, `feature/contract-v1.1`, …) merged by PR. Releases are tagged
per platform (`ios-v0.1`, `android-v0.1`).

## Contract

- Schema: `contract/schema/analysis-result.schema.json` (`analysisVersion` = `1.0`)
- Zone thresholds: `contract/config/zones.pace.json`, `contract/config/zones.spin.json`
- Pattern (focus-area / strength) rules: `contract/config/patterns.v1.json` — shared by both apps
- Fixtures: `contract/fixtures/*.json` — regenerate with
  `python3 contract/tools/generate_fixtures.py` (deterministic, seeded)

Both platforms' test suites decode every fixture; a contract change that breaks either app fails CI.

## Setup

### iOS
- Xcode 26+ (accept licence: `sudo xcodebuild -license accept`)
- Everything: `make test` (validates the contract, then runs the `CRCore` Swift tests)
- App unit and UI tests on the simulator: `make test-app`, `make test-ui` (see [docs/TESTING.md](docs/TESTING.md))
- See it running: `make run-ios` (on the "iPhone 17 Pro" simulator; override with `SIM="…"`); `make help` lists all commands
- Keep the repo outside iCloud-synced folders (e.g. `~/Developer`): iCloud breaks code signing and git's object reads

### Android
- Android Studio (latest stable), JDK 17 — later phase.

## Secrets

Nothing secret is committed. OAuth client IDs and API endpoints come from
untracked config files (`Secrets.xcconfig`, `local.properties`); templates end in `.example`.
