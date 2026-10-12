# Preserved Android reference client

This root directory preserves the Kotlin scoring engine and Compose reference client from the original [platform decision](../docs/adr/0001-platform-strategy.md). The current Android product is the shared [Expo app](../mobile/README.md); its generated native project is `mobile/android/` and maintained camera/ML Kit code is in `mobile/modules/cr-analysis/android/`.

The old `android` branch was integrated into `main` and removed on 2026-10-12. New changes target `main` through short-lived branches. The module details below describe this preserved client, not the Expo build.

## Modules

| Module | What | Depends on |
|---|---|---|
| `:core-scoring` | The scoring engine: contract types (v0.1–v0.4), reducer and state, validation, corrections, replay, scorecards, career stats, the crash-safe journal format. Plain Kotlin/JVM. | `kotlinx-serialization-json` only |
| `:app` | The Android app (`app.crickroutes.android`). Phase 0: a placeholder screen. | `:core-scoring`, Compose |

```
android/
  core-scoring/src/main/kotlin/app/crickroutes/core/scoring/   Kotlin port of ios/…/CRScoring
  core-scoring/src/test/kotlin/…                                golden matches, fuzz, round trip, stats, journal
  app/                                                          Compose app skeleton
  docs/CONTRACT_NOTES.md                                        Swift quirks we match, contract ambiguities
  docs/DEVICE_SURVEY.md                                         spec of the 240 fps device survey app
  gradle/libs.versions.toml                                     every version, pinned
```

## The architecture rule: the core stays Android-free

`:core-scoring` must never import `android.*`, `androidx.*` or `java.*` in `src/main`: only the
Kotlin standard library and `kotlinx.serialization`. That keeps it testable on any JVM (Linux
CI, no emulator) and lets it become a Kotlin Multiplatform `commonMain` module later without a
rewrite (ADR 0001, option 2b). Dates are a small pure-Kotlin `IsoDate`, not `java.time`, for
the same reason. Anything platform-specific (files and `fsync` for the journal, the clock,
camera, Firebase) belongs in `:app` or a future Android-only module.

The engine follows the Swift reference (`ios/Packages/CRCore/Sources/CRScoring`) exactly,
including its quirks; [docs/CONTRACT_NOTES.md](docs/CONTRACT_NOTES.md) lists them. A rule
change goes into the contract first (`contract/scoring/`, with a golden match), then into both
engines.

## Build and test

You need JDK 17. Gradle comes with the wrapper.

```sh
cd android
./gradlew :core-scoring:test          # golden matches, fuzz, round trip (about 10 s once compiled)
./gradlew :app:assembleDebug          # needs an Android SDK (below)
```

Select a compatible JDK 17 installation through `JAVA_HOME`. Keep Gradle caches and build outputs outside cloud-synced folders; do not depend on a particular workstation installation path.

The golden fixtures are read straight from `../contract/scoring/fixtures` (no copies), so a
fixture change re-runs the tests. Scale the fuzz up locally with
`CR_FUZZ_MATCHES=5000 ./gradlew :core-scoring:test` and replay one run with `CR_FUZZ_SEED=<n>`.

### Android SDK

`:app` is only part of the build when an SDK is configured (`ANDROID_HOME`,
`ANDROID_SDK_ROOT` or `sdk.dir` in `local.properties`); otherwise Gradle prints a note and builds
the core alone. GitHub's `ubuntu-latest` runners have an SDK. For a command-line-only setup, install `cmdline-tools`, `platforms;android-36` and one
`build-tools` with `sdkmanager` (accepting Google's SDK licence is the founder's call), or build
in CI and install on a phone over USB.

### minSdk 26 (Android 8.0)

- Android 8.0 is from 2017; the phones we target (₹10–30k, sold in the last few years) all run
  much newer versions. The share of active Indian phones below Android 8 is not measured here
  (unverified); the device survey records the Android version of every phone it sees.
- Every library on the Phase 2–4 roadmap supports it: Compose, Credential Manager (Google
  sign-in), Firebase, Media3, CameraX and MediaPipe (24+).
- Constrained high-speed capture (Camera2/CameraX) is API 23+, and the phones that can do
  120/240 fps for apps are all far newer, so a lower floor would add test cost and no pitch-map
  users.

The owners' board can lower it to 24 if Kabir's market data says many target users are on
Android 7.

## CI

[`.github/workflows/android.yml`](../.github/workflows/android.yml) is retained with filters targeting the retired `android` branch and a manual dispatch option. It is not the shared app CI entrypoint; `mobile.yml` handles that app. The legacy workflow configures `:core-scoring:test` and `:app:assembleDebug`. Remote Actions is currently blocked by billing; no passing run is implied.

## Versions (pinned in `gradle/libs.versions.toml`)

Gradle 9.8.0 (wrapper, checksum pinned) · Kotlin 2.4.20 · AGP 9.4.1 (built-in Kotlin) ·
kotlinx-serialization-json 1.11.0 · Compose BOM 2026.09.00 · activity-compose 1.13.0 · compileSdk
and targetSdk 36 · JDK 17.
