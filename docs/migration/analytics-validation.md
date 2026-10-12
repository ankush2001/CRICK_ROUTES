# Expo video and native analytics validation

Status: source integration in progress. This is not device acceptance or a claim of native parity.

## Implemented source

- `mobile/modules/cr-analysis` is a local Expo module. iOS invokes the existing `OnDeviceAnalyticsEngine` with `VisionPoseSource` and `AVBallFrameSource`. The prebuild plugin copies the authoritative Swift sources into generated CocoaPods targets; it does not maintain a second tracked engine implementation.
- Original Apple Vision body pose, delivery segmentation, camera fitting, classical ball tracking, length and ranged speed calculations remain in `ios/Packages/CRCore`. Apple Vision is an OS framework; no new downloaded model or unreviewed weights were introduced on iOS. Real measurements remain beta and depend on input eligibility.
- The native boundary reads local-video duration, upright dimensions, nominal frame rate and file size from AVFoundation. Analysis reads actual sample presentation timestamps. Missing metadata never receives an invented default FPS.
- Conformed slow motion is explicit (1×, 4× or 8× in the UI). Native adapters convert timestamps into real seconds for physics and restore every delivery playback timestamp to file seconds. Capture-factor decisions from the camera-link branch are ported and tested. Camera recognition from technical metadata/original filenames, explicit lens eligibility, remembered per-camera answers, and capture provenance are wired into the import screen. Unvalidated wide lenses never receive invented correction coefficients.
- Expo camera recording is retained in `document/Videos` before the app receives its URI. Save failures retain the source for retry. Imported and recorded iOS videos mark the containing Videos directory excluded from OS backup before the save completes. Android app backup policy is configured centrally.
- Analysis setup provides batting hand, session mode, camera position, bowler, ball type, slow-motion factor and six-point calibration. Letterbox areas do not count as calibration taps; off/leg mapping follows handedness. The original engine performs the physical calibration fit.
- Analysis cancellation propagates to the native request; late results are discarded. Backgrounding cancels processing rather than silently finishing with a stale UI. Simulated output and results for another session are rejected by the real-analysis boundary.
- Android ML Kit pose extraction, actual timestamped ball-frame decoding and tracking, and shared pose/calibration/speed mathematics are integrated. An end-to-end adapter test uses an independently generated Swift flight, validates the complete output contract and enforces the 0.75 confidence ceiling. Android native build/instrumentation evidence is maintained by the Android migration agent.

## Executed checks

- Native/camera boundary tests cover `analysisEngine.test.ts`, `analysisEnginePlugin.test.ts`, `captureTiming.test.ts`, `legacyBackup.test.ts`, `liveBall.test.ts`, camera settings and camera domain behavior. Tests began with missing implementations. Cases cover invalid inputs, real/simulated provenance, cancellation, unique request IDs, metadata, slow motion, calibration and exact/repeatable Swift source preparation.
- Swift adapter package built against the real original engine modules on macOS. Native adapter checks cover: variable frame timestamps, real capture metadata, transformed ball windows, pose timing and upright dimensions, local-file boundaries, cancellation before registration and invalid requests.
- Command (normal Xcode toolchain): `swift test --package-path mobile/modules/cr-analysis`. This machine's command-line-only toolchain required `-Xswiftc -load-plugin-library -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib` plus a writable scratch path. XCTest was unavailable; tests use Swift Testing. Missing CLT framework search-path warnings did not prevent the native test run.
- Swift Expo binding passed syntax parsing. The standalone native pipeline typechecked with Swift 6. This does not prove the ExpoModulesCore iOS linkage or app signing.
- ESLint on the new analysis/capture TypeScript files passed. Repository-wide typecheck is coordinated by the integration agent while other UI changes are in flight.

## Acceptance still required

