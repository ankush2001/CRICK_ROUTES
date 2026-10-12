# Testing

> **Current context — 2026-10-12:** The shared Expo/TypeScript checks below are the default. The subsequent native-client sections document the preserved SwiftUI application and historical CI behavior; they do not establish Expo iPhone acceptance. GitHub Actions is currently blocked by account billing. iPhone build/testing is deferred by the owner.

## Shared app checks

From the repository root, with Node 24 and pnpm 11.25.0:

```sh
pnpm install --frozen-lockfile
pnpm typecheck
pnpm test
pnpm --filter @crick-routes/mobile test:screens
pnpm --filter @crick-routes/mobile lint
pnpm --dir mobile exec expo export --platform all
make validate
```

Latest source-consolidation evidence: **132 core + 100 mobile = 232 Vitest tests**, **6 rendered scoring Jest tests**, types/lint, frozen installation, contract validation and both-platform Hermes export passed; Expo Doctor passed 21/21 with npm available. `mobile.yml` configures the shared CI checks, but billing prevented remote jobs from starting. Bundle export is not a native build.

Native module checks use the generated Expo Android project; commands and prerequisites are in the [Android adapter README](../mobile/modules/cr-analysis/android/README.md). **16 JVM and 5 emulator tests passed**. The ARM64 standalone test APK launched without Metro; score, restart and undo were verified. Hardware 120/240 FPS, labelled accuracy and physical-device lifecycle testing remain open.

`swift test --package-path mobile/modules/cr-analysis` exercises the host adapter/export package (**14 passed**); `swift test --package-path ios/Packages/CRCore` exercises retained engine/domain sources (**620 passed**). A compatible macOS Swift toolchain is required. These do not compile or validate the full iPhone UIKit/Expo app. Firebase rules/web-follow tests are `npm ci` then `npm test` inside `firebase/`, with Java 21+ (**63 passed**); real provider sign-in and deployed services remain unverified.

Use an Expo development build or standalone app for device testing; Expo Go lacks the custom native modules. See the [validation ledger](migration/validation.md) for acceptance limits and the [parity ledger](migration/parity.md) for outstanding scenarios.

## Preserved SwiftUI client testing reference

The following describes the original client and its historical test setup. Counts and CI timings are dated observations, not current Expo totals.

