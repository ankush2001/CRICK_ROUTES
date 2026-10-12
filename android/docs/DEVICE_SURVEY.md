# Device survey app: spec

> **Current context — 2026-10-12:** This remains a proposed research survey, not a built survey module. The active Expo Android adapter now performs runtime capability checks, but physical high-FPS coverage remains unverified. See [native adapter](../../mobile/modules/cr-analysis/android/README.md); the separate native-app roadmap in ADR 0001 is superseded.

Status: **spec only** (ADR 0001, Phase 0). Building it is a later task.

## Why

The pitch map needs 120–240 fps video, and on Android that depends on the phone: CameraX can only
offer high-speed recording when the phone maker exposes it to third-party apps, and many
mid-range phones record slow motion only in their own camera app (ADR 0001 §4). Before we promise
anything about Android slow motion we measure it on 5–10 real phones, mostly ₹10–30k models
common in India. ADR 0001 §6.3: if fewer than about half of the surveyed mid-range phones expose
120 fps or more to apps, Android's launch offer is pose analysis only and the pitch map is
"on supported phones".

## What it is

A tiny debug-only Android app (`app.crickroutes.survey`, its own Gradle module `:survey`, never
published on Play). One screen: **Run survey**, a progress list, then **Share results**. It
records nothing and keeps no video: test clips are written to the app's cache and deleted after
each check.

## What it checks

### 1. The phone

| Field | Source |
|---|---|
| Maker, model, device, board | `Build.MANUFACTURER`, `Build.MODEL`, `Build.DEVICE`, `Build.BOARD` |
| Chip | `Build.SOC_MANUFACTURER`, `Build.SOC_MODEL` (API 31+), else `Build.HARDWARE` |
| Android version, API level, security patch | `Build.VERSION.RELEASE`, `SDK_INT`, `SECURITY_PATCH` |
| RAM, free storage | `ActivityManager.MemoryInfo.totalMem`, `StatFs` on the app's files dir |
| Performance class | `Build.VERSION.MEDIA_PERFORMANCE_CLASS` (API 31+) |

### 2. Every camera (front and back, including physical lenses behind a logical camera)

| Check | How |
|---|---|
| Camera ID, facing, logical/physical, focal lengths | `CameraManager.getCameraCharacteristics` (`LENS_FACING`, `LENS_INFO_AVAILABLE_FOCAL_LENGTHS`, `getPhysicalCameraIds`) |
| Hardware level | `INFO_SUPPORTED_HARDWARE_LEVEL` (LEGACY, LIMITED, FULL, LEVEL_3) |
| Constrained high-speed support | `REQUEST_AVAILABLE_CAPABILITIES` contains `CONSTRAINED_HIGH_SPEED_VIDEO` |
| High-speed sizes and fps ranges | `StreamConfigurationMap.getHighSpeedVideoSizes()` and `getHighSpeedVideoFpsRangesFor(size)`: record every (size, fps range), e.g. 1920x1080 @ [240, 240] |
| CamcorderProfile high-speed entries | `CamcorderProfile.hasProfile(id, QUALITY_HIGH_SPEED_1080P / 720P / 480P)`, with `videoFrameRate` |
| CameraX high-speed capabilities | CameraX 1.5+: `Recorder.getHighSpeedVideoCapabilities(cameraInfo)` and its supported qualities and frame rates (experimental API) |
| Normal-speed limits | Highest fps CameraX offers for regular video at 1080p and 720p (`CameraInfo.getSupportedFrameRateRanges`) |

### 3. A real recording (the number that counts)

For the back main camera, and each back camera that claims high speed:
record 3 seconds at the best high-speed mode CameraX offers (240, else 120), then read the file
back with `MediaExtractor` and count frames and timestamps.

| Result | Meaning |
|---|---|
| Delivered fps | Frames ÷ duration from sample timestamps (not the container's nominal rate) |
| Dropped or duplicated frames | Gaps over 1.5x the expected interval; identical timestamps |
| Encoded size, bitrate, codec | `MediaFormat` of the track |
| Failure | The exception or error code, if the session couldn't start |

A phone "supports the pitch map" only if a real 1080p or 720p recording delivers at least
120 fps with under 2 % dropped frames. A claimed capability alone doesn't count.

### 4. NPU, GPU and decode speed (for pose and ball tracking)

| Check | How |
|---|---|
| GPU | `GLES20.glGetString(GL_RENDERER / GL_VENDOR)` |
| NNAPI / LiteRT delegates | Which delegates load: GPU delegate, NNAPI (where still present), vendor delegates (Qualcomm QNN, MediaTek NeuroPilot) if their libraries are found |
| Pose speed | MediaPipe Pose Landmarker (lite and full) on 100 bundled frames in VIDEO mode, CPU then GPU delegate: median and 90th-percentile ms per frame |
| Decode speed | Decode the 3-second high-speed clip from step 3 with `MediaCodec` to `ImageReader`: frames per second achieved |
| Thermal state | `PowerManager.getCurrentThermalStatus()` before and after the run |

The bundled frames are synthetic or from our own licensed clips (Maya's data-licence rules in
docs/NEXT.md §3); no user video is ever used.

## How results are collected

1. The app writes one JSON file per run, `survey-<model>-<timestamp>.json`, with a schema version
   (`"v": 1`), every field above, the app version and the run time. No account, no location, no
   IMEI, serial number or advertising ID: only what describes the model, not the person.
2. **Share results** opens Android's share sheet, so the tester sends the file by WhatsApp or
   email to the founder. No network code and no backend in the app: nothing is uploaded on its
   own, and no data leaves the phone unless the tester chooses to send it.
3. The founder (or an agent he asks) drops the files into `android/docs/survey/` and a small
   script turns them into a table in this folder: model, price band, Android version, chip,
   claimed high-speed modes, delivered fps, pose ms per frame, verdict.
4. Testers: the founder, friends and family, 5–10 phones, mostly ₹10–30k models (Redmi, Realme,
   Samsung A/M series, Vivo, Oppo, Motorola), plus one Pixel as a reference. Each tester is asked
   first and told exactly what the file contains.

## Out of scope

Play Store distribution, analytics SDKs, crash reporting, any upload endpoint, and anything that
records or keeps video beyond the 3-second test clip deleted after reading.

## Open questions for the board

- **Aria:** which 5–10 models to borrow first, by sales in our price band (Kabir's MARKET.md data).
- **Maya:** the one-paragraph consent text shown before the run.
- **Dev:** whether the MediaPipe model files (about 3–9 MB each) are bundled in the survey APK or
  downloaded on first run (bundling avoids any network code; recommended).
