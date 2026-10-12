# Migration validation — 2026-10-12

Source consolidation is complete; migration release acceptance remains in progress. This is not a claim of release or analytics accuracy parity. The user initially deferred iPhone build/testing for Android consolidation, then resumed iOS setup on 2026-10-12. Original native clients remain preserved.

## Verified evidence

- Original merged Swift core: **620 tests passed**. Optional founder-clip inputs were absent/skipped; these tests do not establish camera accuracy.
- Shared TypeScript early checkpoint: **125 core + 93 mobile tests passed**. The final suite subsequently passed **132 core + 100 mobile = 232 tests**, as recorded below.
- Rendered scoring UI: **6 tests passed**, including account switching, stale access, durable-save failure and double-tap prevention.
- Firebase Firestore rules emulator: **63 tests passed**. No production deployment or provider login is implied.
- Android native debug app: **ARM64 APK built and installed**, Expo UI loaded on API 36 ARM64 emulator.
- Android native unit/instrumented checkpoint: **16 JVM + 5 emulator tests passed**, covering actual H.264 variable presentation timestamps and rotation, slow-motion seek, cancellation/reopen, bundled ML Kit inference on a no-person video, and YUV recording/decoding. Emulator inputs are synthetic fixtures, not a labelled cricket accuracy corpus.
- Manual Android UI smoke: created two teams and a match, selected toss/openers, recorded 4 runs, force-stopped/reopened app and observed 4/0 after 0.1 overs; undo returned 0/0 after 0.0 overs. No user data was used.
- Swift adapter/export: **14 tests passed** at the native checkpoint, including actual AVFoundation trimming of a generated 3-second H.264 source to a 1-second playable file, original unchanged. UIKit/Expo iOS linkage is not tested by this host-only suite.
- Independent integration review found scoring-identity, handover/snapshot, normal-video setup and Swift actor-boundary defects; fixes and regression evidence are tracked in execution.md.

## Explicit remaining validation / dependencies

- iPhone Expo development/release build, signing and device flows: pending; full Xcode is absent and the owner has no paid Apple Developer membership. Expo sign-in is complete. EAS physical-device signing stopped before Apple login; the free route requires local Xcode and personal Apple ID signing.
- Expo Go cannot run the custom analysis, live-camera, backup and export native modules. Use development or standalone builds.
- Firebase provisioning and Google/phone authentication: pending owner Google sign-in. Configuration script and adapters exist; cloud services have not been created/deployed by this migration.
- GitHub Actions jobs were not started due repository account billing/spending-limit failure. This is not a passing CI result. Local checks are used as evidence, with the remote failure visible.
- Paired labelled cricket videos, physical 120/240 FPS cameras, movement/heat/low-storage interruption tests, accessibility and full device end-to-end coverage remain.
- The separate `app.crickroutes.migration` identity preserves originals. Automatic original-account/session/journal/video migration is not complete; CRBK scoring and explicit analysis/video imports work. Do not switch release identity and claim seamless upgrade until this is implemented and tested.
- Account deletion has a documented remote-Auth/local-tombstone crash recovery edge case; queued writes stay suspended. See firebase/EXPO_SETUP.md.

The user’s main-branch consolidation request is separate from replacing or shipping the original native clients. Keep these limitations visible after a source merge.

## Final source-consolidation check

- Full shared suite: **132 core + 100 mobile = 232 tests passed**; scoring screen suite **6/6 passed**.
- Core/mobile TypeScript and mobile lint passed with no reported errors/warnings.
- Expo Doctor **21/21 passed** when its required npm executable was supplied in an isolated tool environment. The earlier missing-npm tool error was environmental.
- Contract validator passed all fixtures/config cross-references with 0 errors; both-platform Hermes exports passed.
- Standalone Android release-variant APK built, installed and launched with Metro stopped and adb port 8081 forwarding removed. Existing local emulator test data survived upgrading from the development APK. It is ARM64 and locally debug-key signed for testing, not a store-signing/release approval.
- Independent targeted re-review: 40 tests passed and no new P0/P1 in the reviewed fixes. The final P2 sender-handover gap was then fixed with a persistence/CAS regression: explicit completion disables further sender scoring and rejects a match changed since preparation.

- PR #44 merged into main via normal GitHub merge; 232 tests passed on the merged tree. The final lockfile includes the already-tested media-library/system-ui modules and frozen installation passed. All 29 redundant remote branches were removed only after exact-tip/ancestor verification.

## Expo account setup — 2026-10-12

- CLI identity and project lookup verified for `@ankush2026/crick-routes`.
- Android keystore generated and stored by EAS.
- Android development build [0f5be35f](https://expo.dev/accounts/ankush2026/projects/crick-routes/builds/0f5be35f-5e4f-4a9b-91de-b99dc5e81e18) submitted; submission is not proof of build completion or device validation.
- Mobile TypeScript and lint passed after linking. Firebase provisioning is still pending.

## iOS setup resumed — 2026-10-12

- Submitted [iOS Simulator development build 3b8b11f0](https://expo.dev/accounts/ankush2026/projects/crick-routes/builds/3b8b11f0-d18c-46ed-96ed-31a19fa2bada). Compilation and simulator/device execution are not yet verified.
- Physical-device EAS flow stopped at Apple login after the owner confirmed no paid membership. No Apple credentials were provided or device build submitted.
- Full Xcode is not installed; only Command Line Tools are selected. Personal Apple ID signing through local Xcode is the free device-testing route.

## Final review before local cleanup — 2026-10-12

- Shared regression suite re-run: 132 core + 100 mobile tests passed; mobile type checking and lint passed.
- First iOS Simulator EAS build failed on a Swift 6 non-Sendable ExpoView capture in the live pipeline callback (both simulator architectures). The callback now crosses queues through an explicitly MainActor-isolated Sendable closure with weak view ownership. An isolated strict-concurrency reproduction and runtime lifetime/main-actor check passed.
- Corrected iOS Simulator build: [a9b5a366](https://expo.dev/accounts/ankush2026/projects/crick-routes/builds/a9b5a366-0e50-42eb-bb66-f28d76da6a83). Check its result separately from the local reproduction; neither establishes physical camera accuracy.
- Owner requested removal of the local checkout and project-specific SDK/emulator/JDK/caches after remote verification. The standalone Android APK and installation notes are retained separately. Resume development by cloning main and reinstalling dependencies.