1. Build and install the Expo development app on physical iOS and Android devices. iOS core currently requires iOS 18 because the original core uses `Synchronization`; expose this requirement in release configuration.
2. Run permission denial, stop/start, background/resume, camera interruption, low storage, process termination, orientation and corrupt-video flows on both platforms. Confirm saved drafts and video retention after restart.
3. Run the same permissioned, labelled corpus on both pose adapters. Record segmentation agreement, metric bias, confidence, missed/extra deliveries, memory, thermals and runtime. Existing optional founder clips and generated clips are not a sufficient cross-device evaluation corpus.
4. Validate calibrated ball length/speed against labelled footage and independent measurements; leave unsupported metrics unavailable. Android implements actual extraction/tracking/calibration/speed; comparative field validation remains required.
5. Validate the new native live view on physical devices: iOS binds the original AVFoundation recorder and LiveFrameTap/LiveBallPipeline; Android uses strictly hardware-gated Camera2 regular high-rate YUV frames. Both need device validation for frame cadence, movement invalidation, calibration segments, thermal changes, speech, interruption and resumed recording. Maximum frame rate is reported from hardware, never assumed.
6. Validate Camera Link media-library permission/limited-access behavior and original-filename preservation with actual DJI/Osmo/GoPro files. All source branch histories have been merged into the migration branch. Delivery windows are now exported into a new video with AVFoundation/Media3; validate actual device codec, rotation, HDR and audio cases.

No cloud video uploads or production Firebase deployment are introduced by this module.

## Binary legacy backups

The native importer now reads the original `CRBK` header plus LZFSE payload on both platforms, limits input/output to 25 MiB and headers to 64 KiB, verifies the original FNV-1a checksum and record counts, and hands the decoded content to the transactional, conflict-safe importer. The picker reads a cache copy and never deletes the selected original. iOS uses Compression; Android uses Apple's BSD-licensed reference C decoder pinned to `e634ca58b4821d9f3d560cdc6df5dec02ffc93fd`, with license/provenance retained under `legacy/lzfse`.

After this extension, 19 TypeScript native/backup boundary tests and 12 Swift native/backup tests passed. A host-compiled C conformance executable successfully decoded an Apple-encoded synthetic 120-player payload byte-for-byte, detected output exhaustion, and rejected a corrupt stream. This validates decoder compatibility on the host; Android JNI linking/device execution still needs the Android development build. The latest repository mobile typecheck passed. `AnalysisSetup` now cancels on tab blur, accepts preference-derived `defaultHand`, and reports `onBusyChange` so pending-video deletion can be disabled during analysis.

## Camera Link, live capture and delivery exports

Camera Link now ports filename chapter grouping, model recognition, capture-rate inference, user-answer memory, lens classification/geometry gating, opt-in recent-library discovery and file-timeline delivery windows. Scan checks at most 200 recent accessible videos and never deletes library originals. Source sidecars preserve the picker/library filename instead of using the app’s renamed file. Before analysis, the selected capture metadata is saved to SQLite and included in the contract.

The iOS native live view reuses the original capture controller/recorder with explicit MainActor isolation (the original app applies this implicitly); a parity test checks the copied implementation. The module uses actual camera buffers with LiveFrameTap, shared LiveBallPipeline, six-point snapshot calibration, motion invalidation, thermal throttling and voice/VoiceOver. Final recordings and calibration segments are saved before emitting the outcome; subsequent analysis uses the entire calibration history, including intervals where movement paused geometry. Expo Camera and the native live view are separate capture modes and must not own the camera simultaneously.

Android live raw tracks are measured by the same portable ball mathematics, validated for monotonically increasing real timestamps, image bounds and bounce membership. Segment-specific calibrations are retained; final raw-track outcomes are reprocessed before persistence so event delivery timing cannot lose measured balls. Hardware gates and native sensor/frame behavior still require physical-device acceptance.

Delivery exports are real rendered videos, with JSON editing instructions also available. iOS uses AVMutableComposition and cancellable AVAssetExportSession; Android uses Media3 Transformer 1.9.0 to match Expo SDK 57’s video dependency. Native validation rejects unordered/overlapping/out-of-range windows, keeps the source untouched, verifies nonempty output and expected duration, and removes failed partial exports. Sharing uses a temporary output and deletes it after the share workflow.

The host AVFoundation export test creates a 3-second H.264 file, exports windows 0.2–0.7 and 1.8–2.3 seconds, verifies a 1-second nonempty output, and checks the original remains byte-identical. The native Swift package has **14 passing tests** including this actual codec/export check. This is a macOS framework validation, not an iPhone Expo binary build. The iOS UIKit/Expo live binding has only source/syntax verification because Xcode/iOS SDK is unavailable; EAS requires account access before native iPhone compilation can be claimed.