Three original-client layers, from fastest to slowest. The legacy CI workflow configures them; UI tests run only on request (the
`run-ui-tests` label or a manual run; see [CI cost](#ci-cost)). Run them locally before merging.

| Layer | Target / folder | Framework | Command | Time on the dev Mac |
|---|---|---|---|---|
| Contract + packages | `contract/`, `ios/Packages/CRCore/Tests` | Swift Testing | `make test` | ~80 s (534 tests, 2026-10-09) |
| App unit tests | `ios/CrickRoutesTests/` (hosted in the app) | Swift Testing | `make test-app` | ~50 s incl. build (309 tests, 2026-10-09) |
| UI tests | `ios/CrickRoutesUITests/` (drive the real app) | XCTest / `XCUIApplication` | `make test-ui` | ~7 min (13 tests, 2 screenshot-only skipped) |

Engine accuracy on real, labelled clips: `make eval CR_EVAL_DIR=…` on the Mac only (never CI: the
clips stay off GitHub). It runs the labelling tool's tests, then the engine over every labelled clip,
and writes `contract/config/accuracy.v1.json` and docs/ML.md §5 ([ml/eval/README.md](../ml/eval/README.md)).

Firestore rules and the live follow page's logic: `cd firebase && npm ci && npm test` (Node 22+,
Java 21+; 63 tests; CI's Ubuntu job, see firebase/README.md).

`make test-all` runs all three. Pass your own build folder so parallel work doesn't collide and
nothing lands in iCloud-synced folders: `make test-app BUILD_DIR=$TMPDIR/cr-<you>`.

## Running tests

- **Simulator.** App and UI tests run on "iPhone 17 Pro" (override with `SIM="…"`). It's shared:
  take the lock before installing or launching on it, and release it afterwards:
  `until mkdir /tmp/crickroutes-sim.lock 2>/dev/null; do sleep 5; done` … `rmdir /tmp/crickroutes-sim.lock`.
  Your own data on the simulator is safe either way (see the sandbox below).
- **One test or suite.** Use xcodebuild's `-only-testing`, with the same flags as the Makefile:
  ```
  cd ios && xcodebuild test -project CrickRoutes.xcodeproj -scheme CrickRoutes \
    -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath $TMPDIR/cr-me/dd \
    -parallel-testing-enabled NO -collect-test-diagnostics never \
    -only-testing:CrickRoutesTests/ScoringStoreTests
  ```
  UI tests: `-only-testing:CrickRoutesUITests/ScoringSheetsUITests/testScoringPadSheetsOpenAfterOnboarding`.
  After a build, `test-without-building` with the same arguments skips compiling.
- **Results.** `-quiet` hides passing tests. The result bundle is in `<BUILD_DIR>/dd/Logs/Test/*.xcresult`:
  `xcrun xcresulttool get test-results summary --path <xcresult>` lists failures;
  `xcrun xcresulttool export attachments --path <xcresult> --output-path <dir>` gets the UI tests'
  screen recordings and UI hierarchies.
- **Why these flags.** Parallel testing is off because it clones the simulator (GBs each).
  `-collect-test-diagnostics never` stops xcodebuild gathering a simulator sysdiagnose after a
  failure, which stalled a failing run for 10 minutes.
- **CI** (`.github/workflows/ci.yml`) builds once for testing, runs the app unit tests on every run
  and the UI tests only on request. Run `make test-ui` locally before merging or asking CI for them.

## CI cost

The repo is private on GitHub Free: 2,000 included Actions minutes a month, and **a macOS minute
counts as 10**, so about 200 macOS minutes. Each job is billed rounded up to a whole minute. When
they run out, jobs refuse to start ("spending limit") until the month resets. **The founder must
never be surprised by spend:** nobody raises the spending limit, adds a payment method or switches
to paid (larger) runners; that is the founder's call alone.

What runs when (`.github/workflows/ci.yml` and `firebase.yml`):

| Change | Ubuntu | macOS | macOS minutes |
|---|---|---|---|
| Only `docs/`, `design/`, `marketing/`, `ml/`, `android/` or `*.md` | nothing | nothing | 0 |
| Only `firebase/` | Firestore rules (`firebase.yml`) | nothing | 0 (about 1 Ubuntu minute) |
| PR with code, each push | contract | CRCore package tests, app build, app unit tests | about 5 |
| PR labelled `run-ui-tests`, each push | contract | the above + UI tests | about 11–13 |
| Push to `main` (a merge) | contract | the above (no UI tests) | about 5 |
| Actions › CI › Run workflow | contract | the above; UI tests if `ui_tests` is ticked | 5, or 11–13 |
| Draft PR | contract | nothing until it's marked ready | 0 |

- **A new push cancels the run still going** for the same PR (or branch), and on `main` a newer
  merge cancels the older run, so the UI tests run at most once per merge.
- **Asking for UI tests on a PR** (a UI change, a navigation or sheet change, anything
  `CrickRoutesUITests` covers): add the label (`gh pr edit <n> --add-label run-ui-tests`). That
  starts a run with them, and every later push runs them too, so remove the label once they pass
  (`gh pr edit <n> --remove-label run-ui-tests`). Or run them once by hand: Actions › CI › Run
  workflow, pick the branch, tick `ui_tests` (`gh workflow run ci.yml --ref <branch> -f ui_tests=true`).
  Other labels don't start a run.
- **Per merged PR.** Before this change a PR run took 11–13 macOS minutes (UI tests 6–8 of them)
  and the main run about 5. Now a PR run takes about 5 and the main run about 12. Since
  2026-09-29 a PR has averaged about 1.7 CI runs, so a merge costs about 1.7 × 5 + 12 ≈ 21 macOS
  minutes instead of 1.7 × 12 + 5 ≈ 25; a PR pushed once costs the same as before (17), one pushed
  three times 27 instead of 41. Docs, ml, marketing and firebase-only changes now cost nothing,
  and superseded runs are cancelled. **Founder decision (2026-10-04): UI tests run only on
  request**, not on main, so a merged PR costs about 1.7 × 5 + 5 ≈ 14 macOS minutes; run
  `make test-ui` locally before merging instead.
- **Limits.** The macOS job stops after 25 minutes (it was 45) and each step has its own limit, so
  a hung simulator can't eat a quarter of the month.
- **Caches.** SwiftPM checkouts (Firebase, Google sign-in) are cached by `Package.resolved`, with
  the previous cache as a fallback after a bump. DerivedData is not cached: it's hundreds of MB
  (restoring it costs most of what it saves), a fresh checkout's file dates make Xcode rebuild
  anyway, and stale build products are a classic cause of flaky builds.
- **Follow-up: CRCore tests on Ubuntu.** The packages are Foundation-only apart from
  `CRPoseVision` and `CRBallVision`, whose sources and tests are `#if canImport(...)` and compile to
  nothing on Linux, so `swift test` should work there and save about 1 macOS minute a run. Not
  switched yet because it has never run on Linux: the golden-fixture tests (`PoseEngineTests`,
  `BallEngineTests`) compare doubles exactly, and Linux's maths library can differ from Apple's in
  the last bit. To try it: Actions › CI › Run workflow with `linux_packages` ticked (the
  `packages-linux` job, never blocking). If it's green, the "Swift package tests" step can move to
  that job for every run. The catch: `CRPoseVisionTests` and `CRBallVisionTests` (real Vision and
  AVFoundation) only run on macOS, and a filtered `swift test` there still builds the whole
  package, so moving saves the minute only if those two run locally (`make test`) instead of in CI.

## The test sandbox (`-uiTesting`)

UI tests and the app hosting the unit tests run on the same simulator as the developer's own
data. `Data/DataLocation.swift` is the one place every store's *default* location comes from, and
it has two modes:

| | Normal launch (unchanged) | Test sandbox |
|---|---|---|
| Files | `Application Support/CrickRoutes` (`Scoring`, `Sessions`, `Videos`, `Sharing`, `Private`, `Accounts`, `Me`) | `tmp/CrickRoutesSandbox/launch-<uuid>`, the same subfolders |
| Settings | `UserDefaults.standard` | suite `app.crickroutes.ios.sandbox` |
| Account identity (Keychain) | service `app.crickroutes.ios.auth` | service `app.crickroutes.ios.auth.sandbox` |

- **When:** DEBUG builds launched with `-uiTesting` (every UI test passes it), or launched by Xcode
  to host `CrickRoutesTests`. Release builds never sandbox.
- **Fresh every launch:** the previous sandbox folders, the settings suite and the sandbox Keychain
  item are emptied at launch, so each launch starts like a first launch (onboarding shows).
- **Except a relaunch:** `-reuseSandbox` (with `-uiTesting`) keeps the previous test launch's folder,
  settings and Keychain item instead, so a test can kill the app and launch it again on the same
  data (`RelaunchUITests`, #17).
- **How the app follows it:** stores keep their `root:` initializers and default to
  `DataLocation.folder`; `@AppStorage` reads `DataLocation.defaults` through `.defaultAppStorage`
  at the app root; direct settings reads and writes go through `DataLocation.defaults`;
  `KeychainIdentityVault` defaults to `DataLocation.keychainService`. `CRDomain` never reads settings
  itself: `SessionSetup.defaultBattingHand(stored:)` takes the stored value from the app.
- **What can remain on the simulator:** the last launch's sandbox folder in the app's `tmp/`, two
  empty settings files (`app.crickroutes.ios.sandbox.plist`, `app.crickroutes.ios.unittests.plist`)
  and, after a UI test that created an account, one Keychain item under the sandbox service. Each is
  emptied by the next test launch. None of it is read by a normal launch.

When you add a store or a setting, give it a default derived from `DataLocation` (and a `root:` or
`defaults:` parameter for tests), never `FileManager.urls(for: .applicationSupportDirectory…)` or
`UserDefaults.standard` directly.

## Writing unit tests (`CrickRoutesTests`)

Swift Testing, hosted in the app: `@testable import CrickRoutes` reaches app code, `Bundle.main` is
the app (so `BundledContract` works), package modules import directly, and the default isolation is
the main actor. Helpers are in `CrickRoutesTests/Support/TestSandbox.swift`:

```swift
@Test func somethingIsSaved() throws {
    try withSandbox { sb in                      // a temp folder, removed afterwards
        let store = sb.scoringStore()            // stores rooted in the sandbox
        store.save(try TestMatch.started())
        #expect(sb.scoringStore().matches.count == 1)   // "relaunch": a new store, same folder
    }
}
```

- `sb.environment(...)` builds a whole `AppEnvironment` in the sandbox (simulated engine with fast
  stages, in-memory Keychain). Pass stores in to share them with the test.
- `sb.defaults` is a throwaway settings suite; `sb.vault` (`MemoryVault`) stands in for the Keychain
  (`failSaves` simulates a refusing Keychain). To test `KeychainIdentityVault` itself, give it a
  unique service and clear it afterwards (see `AccountTests`).
- App code that builds its own stores (`MeProfileStore()` in `AccountActions` and
  `NewAnalysisFlow`) reads the global defaults: wrap those calls in `sb.withGlobals { … }`. It's
  synchronous on purpose (no other test can run in between); never `await` inside it.
- `TestMatch.make/started/finished` build small matches; `FakePlayback` drives `AnalysisModel`
  by hand; `TestVideo.make` writes a real movie with AVFoundation; `Contract` loads bundled fixtures.
- Async tests use `withSandbox { sb in … } async` and `waitUntil { … }` instead of sleeps.

Covered today: the accuracy card (`AccuracyCardTests`, Cycle 2 #1: the bundled `accuracy.v1.json`
reads, on-device results get the card or "not checked yet", simulated and other engines get none,
skills map to their evaluated metric; the label format, Wilson and t intervals, the comparison and
the card's wording are in `CRDomainTests/EvalTests`, and the labelling tool's file handling in
`ml/eval/test_label.py`); box cricket and house rules (`HouseRulesAppTests`: the pad's wall keys, the
over-limit message, standard-only careers by default, journal recovery, sync and the exports and
share cards carrying the rules); `DataLocation` and the sandbox; tap-to-calibrate and the length strip (`CalibrationTests`: tap order, undo, nudging, a wrong tap named, the contract calibration, the flow sending none until calibrated, the copy; the engine side is in `CREnginesTests/CalibrationTapsTests`: overlay against `PitchCalibration`, zoning, reasons, skip → `NO_CALIBRATION`, an end-to-end rendered delivery); editing past balls (`MatchEditingTests`: saving, permissions, previews, the pad picking up an edit made elsewhere); `ScoringStore` (round trip, damaged files, the stats
cache, example data); never losing a match (`NeverLoseAMatchTests`: journal recovery from a torn
line, a missing, truncated or older match file; saves serialised across threads and between the pad
and the edit sheet; a crash fuzz that kills the store at random points; backup rotation and restore;
the CSV and PDF export); share cards (`ShareCardTests`, #14: match and innings totals against the
scorecard, players by initials, the Edited and Example data marks, best-knock selection and its
tie-break, a bowled-out XI fitting a story, the dark card theme in light mode, exact pixel sizes);
`LocalSessionStore` and the session repository; `ScoringSession` and scoring
roles; `AnalysisModel` (filters, Evidence Reel, `delivery(at:)`, review); `NewAnalysisFlow`
(step guards and a full run through the simulated uploader and engine); How to record (`HowToRecordTests`: goal → camera
position, the checklist, the level chip's roll maths in portrait and landscape and the steady chip
with a `FakeMotionSource`, fps and storage thresholds, the promise copy, no "upload" in the video step); cloud sync and live
following against an in-memory Firestore (`SyncTests`: sync off without the plist and in test
launches, the outbox surviving offline and a relaunch, a lost answer retried without duplicates, a
`lastSeq` conflict reported instead of merged and both ways of settling it, account id mapping,
juniors' initials and what each cloud document may hold, pulling onto a new phone and as a scorer,
live links and the follow feed, account deletion); Teams logic; accounts
(`LocalAuthService`, `AccountActions`, `MeProfileStore`); sharing imports and phone numbers.

## Writing UI tests (`CrickRoutesUITests`)

Subclass `SandboxedUITestCase` and mark tests `@MainActor`:

```swift
final class MyUITests: SandboxedUITestCase {
    @MainActor
    func testSomething() throws {
        let app = launch(["-tab", "teams"])      // adds -uiTesting; continues as a guest
        app.buttons["teams.loadExamples"].tap()
        XCTAssertTrue(app.element(labelContaining: "Riverside Rangers").waitForExistence(timeout: 15))
    }
}
```

- `launch(_:atOnboarding:)` always starts from a fresh sandbox; pass `atOnboarding: true` to stay
  on onboarding. Debug flags come from `App/LaunchOptions.swift` and each feature's `*Debug.swift`
  (`MatchesDebug`, `CollabDebug`, `TeamsDebug`, `MeDebug`, `AccountDebug`).
- Query by accessibility identifier where a label would be brittle, and add one in the view if it's
  missing (`.accessibilityIdentifier("area.thing")`, keeping user-facing labels unchanged). Existing
  ones: `onboarding.*`, `scoring.key.<0-6|wide|noBall|bye|legBye|out|undo>`, `scoring.score`,
  `scoringSheet.cancel`, `fieldMap`, `fieldMap.save|skip`, `bowlerPicker.row`, `matches.newMatch`,
  `matchSetup.quick|start`, `analysis.pitchMap`, `skills.review`, `reviewDeck.done`,
  `teams.loadExamples`, `teams.player.<id>`, `profile.batting.*`, `me.settings`,
  `settings.myVideos`, `settings.howToRecord`, `settings.ourPromise`, `matchSetup.format.<standard|box|gully|custom>`,
  `matchSetup.lastManStanding`, `matchSetup.wall.<sideWall|backWall|roof>`, `scoring.key.wall.<sideWall|backWall|roof>`,
  `scoring.freeHit`, `scoring.lastManStanding`, `scorecard.houseRules`, `stats.filter.<standardOnly|houseRules|all>`, `goal.<batting|pitchMap|speed>`,
  `setupDiagram`, `setupCard.howToRecord`, `howToRecord.done`, `checklist.skip`,
  `checklist.item.<id>`, `source.howToRecord`, `liveCheck.<kind>`, `onboarding.ourPromise`,
  `setupCard.calibrationNext`, `preview.calibrate`, `calibration.<frame|use|skip|undo|reset|verdict|progress>`,
  `lengthStrip`, `lengthStrip.<median|measured|validation>`, `lengthStrip.reason.<reason>`,
  `speedSummary.<median|fastest|measured|validation>`, `speedSummary.reason.<reason>`, `deliveryCard.speed`,
  `setupCard.goalNote`.
  Don't put an identifier on a container (a card's `VStack`): SwiftUI hands it to every child and
  hides theirs. Sheets are found by their navigation title (`app.navigationBars["Wide"]`).
- Cards and rows often combine their texts into one element: use `app.element(labelContaining:)`.
- Wait with `waitForExistence`, `waitForNonExistence` and `wait(for: \.isEnabled, toEqual: true,
  timeout:)`, never sleeps. Each launch costs about 10 s, so extend an existing journey before
  adding a test, and keep the suite under about 4 minutes (CI pays macOS minutes for it).

Covered today: a box cricket match from setup, a side-wall hit from the quick keys and the
scorecard's "House rules: …" header (`BoxCricketUITests`, Cycle 2 #6); the scoring pad's sheets after onboarding (below); editing a past ball from the scorecard's ball-by-ball list, then the scorecard total and the change log (`EditPastBallUITests`); onboarding to a profile on Me;
killing the app mid-over after an edit and relaunching, with the score, over and edit intact
(`RelaunchUITests`, #17); a quick match from setup to the scorecard; an example session's pitch map, Skills and Review Deck;
example teams, a player's batting stats and the leaderboards; Me › Settings › My videos; with
`-fakeCloud` (an in-memory cloud), turning on a live link from the scoring pad and following it
from Matches › Follow (`LiveFollowUITests`);
a finished example match's scorecard › Export › Share card, picking a card and the Story size (`ShareCardUITests`, #14).
New analysis › Pitch map goal › the behind-the-bowler setup card › How to record, then Me › Settings ›
Help › Our promise, in one launch (`HowToRecordUITests`).
A seeded length-only result (`-seedLengthSession -openSession ses_ondevice_pose_ball`) shows the length
strip, its median and "Ball 3: Bounce not found"; and the calibration screen on a drawn pitch
(`-calibrationDemo`) accepts six taps (`PitchMapLengthUITests`, Cycle 2 #1; screenshots with
`TEST_RUNNER_CR_UI_SCREENSHOTS=1`).
The same seeded session (contract 1.3 golden, three speeds) shows the speed summary's median and
fastest as ranges with their sample size, the ball card's "… · Beta" speed, a "No bounce seen"
reason with its fix and the "radar gun" note (`SpeedUITests`, ball speed beta).

**Ball speed tests.** `CREnginesTests/BallSpeedTests` fly synthetic balls with known speed and spin
(drag, a constant vertical acceleration) through the synthetic behind-the-bowler camera at 240 fps
with 0.5 px noise: the fit recovers the speed within 2 km/h and the spin lift within 2 m/s², the 95 %
range holds the truth (also with the bounce between frames), slow motion is rescaled, and no
bounce, too few frames, a random track and a too-wide range are "not measurable". The founder's
clip comparison is local only (`CRBallVisionTests/FounderClipTests`, `CR_FOUNDER_CLIP=…`).

**Live mode tests** (docs/LIVE_SPEED.md). Packages: `CREnginesTests/LiveModeTests` stream rendered
deliveries through `LiveDeliveryDetector` as the camera would and check it finds the ball the
offline pass finds (same frames, same speed), batching on several cores changes nothing, no
calibration / a moved phone / a hot phone means no live result, a warm phone does every other ball,
a dropped window says "measured after recording", and the pipeline drops a delivery rather than
queue more than its limit; plus the ring and queue, YUV-to-frame conversion in every orientation,
gravity in camera axes, the heat policy, the phone-moved detector with fake motion (still, a tilt
that stays, a knock that settles, a turn on the tripod), the ball type, the gravity check, the
raise-the-phone height and calibration segments in the full analysis. `CRDomainTests/LiveBallTests`:
the HUD, VoiceOver and voice words, the running list and reconciliation. App:
`LiveModeAppTests` (calibrating, moved → uncalibrated segment → recalibrated, voice, heat, the live
log saved and deleted with the session, the flow handing segments and ball type to the engine);
`LiveModeUITests` (`-liveDemo`: a seeded stream shows the card, a no-speed reason, median and
fastest). The replay harness on the founder's clip is local only:
`CRBallVisionTests/LiveReplayTests` (`CR_FOUNDER_CLIP=…`, real-time pacing, `CR_LIVE_REPLAY_FULL=1`
for the whole clip).

**Share card images for a PR.** `ShareCardTests.writeSnapshots` writes every card type as a JPG when
run with `TEST_RUNNER_CR_SHARE_CARD_SNAPSHOTS=<folder>`, and
`ShareCardUITests.testShareCardPreviewAtLargestTextSize` attaches screenshots of the preview at the
largest text size when run with `TEST_RUNNER_CR_UI_SCREENSHOTS=1` (export them with `xcresulttool`).
Both are skipped otherwise, so CI doesn't pay for them.

### The sheet regression test

`ScoringSheetsUITests` guards against the bug where a root onboarding wrapper stopped every sheet on
the scoring pad from opening. It launches into a pushed scoring pad while onboarding shows, with the
over just finished (`-demoPrompt newBowler`), so the pad needs a sheet the moment it appears; then
Wide, Four (with the field map) and OUT must each open their sheet. With the old `fullScreenCover`
wrapper put back (from before commit `63259ae`), it failed in 3 runs out of 3: onboarding and the
bowler sheet were both lost and the pad sat on "Next bowler". Without the launch-time prompt the old
wrapper failed only occasionally, which is why the test includes it.

## Replay fuzz test (#16)

`CRScoringTests/ReplayFuzzTests` plays seeded random matches (balls, extras, wickets, undos and
random corrections, some illegal) and after every step checks that a full replay equals the live
state, every scorecard total adds up, and a rejected event changes nothing; every 25 steps it
also checks a JSON round trip, re-recording from scratch, the ball log and career stats; at the
end a share code. 100 matches (about 9,000 steps) run in 4 parallel shards, about 4 s locally.
A failure names its seed and step. Soak it with `CR_FUZZ_MATCHES=2000` (and replay one run with
`CR_FUZZ_SEED=<n>`). A second set of shards (Cycle 2 #6) runs the same checks on random box and
house-rule configs (last man standing, walls and roof, no-balls not re-bowled, free hits, retire at
N), and fails if any of those situations never came up.

## Camera Link (phase 1)

- `CRCameraTests` (package, `make test-ios`): file-name recognition (the spike's tests, ported),
  camera recognition from metadata, the capture-rate decision (8×, 4×, normal, unknown → ask,
  remembered, metadata hint), lens undistortion against hand-computed values and round trips,
  the import-card rules and the delivery-cut planner.
- `CREnginesTests/CaptureTimingTests`: a synthetic 120 fps delivery written as a 4× conformed
  30 fps file is found at the right real time through the slow-motion adapters, and read naively
  it is refused as 30 fps; wide lenses are never measured.
- `CRContractTests`: contract 1.3 `input.capture` round trips; the validator checks it needs 1.3
  and that `input.fps` equals `capture.recordedFps`.
- `CrickRoutesTests/CameraLinkTests`: the flow with generated DJI-named movies (question, answer,
  memory, import-card entry, saved session), copy-not-move, the import card with a fake library,
  and the clip exporter.
- `CrickRoutesUITests/CameraLinkUITests`: `-seedCameraClip` swaps in a fake photo library with one
  DJI-named silent clip (debug builds, test launches only); the test goes card → slow-motion
  question → goal picker → check screen. The real Photos library is never touched.

## Known gaps

- Not covered by UI tests: importing or recording a video (the flow is unit-tested with a
  generated movie), QR share and scan, the contact picker and invites, switching and deleting
  accounts, Review Deck decisions, drills, Dynamic Type and VoiceOver paths.
- Unit tests don't cover SwiftUI views themselves (layout, `@AppStorage` bindings), the AVPlayer
  playback controller, the camera, or `CaptureCoach`.
- The Me tab's first load evaluates every example session on the main actor (about 8 s in a
  Debug build), so the Me UI test waits for the app to go idle.
