# Expo video and native analytics validation

Status: source integration in progress. This is not device acceptance or a claim of native parity.

## Implemented source

- `mobile/modules/cr-analysis` is a local Expo module. iOS invokes the existing `OnDeviceAnalyticsEngine` with `VisionPoseSource` and `AVBallFrameSource`. The prebuild plugin copies the authoritative Swift sources into generated CocoaPods targets; it does not maintain a second tracked engine implementation.
- Original Apple Vision body pose, delivery segmentation, camera fitting, classical ball tracking, length and ranged speed calculations remain in `ios/Packages/CRCore`. Apple Vision is an OS framework; no new downloaded model or unreviewed weights were introduced on iOS. Real measurements remain beta and depend on input eligibility.
- The native boundary reads local-video duration, upright dimensions, nominal frame rate and file size from AVFoundation. Analysis reads actual sample presentation timestamps. Missing metadata never receives an invented default FPS.
- Conformed slow motion is explicit (1×, 4× or 8× in the UI). Native adapters convert timestamps into real seconds for physics and restore every delivery playback timestamp to file seconds. Capture-factor decisions from the camera-link branch are ported and tested. Automatic camera recognition, lens profiles and remembered per-camera answers are not yet wired into the import screen.
- Expo camera recording is retained in `document/Videos` before the app receives its URI. Save failures retain the source for retry. Imported and recorded iOS videos mark the containing Videos directory excluded from OS backup before the save completes. Android app backup policy is configured centrally.
- Analysis setup provides batting hand, session mode, camera position, bowler, ball type, slow-motion factor and six-point calibration. Letterbox areas do not count as calibration taps; off/leg mapping follows handedness. The original engine performs the physical calibration fit.
- Analysis cancellation propagates to the native request; late results are discarded. Backgrounding cancels processing rather than silently finishing with a stale UI. Simulated output and results for another session are rejected by the real-analysis boundary.
- Android ML Kit pose extraction and shared pose mathematics are being implemented by the Android migration agent; see its validation record before treating that adapter as runnable.

## Executed checks

- 15 Vitest tests across `analysisEngine.test.ts`, `analysisEnginePlugin.test.ts` and `captureTiming.test.ts` passed. Tests began with missing implementations. Cases cover invalid inputs, real/simulated provenance, cancellation, unique request IDs, metadata, slow motion, calibration and exact/repeatable Swift source preparation.
- Swift adapter package built against the real original engine modules on macOS. Seven native adapter tests passed: variable frame timestamps, real capture metadata, transformed ball windows, pose timing and upright dimensions, local-file boundaries, cancellation before registration and invalid requests.
- Command (normal Xcode toolchain): `swift test --package-path mobile/modules/cr-analysis`. This machine's command-line-only toolchain required `-Xswiftc -load-plugin-library -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib` plus a writable scratch path. XCTest was unavailable; tests use Swift Testing. Missing CLT framework search-path warnings did not prevent the final seven-test run.
- Swift Expo binding passed syntax parsing. The standalone native pipeline typechecked with Swift 6. This does not prove the ExpoModulesCore iOS linkage or app signing.
- ESLint on the new analysis/capture TypeScript files passed. Repository-wide typecheck is coordinated by the integration agent while other UI changes are in flight.

## Acceptance still required

1. Build and install the Expo development app on physical iOS and Android devices. iOS core currently requires iOS 18 because the original core uses `Synchronization`; expose this requirement in release configuration.
2. Run permission denial, stop/start, background/resume, camera interruption, low storage, process termination, orientation and corrupt-video flows on both platforms. Confirm saved drafts and video retention after restart.
3. Run the same permissioned, labelled corpus on both pose adapters. Record segmentation agreement, metric bias, confidence, missed/extra deliveries, memory, thermals and runtime. Existing optional founder clips and generated clips are not a sufficient cross-device evaluation corpus.
4. Validate calibrated ball length/speed against labelled footage and independent measurements; leave unsupported metrics unavailable. Android ball extraction/tracking/calibration/speed still require a genuine implementation and comparative validation.
5. Connect original live high-frame-rate frame taps, phone-motion/recalibration segments, speed-gun HUD/spell/voice and 240 fps capture to Expo before claiming live parity. Expo Camera recording currently does not expose the original native live frame pipeline; the UI states this limitation.
6. Complete camera-link automatic metadata/lens recognition, per-camera answers and crop/delivery-cut workflows. Keep camera-link and speed-gun source branches until their unique work is preserved and accepted.

No cloud video uploads or production Firebase deployment are introduced by this module.

## Binary legacy backups

The native importer now reads the original `CRBK` header plus LZFSE payload on both platforms, limits input/output to 25 MiB and headers to 64 KiB, verifies the original FNV-1a checksum and record counts, and hands the decoded content to the transactional, conflict-safe importer. The picker reads a cache copy and never deletes the selected original. iOS uses Compression; Android uses Apple's BSD-licensed reference C decoder pinned to `e634ca58b4821d9f3d560cdc6df5dec02ffc93fd`, with license/provenance retained under `legacy/lzfse`.

After this extension, 19 TypeScript native/backup boundary tests and 12 Swift native/backup tests passed. A host-compiled C conformance executable successfully decoded an Apple-encoded synthetic 120-player payload byte-for-byte, detected output exhaustion, and rejected a corrupt stream. This validates decoder compatibility on the host; Android JNI linking/device execution still needs the Android development build. The latest repository mobile typecheck passed. `AnalysisSetup` now cancels on tab blur, accepts preference-derived `defaultHand`, and reports `onBusyChange` so pending-video deletion can be disabled during analysis.
