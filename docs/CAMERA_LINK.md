# Camera Link: action cameras with Crick Routes (research, design and plan)

> **Current context — 2026-10-12:** The original camera-link history is integrated into main and its branch removed. Expo import timing, lens/camera review, persisted preferences and cut/export flows are implemented. The hardware research/tests below remain dated; remote control is not implied. See [parity](migration/parity.md) and [analytics validation](migration/analytics-validation.md).

Owner: 📷 Camera Lab (Rohan: connectivity, lead; Tara: pairing and capture UX; Vikram: video
pipeline and lens correction). State as of **2026-10-06**. The founder approved **phase 1
(Osmo Nano, import-first)**; its core is on the `camera-link` branch: see **§20** for what
shipped and what's left. The decision record is [ADR 0002](adr/0002-camera-link.md).

Sources are public pages, cited inline and listed in §19. **Unverified** marks anything we could
not check ourselves. **(calc)** marks a number we worked out, not measured. **T1–T9** are the
founder's tests with his Osmo Nano (§2.5): several design choices wait on them.

---

## 1. Short answer

- **The Osmo Nano can't be controlled by any third-party app today.** DJI publishes no SDK for
  Osmo cameras. DJI's open Bluetooth remote protocol (an MIT-licensed demo for the GPS remote)
  covers the Osmo Action 4, 5 Pro and 6 and the Osmo 360, **not the Nano**. DJI's own
  accessory list marks the Nano as **not compatible** with that remote. So for the Nano:
  **no remote start/stop, no live preview, no wireless download into our app**.
- **But its footage can reach us in three supported ways**: (1) a **USB-C cable** from the
  Vision Dock to an iPhone ("USB mode"; the manual says you then use the phone's album or file
  manager), (2) **DJI Mimo** downloads over Wi-Fi, then the clip is in Photos or shared to us,
  (3) **export to the dock's microSD card** and a card reader. Phase 1 is therefore
  **import-first, made to feel seamless**: an import card that spots new Nano clips, recognises
  the camera from the file, fixes the frame rate, corrects the lens, cuts out the deliveries and
  keeps only those.
- **The Nano does shoot 240 fps, but only as "8× slow motion" at 1080p.** Normal video stops at
  60 fps. DJI says its Osmo Action slow-motion files play at **30 fps** (the 240 frames are
  stretched 8×). If the Nano does the same (**T1**), our ball timing would be 8× wrong unless
  we correct it. The spike in §13 handles it.
- **143° wide lens.** Our calibration assumes a plain pinhole camera, so wide footage would break
  the stump-tap calibration. Fix: the camera's **Standard (Dewarp)** mode, or our own
  **per-model lens profile** applied to the tapped points, ball centres and pose joints (§9).
- **The Nano solves a real problem we already have:** ball tracking wants the camera at
  **2–2.5 m behind the bowler** ([BALL_TRACKING.md](BALL_TRACKING.md) §4.1). A 52 g magnetic
  camera clipped to a net post is the cheapest way to get there.
- **AirPods-style pop-up:** the real AirPods sheet (appears on its own, with no app open) is
  Apple-only. What we can build is **AccessorySetupKit** (iOS 18+): a system sheet with our
  product picture, shown **inside our app**, for Bluetooth or Wi-Fi accessories. It suits a
  **second iPhone** (Apple's own sample uses one) and GoPro. It doesn't help the Nano, because
  even if we can see it, there's nothing we can control after pairing.
- **Soonest true "pop-up" experience: a second iPhone as the remote camera** (no purchase if the
  founder has two phones): pairing sheet, live preview, remote start/stop, files sent back.
  **GoPro is phase 3**: its Open GoPro API does BLE control, Wi-Fi preview and media download,
  but it needs a camera to test with.
- **Price:** keep it inside **one Crick Routes Pro plan**. Rule: **pay for convenience and new
  capabilities, never for accuracy or your own data.** Importing any video by hand stays free,
  as it is today.

---

## 2. DJI Osmo Nano (phase 1)

### 2.1 What it records

| Item | Osmo Nano | Source |
|---|---|---|
| Launch / price | 23 Sep 2025, US$299 | [Newsshooter](https://www.newsshooter.com/2025/09/23/dji-osmo-nano/) |
| Sensor, lens | 1/1.3″ CMOS, **143° FOV**, f/2.8, focus 0.35 m–∞ | [Cathay Photo spec sheet](https://www.cathayphoto.com.sg/cameras/action-cameras/dji-osmo-nano-standard-combo-64gb) |
| Normal video | 4K, 2.7K and 1080p (16:9 and 4:3) at 24/25/30/48/50/60 fps | Newsshooter; Cathay Photo |
| Slow motion | **4K and 2.7K: 4× (120 fps). 1080p: 8× (240 fps) or 4× (120 fps)** | [DJI FAQ](https://www.dji.com/nano/faq); Newsshooter |
| Codec, bitrate | MP4 (HEVC), max **120 Mbps**, exFAT, 10-bit and D-Log M | Cathay Photo |
| Field of view modes | "RS \| Wide" icon switches the FOV to **Standard (Dewarp)**; a later firmware added "Natural Wide" (**unverified**: search summary of DJI pages) | DJI FAQ |
| Stabilisation | EIS: Off (largest FOV), RockSteady, HorizonCorrection (±15°), HorizonBalancing (±30°) | [User manual v1.2](https://terra-1-g.djicdn.com/6189933d30024fc1b331bffe4fe41837/osmo-nano/UM/20260626/Osmo_Nano_User_Manual_en.pdf) p.15 |
| Gyro data | "To record videos with Gyro data, disable EIS Mode and set the camera FOV to Wide" | Manual p.15 |
| Pre-Rec, loop | **Pre-Rec** saves a set time *before* you press record; loop recording overwrites old footage | Manual p.14–15 |
| Timecode | **No** | DJI FAQ |
| Storage | Records **only to internal storage**: 64 GB model has 48 GB free, 128 GB has 107.6 GB. The microSD slot is in the dock and is for **export only** | DJI FAQ; manual p.18 |
| Battery | Camera alone **90 min**; with the Vision Dock **200 min** (1080p/24 fps) | DJI FAQ; Cathay Photo |
| Temperature | Operating **−20 to 45 °C**; charging 5–40 °C | Cathay Photo |
| Heat advice | "It is normal for the camera to become warm…": use the case, ventilation, lower resolution or frame rate | DJI FAQ |
| Wireless | Wi-Fi 802.11 a/b/g/n/ac/ax (2.4 and 5.8 GHz), camera BLE 5.1, dock BLE 5.4 | Cathay Photo |
| Size, mount | Camera 52 g, magnetic; dock 72 g with a 1.96″ screen; camera waterproof to 10 m | Cathay Photo |
| Voice control | Yes ("Enable Voice Control to control the camera with voice commands") | Manual p.16 |

**Storage maths (calc):** 120 Mbps is 15 MB/s, about **0.9 GB a minute** at the maximum
bitrate. 48 GB of internal storage is roughly **53 minutes** at that rate. A one-hour net session
wouldn't fit on the 64 GB model. The real slow-motion bitrate is **unknown** (**T1**). This is
why "keep only the deliveries" matters (§11).

### 2.2 The 240 fps catch: conformed slow motion

DJI forum answers about the Osmo Action range say slow-motion files **always play at 30 fps**,
whether they were shot 4× or 8× (search summary of DJI forum threads; the pages didn't render
for us, so **unverified**). The Nano lists 240 fps only as "8× slow motion", so its file
probably says **30 fps**. Our pipeline reads `nominalFrameRate`
([VideoImport.swift](../ios/CrickRoutes/Data/VideoImport.swift)), so today it would:
- show "30 fps: pitch map will be approximate" (`VideoQualityChecker.standardFPS`), and
- time the release and bounce **8× too slow**, which would make any future speed 8× too low.

**Fix (designed, spike in §13):** carry a `CaptureRate` (file fps × slow-motion factor) with
every imported clip. Detect it from the file where we can (silent 30 fps DJI file → ask). When
in doubt, ask once ("Was this filmed in Slow Motion 8×?") and remember the answer per camera.
Founder test **T1** settles what the file actually says.

### 2.3 Every way footage and control can reach a third-party app

| Route | Works? | What reaches us | Notes |
|---|---|---|---|
| **Official DJI SDK for Osmo** | ❌ | — | No public Osmo SDK. DJI's Mobile SDK is for drones. Nothing for the Nano |
| **DJI open BLE remote protocol** ([Osmo-GPS-Controller-Demo](https://github.com/dji-sdk/Osmo-GPS-Controller-Demo), MIT) | ❌ for Nano | Record start/stop, mode switch, status, GPS push | Lists Osmo 360, Action 6, 5 Pro and 4 only. DJI's [accessory list](https://dl.djicdn.com/downloads/Osmo_Nano/20251124/DJI_Osmo_Series_Accessories_List_en.pdf) (2025-11-24) marks the GPS Bluetooth remote **×** for the Nano. Media download, Wi-Fi and live view aren't in the protocol for any model |
| **Reverse-engineering Mimo's Wi-Fi protocol** | ⛔ don't | (live view, files) | Undocumented, breaks with firmware, and risks DJI's terms. Not proposed |
| **USB-C cable via the Vision Dock** | ✅ (T2) | Original files | Manual p.19: attach the camera to the dock (lens forward), connect the phone, "view and transfer photos and videos via the device album or file management". Settings → USB mode if it isn't recognised. Whether the iPhone sees it as a drive in **Files** or as a camera in **Photos → Import** is **T2** |
| **microSD export from the dock** | ✅ | Original files | "Export to SD card" (manual p.18), then a USB-C card reader on the iPhone, then **Files** |
| **DJI Mimo over Wi-Fi** | ✅ (T3) | A copy of the file | Mimo downloads from the camera (manual p.19). Whether the copy lands in **Photos** automatically, and whether it keeps the original resolution, bitrate and frame rate, is **T3**. An old DJI note says iPhone albums once rejected some 4K60 files, so Mimo dropped that option (**unverified**, old) |
| **Share sheet / AirDrop from Mimo or Photos** | ✅ (T4) | A copy | We'd add a "Copy to Crick Routes" share target (document types or a share extension). AirDrop to another device keeps originals (Apple behaviour); Mimo's share may re-encode (**T4**) |
| **USB webcam (UVC)** | ❌ on iPhone | — | External UVC cameras work only on **iPad** with USB-C, not iPhone ([Apple forums](https://developer.apple.com/forums/thread/775883)). Re-check on iOS 27 |
| **Bluetooth: just detect it nearby** | ❓ (T6) | Presence only | We don't know what the Nano advertises. Even if AccessorySetupKit can match it, there is nothing to control afterwards |

**Honest summary:** for the Nano, Crick Routes can be a **great importer**, not a remote control.
Every "seamless" moment in phase 1 has to come from Photos, Files and smart defaults (§7).

### 2.4 What's good about the Nano for us
1. **Height:** 52 g and magnetic, so it can be clamped on a net post or a light stand at 2–2.5 m.
   That's where our length error is roughly halved (calc, [BALL_TRACKING.md](BALL_TRACKING.md) §4.1).
2. **The phone stays in the shade.** The phone isn't the thing baking at 240 fps in the sun (but
   see §12: the Nano is only rated to 45 °C).
3. **Dock screen as a viewfinder**, wirelessly, when the camera is detached (manual p.9). That
   gives the framing check without our app.
4. **Pre-Rec plus voice control** could capture each ball hands-free (**T8**).
5. **Gyro data** (EIS off, Wide) could later tell us whether the camera moved during a delivery
   (the "camera moved" check in BALL_TRACKING §10a).

### 2.5 Founder tests with the Osmo Nano (about 1 hour at home plus 1 net session)

| # | Test | Decides |
|---|---|---|
| T1 | Record 20 s in **Slow Motion 1080p 8×**. Check the file name, fps, duration and audio track (Mac: `ffprobe` or QuickTime "Show Movie Inspector") | The capture-rate fix (§2.2); DJI file-name pattern (§13) |
| T2 | Vision Dock → USB-C → iPhone: does it show in **Files** (as a drive) or in **Photos → Import**? Copy speed for a 2 GB file | The main phase 1 route |
| T3 | Download the same clip with **Mimo**: is it in Photos? Same size, fps and bitrate as the T2 copy? | Whether the Photos watcher sees originals |
| T4 | Share from Mimo and from Photos (AirDrop to self): is the file unchanged? | Share-target route |
| T5 | In slow motion, which FOV and EIS options are allowed? Is **Standard (Dewarp)** available at 240? | Lens plan (§9) |
| T6 | Scan with a free BLE scanner (for example nRF Connect): the Nano's advertised name, services and company ID | Whether a "Nano nearby" hint is possible at all |
| T7 | 30 minutes at 240 fps in the sun on a hot day: does it warn, stop or drop frames? | Heat claims (§12) |
| T8 | Pre-Rec plus voice "start/stop recording" from the bowler's end | Hands-free capture idea |
| T9 | Film an A4 checkerboard (printed, or on a laptop screen) for 60 s in the chosen mode, moving it around the frame | Our first Nano lens profile (§9) |

---

## 3. GoPro (phase 3: needs a test camera)

| Item | Finding | Source |
|---|---|---|
| API | **Open GoPro**: BLE for pairing, settings, shutter and turning Wi-Fi on; then HTTP at `10.5.5.9:8080` over the camera's Wi-Fi access point, or over USB (NCM, `172.2X.1YZ.51:8080`) | [Open GoPro HTTP spec](https://gopro.github.io/OpenGoPro/http) (`.openapi.json` v2.0, read via GitHub) |
| Cameras named in the spec | HERO9, 10, 11, 11 Mini, 12, **13** Black, LIT HERO, **MAX 2** | same |
| What it can do | Settings (resolution, fps, **lens incl. Linear**, HyperSmooth), shutter, presets, **preview stream** start/stop, **media list**, **download** (`/videos/DCIM/{dir}/{file}`), thumbnails, **GPMF telemetry**, webcam mode, turbo transfer, keep-alive, sleep, Camera-on-Home-Network (COHN) | same |
| Preview | UDP MPEG-TS on port **8554**; about **210 ms** minimum latency; only **one Wi-Fi client** at a time, up to **4 BLE** connections | [Open GoPro FAQ](https://gopro.github.io/OpenGoPro/faq) |
| 240 fps | HERO13 Black: **2.7K and 1080p at 240 fps**; digital lenses include **Linear** (distortion removed in camera) | [Cathay Photo HERO13](https://www.cathayphoto.com.sg/cameras/action-cameras/gopro-hero13-black) (retailer) |
| File names | `G<quality><chapter><id>.MP4` (X/H/M/L, chapters 01–99 at 4 GB, id 0001–9999), `LRV` proxies, `THM` thumbnails. A third-party blog says GX/GH mean HEVC/H.264; **GoPro's own spec says quality level**. We follow the spec | Open GoPro spec, "Media › Chapters" |
| Licence | Python and Kotlin SDKs: **MIT**. The repo root LICENSE only points at third-party licences (GitHub can't classify it). The open HTTP/BLE API is described as "free, open-source". GoPro's native camera-control **SDKs need an application**. Commercial terms for the open API: **unverified**, so ask GoPro before shipping | [OpenGoPro repo](https://github.com/gopro/OpenGoPro), [GoPro developer page](https://gopro.com/en/us/info/open-gopro) |
| Swift sample | `demos/swift/EnableWiFiDemo`: Core Bluetooth discovery, enable Wi-Fi, read SSID and password, join with `NEHotspotConfigurationManager` | repo |

**For us:** GoPro is the camera where the full experience is possible: pairing sheet, settings
pushed by the app (1080p 240, Linear lens, HyperSmooth off), live framing preview with our
chips, remote record, download straight into the analysis. Effort is in §14.

## 4. Others, briefly

| Camera | Route | Verdict |
|---|---|---|
| **Insta360** (X-series 360; Ace Pro) | Camera SDK and Media SDK, **application required** (approval by email in about 3 working days). The iOS SDK v1.10.4 (2026-08-28) lists X6, X5, X4 Air, X4, X3 and older; **Ace Pro / Ace Pro 2 are Android-only** in the SDK | Later, if users ask. 360 footage needs reframing before analysis ([Insta360 SDK FAQ](https://onlinemanual.insta360.com/developer/en-us/resource/sdk)) |
| **DJI Osmo Action 4 / 5 Pro / 6, Osmo 360** | DJI's open BLE protocol: **record start/stop, mode, status** (no preview, no download). Action 6: 1080p 240, about 155° FOV, from 18 Nov 2025 ([Camera Jabber](https://camerajabber.com/photography-news/dji-osmo-action-6-price-specification-and-release-date-announced)) | "Remote shutter + import" tier. Needs one of these cameras to test |
| **Second iPhone** | Our own app on both phones: Network framework (Bonjour + `NWListener`/`NWConnection`) or Multipeer Connectivity; AccessorySetupKit pairing sheet (§8) | **Best "seamless" candidate**: full control, preview, files, time sync, all our code. Any iPhone XS or later records 1080p 240 ([HOW_TO_RECORD.md](HOW_TO_RECORD.md) §4) |

---

## 5. Apple frameworks

| Need | Framework | Requirements | Paid Apple account? |
|---|---|---|---|
| AirPods-style pairing sheet | **AccessorySetupKit** (iOS 18+; our minimum is iOS 18) | Info.plist `NSAccessorySetupKitSupports` = `Bluetooth` and/or `WiFi`. For Bluetooth also `NSAccessorySetupBluetoothServices`, `NSAccessorySetupBluetoothNames` and/or `NSAccessorySetupBluetoothCompanyIdentifiers`; the app **crashes** if discovery uses identifiers not listed. Each display item needs a company ID or service UUID **plus** a name substring, manufacturer data or service data; or an SSID / SSID prefix for Wi-Fi. Optional custom filtering of discovered devices; one-time migration of already-paired devices. The person gets no general Bluetooth permission prompt ([Apple docs](https://developer.apple.com/documentation/accessorysetupkit/discovering-and-configuring-accessories)) | No entitlement is named in the docs; **verify on the free team** on device. Not in Apple's capability table |
| Can a third-party camera be matched? | Yes, if we know what it advertises: there's no rule that we must make the accessory. GoPro's BLE advertising is documented; Osmo Action 5 Pro's service is reported as `FFF0` by developers ([Garmin forum](https://forums.garmin.com/developer/connect-iq/f/discussion/441821/garmin-connect-iq-widget-epix-pro-gen-2-controlling-dji-osmo-action-5-pro-over-ble), **unverified**); Nano unknown (**T6**) | — | — |
| BLE control after pairing | Core Bluetooth | `CBCentralManager` with the ASK-provided identifier | No |
| Join a camera's Wi-Fi | `NEHotspotConfigurationManager`, plus `joinAccessoryHotspot(_:passphrase:)` for ASK accessories (iOS 18) | **Hotspot** capability | **Yes**: Apple lists Hotspot for paid members only ([capability table](https://developer.apple.com/help/account/reference/supported-capabilities-ios)). Whether `joinAccessoryHotspot` avoids that is **unverified** |
| Large file from USB-C drive or SD reader | SwiftUI `fileImporter` / `UIDocumentPickerViewController`, security-scoped URLs, `NSFileCoordinator`, then copy into the app's container in chunks with progress | None | No |
| New clips in Photos | PhotoKit: `PHFetchOptions` (creation date since last check), `PHAssetResource.originalFilename` (to spot `DJI_…`), `PHPhotoLibraryChangeObserver` while open | Photos **read** access (full, or limited to chosen items) | No |
| Long copies or analysis | `URLSession` background config (HTTP downloads, for GoPro); **`BGContinuedProcessingTask`** (iOS 26: starts in the foreground, keeps running with a system progress Live Activity) | Background modes | No (Background modes is free) |
| Second iPhone | Network framework or Multipeer Connectivity | `NSLocalNetworkUsageDescription`, `NSBonjourServices` | No |
| Thermal | `ProcessInfo.thermalState` | — | No |
| Sell Pro | StoreKit 2 in-app purchase | **In-App Purchase** capability | **Yes** (paid program only, per the same table) |
| UVC webcam | `AVCaptureDevice` external | — | iPad only |

Not useful for us: Wi-Fi Aware (iOS 26) needs Wi-Fi Aware **certified** accessories, and neither
DJI nor GoPro says theirs are (**unverified**). Continuity Camera works with a Mac or Apple TV only.

---

## 6. Support matrix

✅ yes · 🟡 partly / with a manual step · ❌ no · ❓ untested

| Camera | Pairing sheet (ASK) | Remote control | Live preview | Download into app | Import (Files / Photos / share) | 240 fps | Lens | Phase |
|---|---|---|---|---|---|---|---|---|
| **iPhone (this phone)** | — | ✅ (built) | ✅ (built) | — | — | ✅ 1080p | ✅ pinhole fits | today |
| **DJI Osmo Nano** | ❓ presence only (T6) | ❌ | ❌ (dock screen only) | ❌ | ✅ USB-C/dock, microSD, Mimo → Photos (T2–T4) | 🟡 slow-mo only, conformed (T1) | needs Dewarp or a profile | **1** |
| **Second iPhone** | ✅ (Apple's sample does it) | ✅ | ✅ | ✅ | ✅ | ✅ 1080p | ✅ | **2** |
| **GoPro HERO9–13, MAX 2** | ✅ (BLE documented) | ✅ BLE + HTTP | ✅ UDP ~210 ms | ✅ HTTP / USB | ✅ | ✅ (HERO13: 2.7K/1080p) | Linear mode or profile | **3** (needs a camera) |
| **Osmo Action 4 / 5 Pro / 6, Osmo 360** | 🟡 (FFF0 reported) | 🟡 start/stop, mode | ❌ | ❌ | ✅ | ✅ 1080p (Action 6) | Dewarp or profile | 4 (needs a camera) |
| **Insta360** | 🟡 (SDK) | 🟡 SDK, after approval | 🟡 SDK | 🟡 SDK | ✅ | varies | 360 reframing | later |
| **Any other camera** | ❌ | ❌ | ❌ | ❌ | ✅ (free, as today) | varies | profile if known | — |

---

## 7. Phase 1: the Osmo Nano flow, screen by screen

Principle: **the Nano records, the phone does everything else**, and the person makes as few
choices as possible. Every screen reuses the existing flow
([NewAnalysisFlow](../ios/CrickRoutes/Features/NewAnalysis/NewAnalysisFlow.swift):
setup → source → preview → pipeline) and the calibration screen.

**S0. Add your camera (once, from Me → Cameras or the first Nano import)**
```
┌──────────────────────────────────┐
│  [illustration: Nano on a net    │
│   post, 2–2.5 m, behind bowler]  │
│  Osmo Nano                       │
│  Set it up once:                 │
│  ✓ Slow Motion · 1080p · 8×      │
│  ✓ Stabilisation (EIS): Off      │
│  ✓ Field of view: Standard       │  ← or Wide, after T5 (§9)
│  ✓ Clip it 2–2.5 m high, behind  │
│    the bowler, both stumps in view│
│  [ I've set it up ]              │
└──────────────────────────────────┘
```
The settings card is copy from T1/T5, with a "Why?" line under each. We remember the camera, so
later imports skip every question this screen answers.

**S1. Session (existing)**: camera position defaults to "Behind the bowler" when the camera is a Nano.

**S2. Video: a third option** next to "Record on this iPhone" and "Choose from Photos":
```
  [ From your Osmo Nano ]
     ① Cable  (dock → USB-C → iPhone)       fastest, originals
     ② DJI Mimo (Wi-Fi) → then come back
     ③ microSD card reader
```
① opens the Files picker (the dock or card appears as a location, **T2**). ② shows 3 short steps;
we don't deep-link into Mimo (its URL scheme is undocumented).

**S3. Import card (the seamless moment).** When the app comes to the foreground, it checks Photos
for videos created since the last check whose original file name looks like a DJI or GoPro file
(§13). A card slides up on Home and on the Video step:
```
┌──────────────────────────────────┐
│ 📷 4 new Osmo Nano clips · 3.8 GB │
│    Today, 6:10–7:05 pm           │
│ [ Analyse all ]   [ Choose ]   ✕ │
└──────────────────────────────────┘
```
iOS doesn't let us watch Photos in the background, so this happens **on app open**, not as a
notification. It only appears with Photos access (full, or for limited access we fall back to
the picker). It can be turned off.

**S4. Copying**: a progress bar per clip with the time left. We check free space first ("Needs
3.8 GB, you have 2.1 GB: copy 2 of 4, or free up space"). Copies continue with
`BGContinuedProcessingTask` if the person leaves the app (iOS 26+; on iOS 18–25 we keep the
screen awake and say "keep the app open").

**S5. Clip check (existing check screen, new rows)**
```
  Osmo Nano · 1080p · Slow Motion 8× → 240 fps ✅
  Lens: Standard (Dewarp) ✅          or "Wide · corrected with the Nano profile"
  4:12 · 3.8 GB
```
If the slow-motion factor can't be read, we ask once: "Was this filmed in Slow Motion 8×?"
(Yes / No / Not sure → treated as no, and the pitch map says "not measurable: frame rate unknown").

**S6. Deliveries found (new)**
```
  Found 7 deliveries   [filmstrip ▢▢▢▢▢▢▢]
  ☑ Keep only the deliveries (frees about 3.5 GB)
  [ Continue ]
```
The cut keeps 1 s before release and 1.5 s after the bounce (to tune). Originals stay where they
were (camera, Photos); we never delete them for the person. A "Delete originals from Photos"
button may come later, with the system's own confirmation.

**S7. Calibration (existing tap screen)**: the still is shown as recorded. The pitch outline is
drawn through the lens model, so it curves to match a Wide picture. The taps go through the
undistortion before the fit (§9). One calibration covers every clip from the same
mount, because the Nano didn't move between clips (the "camera moved" check warns if it did).

**S8. Analysis (existing)**, with the source on the result: "Filmed on Osmo Nano · 240 fps".

**Error states**
| Situation | What the person sees |
|---|---|
| Normal video at 24–60 fps, not slow motion | "60 fps: footwork and head work; pitch map needs Slow Motion 8×" (the existing warning, plus a "How to set up" link) |
| Conformed fps unknown | The one-time question in S5 |
| EIS was on (gyro data missing, or the warping can't be ruled out) | "Stabilisation may have been on. It bends the picture, so lengths may be off. Turn EIS off next time." Pitch-map confidence is capped |
| Lens mode unknown or the profile doesn't fit (taps fit worse than the threshold) | "This doesn't look like the Standard (Dewarp) view. Which field of view did you use?" |
| File re-encoded (Mimo or share): bitrate or size well below the original | "This copy looks compressed. Use the cable for the best pitch map." |
| Not enough space | S4 message |
| Clip in iCloud only | The existing message: "check you're online so it can download" |
| Over 90 minutes (current limit) | "Split it, or import with Keep only the deliveries" (the auto-cut runs before the limit applies) |
| Camera stopped early (heat or battery): file truncated | "This clip ends suddenly at 18:42. The camera may have overheated or run out of battery." |
| No deliveries found | "We couldn't find bowling in this clip. Was the camera behind the bowler?" with the option to analyse the whole clip anyway |

---

## 8. The AirPods-style pop-up: what's possible, and when

| Level | What it is | Possible for us? |
|---|---|---|
| **L1. System pop-up with no app open** (AirPods, Apple Watch) | iOS notices the device nearby and shows a sheet by itself | **No.** Apple-only proximity pairing. No public API |
| **L2. System accessory sheet inside our app** | **AccessorySetupKit**: our app calls `showPicker`; iOS shows a sheet with our picture and name of each nearby matching device; one tap pairs it and grants Bluetooth/Wi-Fi access to that device only | **Yes, iOS 18+**: for a **second iPhone** (Apple's sample `ASKSampleAccessory` turns a phone into the accessory, needing 2 devices on iOS 18+), **GoPro** (documented BLE), and maybe Osmo Action/360. **Not useful for the Nano** |
| **L3. Our own "it just knows" cards** | Import card (S3), camera remembered, settings card, "same mount as last time?" | **Yes, every camera, phase 1** |

**Design for L2 (phase 2, second iPhone):**
```
Phone A (batter's coach)                 Phone B (on the stand)
"Add a camera" ─────────────────────┐    Crick Routes → "Use as camera"
                                    │    (advertises our BLE service)
 ┌───────────────────────────────┐  │
 │   [illustration of an iPhone  │◄─┘
 │    on a stand]                │
 │   Ankush's iPhone 13          │
 │   Crick Routes camera         │
 │        [ Connect ]            │
 └───────────────────────────────┘
→ then a 4-digit code on Phone B, typed or confirmed on Phone A (the BLE link's own pairing, or our TLS-PSK)
→ Live preview on A with the framing chips; Record/Stop on A; clips sent to A over Wi-Fi
```
Our product image must be our own drawing: no DJI or GoPro photos or logos (§18, F8).

---

## 9. Lens correction

**Why it matters:** `PitchCalibration` models "a pinhole camera … principal point at the image
centre, square pixels" with no distortion
([PitchCalibration.swift](../ios/Packages/CRCore/Sources/CREngines/PitchCalibration.swift)).
At 143° the picture bends strongly near the edges, where the near crease usually is. The fit
would be rejected (taps worse than 8 px RMS) or, worse, accepted with biased lengths.

| Option | How | For | Against |
|---|---|---|---|
| **A. Camera's own correction** (Nano "Standard (Dewarp)", GoPro "Linear") | The person picks it in S0 | No work; pinhole model then (nearly) fits | Narrower view; residual distortion unknown; may be unavailable at 240 fps (**T5**); we can't read the mode from the file (**unverified**) |
| **B. Per-model lens profile** | OpenCV-style model per camera **and** mode (resolution, aspect ratio, FOV setting): fisheye (Kannala–Brandt k1–k4) for Wide; Brown–Conrady (k1, k2, k3, p1, p2) for Dewarp/Linear; plus fx, fy, cx, cy | Full view; works on any footage once profiled | One profile per mode; must be measured and validated |
| C. Estimate distortion from the taps | Fit k1 from the six taps | No profile needed | Too few points; would hide errors. **Rejected** |

**Plan (Vikram):**
1. **Recommend A by default** if T5 shows Dewarp works at 1080p 240; the S0 card says so.
2. **Build B anyway**, because Wide gives a bigger view and gyro data. Profiles are fitted
   **offline** in `ml/` (Python + OpenCV) from the T9 checkerboard clips, then shipped as small
   JSON files (`contract/lens/`, so Android can use them too).
   [Gyroflow's lens profile database](https://github.com/gyroflow/lens_profiles) is **CC0** and
   has Osmo Action and GoPro profiles but **no Osmo Nano** (searched 2026-10-05). We can import
   its GoPro and Osmo Action profiles, and offer our Nano profile back (publishing needs the
   founder's yes).
3. **Undistort points, not frames.** Tapped pitch points, ball centres and pose joints go through
   the inverse model before any geometry. It's cheap, it's pure Swift in `CRCore`, and it leaves
   detection on the raw frames. Only the calibration overlay draws through the model, so its
   lines curve to match the picture.
4. **Self-check:** with the profile, the creases must come out straight and the taps must fit.
   If not, we say the profile doesn't match the mode (error table, §7).
5. **Validate** on the validation day (BALL_TRACKING D5) with the Nano next to the phone. The
   confidence cap for unvalidated length (`BallThresholds.unvalidatedLengthCap`) stays until then.

### 9a. Making the real Osmo Nano profile from T9 (not done: no numbers are invented)

The app ships `LensProfile.identity` and a slot, `osmoNanoWidePlaceholder`
(`dji.osmo-nano.1080p-16x9.wide`), with **zero distortion and status `unvalidated`**. Until it's
replaced, a clip marked Wide gets **no length** (`LENS_NOT_CORRECTED`). To fill it:
1. **Film T9** in exactly the mode to profile (1080p 16:9, Wide, EIS off, the same slow-motion
   setting): a printed A4 checkerboard (for example 9×6 inner corners, squares measured with a
   ruler) or one on a flat laptop screen, held still at 20+ positions covering **the corners and
   edges** of the frame, tilted up to about 45°, for about 60 s. Keep the clip out of git.
2. **Fit offline** with OpenCV (`ml/lens/` script to write): extract 1 frame in 15, detect corners
   (`findChessboardCorners` + `cornerSubPix`), then `calibrateCamera` with the Brown–Conrady model
   (k1, k2, p1, p2, k3). If the RMS reprojection error is above ~0.5 px, try
   `cv2.fisheye.calibrate` instead; a Kannala–Brandt variant of `LensProfile` would then be needed.
3. **Write the numbers** (fx, fy, cx, cy in pixels at 1920×1080, k1…p2, the RMS, the clip date and
   firmware) into the profile as a JSON in `contract/lens/` and in `LensProfile`, still
   `unvalidated`.
4. **Check:** creases come out straight when the taps are undistorted, and a held-out third of the
   frames reproject under 1 px.
5. **Validate** on the validation day (BALL_TRACKING D5) next to the phone; only then set
   `validated`, which lets lengths through. Publishing it to Gyroflow's database is F9.

Pose: Apple Vision runs on the distorted frame. The batter is usually near the centre, where
distortion is mild. Joint angles use undistorted joints. Accuracy near the edges is **untested**.

---

## 10. Architecture: `CameraSource`

One protocol for every way a clip can arrive, so the analysis flow never knows or cares which
camera made it. Pure models live in `CRCore` (a new `CRCamera` target, Foundation only, so
Android can mirror it). Apple-framework sources live in the app (`Features/CameraLink/`,
`Data/CameraLink*`). Dev to approve the target.

```swift
/// What a source can do. The UI shows only what's true.
struct CameraCapabilities: OptionSet { // control, livePreview, wirelessDownload, importOnly, timeSync, status
    let rawValue: Int
}

struct CameraDescriptor: Sendable, Equatable {
    var brand: CameraBrand          // .iPhone, .dji, .gopro, .insta360, .unknown
    var model: String               // "Osmo Nano", "HERO13 Black", "iPhone 13"
    var lensProfileID: String?      // "dji.osmo-nano.1080p-16x9.standard"
}

/// Everything the pipeline needs about one imported clip.
struct CapturedClip: Sendable {
    var url: URL                    // our copy, in the app container
    var metadata: VideoMetadata     // existing (file fps etc.)
    var captureRate: CaptureRate    // file fps × slow-motion factor (spike §13)
    var source: CameraDescriptor
    var lens: LensMode              // .pinholeLike, .profile(id), .unknown
    var recordedAt: Date?           // from the file name or metadata
    var clockOffset: TimeInterval?  // to the controlling phone, for two-camera sync
}

protocol CameraSource: AnyObject, Sendable {
    var descriptor: CameraDescriptor { get }
    var capabilities: CameraCapabilities { get }
    var state: AsyncStream<CameraSourceState> { get } // idle, connecting, ready, recording, transferring(Progress), failed(CameraLinkError)
    func connect() async throws
    func disconnect() async
    // Present only when the capability is set:
    func startRecording() async throws
    func stopRecording() async throws
    func previewFrames() -> AsyncStream<PreviewFrame>?
    func newClips(since: Date?) async throws -> [RemoteClip]
    func fetch(_ clip: RemoteClip, into folder: URL) -> AsyncThrowingStream<FetchEvent, Error> // progress, then the CapturedClip
}
```

| Implementation | Capabilities | Phase |
|---|---|---|
| `PhoneCameraSource` (wraps the existing `CaptureCoach` recorder) | control, preview | today → refactor in 1 |
| `ImportedFileSource` (Photos picker, Files picker, share target) | importOnly | 1 |
| `PhotosWatcher` (finds new camera clips for the import card) | importOnly | 1 |
| `OsmoNanoSource` = `ImportedFileSource` + Nano descriptor, capture-rate rules and lens profiles | importOnly | 1 |
| `RemoteIPhoneSource` (Network framework, our protocol, TLS) | control, preview, wirelessDownload, timeSync, status | 2 |
| `GoProSource` (Core Bluetooth + HTTP over Wi-Fi or USB) | control, preview, wirelessDownload, status | 3 |
| `OsmoActionBLESource` (DJI open BLE protocol) | control (start/stop), status | 4 |

**Pipeline after any source:** `CapturedClip` → **auto-cut** (behind the bowler:
`BallDeliveryScan`; side-on: pose segmentation) → optional "keep only deliveries" export
(`AVAssetExportSession` passthrough, no re-encode) → **calibration taps** (undistorted) →
**pose and ball engines** with `captureRate` applied to every timestamp → result.

**Contract (Dev):** an additive **1.3**: `capture.cameraModel`, `capture.captureFps`,
`capture.slowMotionFactor`, `capture.lensProfileId`, and a calibration flag that the points were
undistorted. Shared with Android ([ADR 0001](adr/0001-platform-strategy.md)). Camera Link
itself is **iOS-first**; Android follows on its own branch later (Android's USB and UVC support
is better than the iPhone's, which may make some routes easier there).

---

## 11. Fit with our analysis

- **240 fps:** Nano: 1080p only, in slow motion, probably conformed to 30 fps (§2.2). Second
  iPhone: 1080p 240 natively. GoPro HERO13: 2.7K or 1080p 240.
- **Decoding:** HEVC 1080p is hardware-decoded on every supported iPhone. Our reader already
  decodes only short windows at full size (ML.md §1b). Long Nano clips make the first pass
  (every 8th frame) longer; to measure on a phone.
- **Auto-cut:** `BallDeliveryScan` looks for the bowler's strides at the bottom of the picture
  from a phone 3–4 m behind the stumps at about 1.45 m. A Nano at 2–2.5 m sees the bowler
  smaller and higher in the frame. The thresholds need re-tuning on Nano clips (Vikram, with
  Ravi). Side-on clips use pose segmentation as today.
- **Keep only deliveries:** a 4-minute net clip with 7 balls, kept as 7 × 3 s = 21 s, is about
  8 % of the storage (calc); a 1-hour session with 120 balls keeps 6 minutes, 10 % (calc).
- **Honesty:** every result says which camera, lens mode and capture rate it used. Length from
  an unprofiled wide lens is "not measurable", never a guess.

---

## 12. Heat and sunlight (honest version)

- The Nano is rated to **45 °C**, and DJI's own advice for heat is lower resolution or frame
  rate. A small dark camera in Indian summer sun may hit its limit too (**T7**). We must **not**
  market it as "heat-proof".
- The real gain is that **the phone isn't recording**. The phone sits in the shade or a pocket as
  the importer and analyser. Analysis runs later, in the cool, with `ProcessInfo.thermalState`
  checked before heavy work (pause at `.serious`).
- Sunlight: the dock screen or our preview (phase 2+) replaces squinting at a phone on a tripod
  in glare.

---

## 13. Spike (done): camera file names and conformed slow motion

`camera-link/spikes/CameraFileNames/` is a standalone Swift package, not in the app target or
CRCore. It has 13 tests, all passing (`swift test`).
- `CameraFileName.parse`: GoPro `G<quality><chapter><id>.<ext>` exactly as the Open GoPro spec
  documents it (incl. `LRV`, `THM`, `GOPR####.JPG`); DJI `DJI_<yyyyMMddHHmmss>_<seq>_<suffix>.<ext>`
  (with `LRF` proxies) and the older `DJI_####`. The DJI pattern comes from public examples;
  **re-check with a real Nano file (T1)**.
- `CameraRecording.group`: puts GoPro chapters in order with their proxies, and pairs a DJI file
  with its proxy.
- `CaptureRate`: file fps × slow-motion factor and file time → real time. It only guesses when sure:
  a silent 30 fps DJI clip returns "unknown", and the app asks.

---

## 14. Phased plan

Effort is in **calendar weeks at today's pace** (at most 2 agents at once; founder reviews), as in ADR 0001.

| Phase | What | Who | Effort | Needs |
|---|---|---|---|---|
| **0. Facts** | Founder tests T1–T9 with the Nano; checkerboard clips | Founder (+ Rohan's checklist) | 1–2 days | Nano, net session |
| **1a. Nano import** | `CRCamera` models; `ImportedFileSource` (Files picker, chunked copy, free-space check); DJI/GoPro file recognition; `CaptureRate` through `VideoMetadata`, the quality checker and both engines; S0–S5 screens; camera remembered | Rohan, Tara | 2–3 | T1–T4 answers |
| **1b. Lens and auto-cut** | Nano lens profile (offline fit in `ml/`), point undistortion in `PitchCalibration` and the ball and pose paths, curved overlay; `BallDeliveryScan` tuned for a raised Nano; "keep only deliveries" export; S6 | Vikram (+ Ravi review) | 2–3 | T5, T9 clips |
| **1c. Import card** | `PhotosWatcher` + the S3 card; Photos permission copy (Maya) | Tara | 1 | Founder decision F4 |
| **1d. Pro packaging** | StoreKit 2, one Pro plan, paywall copy that states the promise; feature gates | Tara, Lena (copy) | 1–2 | **Paid Apple account (F3)** |
| **2. Second iPhone** | `RemoteIPhoneSource`: AccessorySetupKit sheet, Network framework link (TLS), preview (low-res H.264 over the link), remote record, clip transfer, clock sync; "Use this phone as a camera" mode | Rohan, Tara | 3–4 | Two iPhones on iOS 18+ |
| **2b. Two-camera sessions** | Behind-bowler + side-on in one session, synced by clock offset, refined by matching the release or bounce frame; pitch map + technique together | Vikram, Ravi | 2–3 | Phase 2 |
| **3. GoPro** | `GoProSource`: BLE pairing via ASK, settings push, Wi-Fi join, UDP MPEG-TS preview (a small TS demuxer into VideoToolbox, or a dependency: Dev decides), media list and download, GPMF later | Rohan, Vikram | 3–4 | A HERO11–13 (bought or rented), paid account (Hotspot), GoPro terms checked |
| **4. Osmo Action / 360 remote** | DJI BLE protocol: start/stop and status, then import as in phase 1 | Rohan | 1–2 | One of those cameras |

**First release worth charging for** = 1a + 1b + 1c (about 5–7 weeks). Phase 2 is the
"wow" release.

---

## 15. Ideas this unlocks (ranked)

Value 1–5 (5 = most useful); effort 1–5 (5 = hardest). The rank is our judgement of value for
effort, **after dependencies**: an idea that needs another one built first ranks below it.

| Rank | Idea | Feasibility | Value | Effort | Notes |
|---|---|---|---|---|---|
| 1 | **Import watcher card** (new Osmo/GoPro clips in Photos → one-tap import) | High: PhotoKit + file names (§13) | 4 | 2 | The phase 1 "seamless" moment; on app open, not in the background |
| 2 | **Auto-cut deliveries, keep only those** | High behind the bowler (the scan exists); medium side-on | 5 | 3 | Fixes the Nano's 48 GB of internal storage and the phone's storage |
| 3 | **"Nano on the net post" setup** (the raised ball camera, with a mount guide and lens profile) | High once T5/T9 are done | 4 | 2 | Halves the length error (calc); the cheapest way to get to 2–2.5 m |
| 4 | **Second iPhone as a remote camera, with the pairing sheet** | High: all our own code; Apple's ASK sample proves the sheet | 5 | 4 | The true AirPods-like experience soonest; no purchase |
| 5 | **Two-camera sessions** (behind the bowler + side-on, time-synced) | Medium: sync to ±1 frame needs frame matching | 5 | 4 | BALL_TRACKING §4.3: the only way to get line *and* technique *and* speed in one session. Needs #4 |
| 6 | **Live preview with the framing-check chips** | Second iPhone: high. GoPro: medium. Nano: **no** | 4 | 3 | Reuses `CaptureCoach`'s live checks on remote frames. Needs #4 |
| 7 | **Coach remote** (coach's phone starts and stops, tags balls, records voice notes) | Medium | 4 | 3 | Fits the coach tier (§16). Needs #4 |
| 8 | **Heat-aware sessions** (phone in the shade; thermal checks; "camera too hot" for GoPro and iPhone) | High for the phone side | 3 | 2 | Honest framing only (§12) |
| 9 | **Battery and storage dashboard** | GoPro and second iPhone: yes (status APIs). Nano: no | 3 | 2 | "Camera 41 %, 22 min of 240 fps left" |
| 10 | **Shared lens profiles** (import CC0 Gyroflow profiles; publish ours) | High | 3 | 2 | Opens every GoPro and Osmo Action file to accurate geometry |
| 11 | **Bowler's-eye replay for the batter** (the Nano's view in the batter's highlight reel) | High once clips are cut | 3 | 2 | Pairs with idea #21 in DECISIONS (own-clip highlight reel) |
| 12 | **Hands-free capture with Pre-Rec + voice** (Nano) | Unknown (T8) | 3 | 1 | Only copy and a setup card, if T8 works |
| 13 | **Multi-lane nets** (one Nano per lane, one phone imports all, tagged by lane) | Medium | 3 | 3 | For academies (P4) |
| 14 | **"Camera moved" check from gyro data** (Nano Wide + EIS off) | Medium: we'd need to parse DJI gyro metadata | 3 | 4 | Fixes the one-calibration-per-clip assumption |
| 15 | **Helmet-cam POV** | Low to medium | 2 | 4 | "Watching the ball" footage and head-movement data from the IMU. **Safety first**: nothing that changes a helmet's protection; Maya sets the rules. Research only |

**Top 5 to build:** (1) import watcher card, (2) auto-cut and keep only deliveries,
(3) Nano-on-the-net-post setup with a lens profile, (4) second iPhone with the pairing sheet,
(5) two-camera sessions.

---

## 16. Pricing and the promise

**The promise ([DECISIONS.md](DECISIONS.md) #13):** no ads, your own stats free forever; a paid
plan may only add things.

**Rule we propose:** *pay for convenience and new capabilities, never for accuracy or your own
data.*
- **Free, always:** importing any video by hand (Photos, Files), as today, including Nano and GoPro
  files; the capture-rate fix and lens correction (they make the numbers *right*, so they can't
  be paywalled); every analysis result and stat.
- **Pro adds:** the import card, batch import and auto-cut "keep only deliveries", second-iPhone
  remote with preview, two-camera sessions, GoPro control and preview (phase 3), battery and
  storage dashboard.
- **Coach (later):** coach remote, multi-lane nets, players free on the coach's plan (the OnForm
  model in MARKET.md §7).

| Option | Fit | Notes |
|---|---|---|
| **A. Camera Link inside one Crick Routes Pro plan** | **Recommended** | Matches MARKET.md option B and complaint C2 (no stacked payments). Price to test, unchanged from MARKET.md: **₹499/yr in India; about £/US$/A$4.99 a month or 39.99 a year** elsewhere. Camera Link becomes Pro's headline feature |
| B. Separate "Camera Link" add-on | Avoid | Stacking (C2) |
| C. Coach tier with multi-camera and coach remote | Later | Anchors: OnForm coach US$19.99–59.99/month, CricVision US$199–399/month, Matcha S$90/month (MARKET.md §7). A number is **not proposed** until coach interviews |
| D. One-time "Camera Link" unlock | Test only | Simple for price-sensitive users, but no recurring revenue and still a second purchase |

**Aria's view** (drafted by Rohan from MARKET.md and DECISIONS.md; Aria to confirm in review):
"Approve phase 1 as import-first. It serves P1 and P2, who already film nets and are annoyed that
videos are never looked at again. Keep one Pro plan; Camera Link is a reason to upgrade, not a
second bill. Don't charge until 1a–1c are done and the validation day has happened. Second
iPhone before GoPro: no purchase, and it's the demo that sells the idea."

**Kabir's view** (same caveat; Kabir to confirm):
"Evidence is thin and we should say so. TrackMan Cricket Pro (iOS, Dec 2025) connects **up to
5 external cameras**, but alongside a radar unit at pro prices
([mwm.ai listing](https://mwm.ai/apps/trackman-cricket-pro/6756610867)). NV Play supports
multi-camera recording in its video plan (its help page blocked us: **unverified** details).
FullTrack, Matcha and CricVision are single-phone. We found **no consumer cricket app that links
an action camera**, which is a gap, but we don't know how many club players own one. Add two
questions to the interview plan (MARKET.md, 'Next research step'): 'Do you own an action camera
or a spare phone you'd use at nets?' and willingness to pay at ₹499/yr with Camera Link included."

---

## 17. Risks

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Nano never gets a control API | High | Phase 1 stays import-only | Designed for it; the second iPhone and GoPro give the full experience |
| Slow-motion files conformed (8× timing error) | High (T1) | Wrong speeds and times | `CaptureRate`; ask when unsure; test before shipping |
| Mimo or share copies re-encoded | Medium (T3/T4) | Fewer measurable balls | Detect low bitrate; recommend the cable |
| Wide lens breaks calibration | Certain without a fix | Wrong lengths | Dewarp mode or profiles; self-check; confidence cap until validated |
| Photos access feels invasive | Medium | Trust (Maya) | Opt-in, limited access supported, only file names and dates read, card can be turned off |
| Heat stops the camera | Medium in summer (T7) | Lost clips | Honest copy; truncated-file detection |
| Paid Apple account needed (IAP, Hotspot) | Certain for selling | Blocks 1d and 3 | Founder decision F3 (already pending since 2026-10-02) |
| DJI firmware changes modes or names | Medium | Recognition breaks | Patterns in one place with tests; unknown files fall back to manual import |
| GoPro API terms unclear for commercial use | Low-medium | Phase 3 delay | Ask GoPro before shipping phase 3 |
| Trademark misuse (names, logos, product photos) | Low | Legal | Names only, to describe compatibility; our own illustrations |
| Disk on the founder's Mac and phone | Medium | Slow testing | Clips stay out of git; delete test copies |
| Helmet-cam safety | Low (research only) | Injury | No helmet mounting advice without Maya's rules |

---

## 18. Founder decisions

| # | Decision | Rohan's recommendation |
|---|---|---|
| F1 | Approve **phase 1 = Osmo Nano import-first** (no control), on the `camera-link` branch | Yes |
| F2 | Pricing rule: **convenience and new capabilities are Pro; accuracy and your own data are free**; Camera Link inside **one Pro plan** | Yes |
| F3 | **Paid Apple Developer Program (US$99/yr)**: needed for in-app purchase, the Hotspot capability (GoPro Wi-Fi) and TestFlight | Yes, before phase 1d |
| F4 | **Photos access** for the import card (opt-in; limited access supported) | Yes, opt-in |
| F5 | Run the **Nano tests T1–T9** (1 hour at home + 1 net session) | Yes, first |
| F6 | **Second iPhone before GoPro** (phase 2 before 3) | Yes, if you have two iPhones on iOS 18+ |
| F7 | **Buy or rent a GoPro HERO12/13** for phase 3 (costs money) | Later, after phase 2 |
| F8 | Camera brand names in the UI only to describe compatibility; **no logos or product photos** without permission | Yes |
| F9 | Publishing our Nano lens profile to Gyroflow's CC0 database | Optional; it's publishing, so your yes |
| F10 | Helmet-cam POV stays research-only until Maya sets safety rules | Yes |

---

## 19. Sources (accessed 2026-10-05)

**DJI Osmo Nano:** [DJI Osmo Nano FAQ](https://www.dji.com/nano/faq) ·
[Osmo Nano User Manual v1.2 (PDF)](https://terra-1-g.djicdn.com/6189933d30024fc1b331bffe4fe41837/osmo-nano/UM/20260626/Osmo_Nano_User_Manual_en.pdf) ·
[DJI downloads page](https://www.dji.com/downloads/products/nano) ·
[DJI Osmo series accessory compatibility list (PDF, 2025-11-24)](https://dl.djicdn.com/downloads/Osmo_Nano/20251124/DJI_Osmo_Series_Accessories_List_en.pdf) ·
[Newsshooter launch article](https://www.newsshooter.com/2025/09/23/dji-osmo-nano/) ·
[Cathay Photo spec sheet (retailer)](https://www.cathayphoto.com.sg/cameras/action-cameras/dji-osmo-nano-standard-combo-64gb) ·
[dji-sdk/Osmo-GPS-Controller-Demo (MIT)](https://github.com/dji-sdk/Osmo-GPS-Controller-Demo) ·
DJI forum answers on slow-motion file frame rate (search summaries only; pages didn't render: [thread 297035](https://forum.dji.com/thread-297035-1-1.html), [thread 209314](https://forum.dji.com/thread-209314-1-1.html)) ·
DJI file-name example: [Tenorshare on LRF files](https://4ddig.tenorshare.com/video-tips/what-is-lrf-file.html)

**GoPro:** [OpenGoPro repo](https://github.com/gopro/OpenGoPro) (HTTP spec `.openapi.json` v2.0 on `gh-pages`; Swift `EnableWiFiDemo`; SDK licences) ·
[Open GoPro FAQ](https://gopro.github.io/OpenGoPro/faq) · [GoPro developer page](https://gopro.com/en/us/info/open-gopro) ·
[HERO13 Black spec (retailer)](https://www.cathayphoto.com.sg/cameras/action-cameras/gopro-hero13-black)

**Others:** [Insta360 SDK FAQ](https://onlinemanual.insta360.com/developer/en-us/resource/sdk) ·
[Osmo Action 6 (Camera Jabber)](https://camerajabber.com/photography-news/dji-osmo-action-6-price-specification-and-release-date-announced) ·
[Garmin forum: Osmo Action 5 Pro over BLE](https://forums.garmin.com/developer/connect-iq/f/discussion/441821/garmin-connect-iq-widget-epix-pro-gen-2-controlling-dji-osmo-action-5-pro-over-ble) ·
[Gyroflow lens profiles (CC0)](https://github.com/gyroflow/lens_profiles) ·
[TrackMan Cricket Pro listing](https://mwm.ai/apps/trackman-cricket-pro/6756610867)

**Apple:** [AccessorySetupKit](https://developer.apple.com/documentation/accessorysetupkit) ·
[Discovering and configuring accessories](https://developer.apple.com/documentation/accessorysetupkit/discovering-and-configuring-accessories) ·
[Sample: setting up a Bluetooth accessory](https://developer.apple.com/documentation/accessorysetupkit/setting-up-and-authorizing-a-bluetooth-accessory) ·
[NEHotspotConfigurationManager](https://developer.apple.com/documentation/networkextension/nehotspotconfigurationmanager) ·
[Supported capabilities by membership](https://developer.apple.com/help/account/reference/supported-capabilities-ios) ·
[PHPhotoLibraryChangeObserver](https://developer.apple.com/documentation/photos/phphotolibrarychangeobserver) ·
[PHAssetResource.originalFilename](https://developer.apple.com/documentation/photos/phassetresource/originalfilename) ·
[fileImporter](https://developer.apple.com/documentation/swiftui/view/fileimporter(ispresented:allowedcontenttypes:allowsmultipleselection:oncompletion:)) ·
[BGContinuedProcessingTask](https://developer.apple.com/documentation/backgroundtasks/bgcontinuedprocessingtask) ·
[Multipeer Connectivity](https://developer.apple.com/documentation/multipeerconnectivity) ·
[NSLocalNetworkUsageDescription](https://developer.apple.com/documentation/bundleresources/information-property-list/nslocalnetworkusagedescription) ·
[Wi-Fi Aware](https://developer.apple.com/documentation/wifiaware) ·
[ProcessInfo.thermalState](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.property) ·
[Apple forums: no UVC on iPhone](https://developer.apple.com/forums/thread/775883)

---

## 20. Phase 1: what shipped (2026-10-06) and what's left

**Shipped (branch `camera-link-phase1`, PR against `camera-link`; all free in this build):**
- **`CRCamera`** (new Foundation-only target in CRCore): the spike's file-name parser and grouping,
  camera recognition from metadata then file name (Osmo Nano, Osmo Action, other DJI, GoPro,
  iPhone), `CaptureRate` and `CaptureRateResolver`, per-camera `SlowMotionMemory`, the
  `CameraSource` model (`phone`, `imported-file`, `osmo-nano-import`) and `CapturedClipInfo`,
  `LensProfile` (Brown–Conrady on points) and `LensModeClassifier`, `ImportCardPlanner`,
  `DeliveryCutPlanner`.
- **Slow-motion timing:** a silent 24–30 fps DJI file asks "Was this filmed in slow motion?"
  (8× / 4× / normal / not sure) unless the metadata gives the rate or the camera has a remembered
  answer. The answer is saved with the session (`SessionRecord.camera`) and in the result
  (`input.capture`). The on-device engine reads a conformed file through adapters that present it
  in real time (`SlowMotionBallFrameSource`, `SlowMotionPoseSource`), then puts every timing back
  in file seconds, so playback and the evidence reel still line up.
- **Lens:** Dewarp is the default advice; Wide (from metadata words or a DJI gyro track) or unknown
  is flagged on the check screen with a Field of view menu. A Wide clip gets no length
  (`LENS_NOT_CORRECTED`). The lens hook ships with identity and an unvalidated Nano Wide slot
  (§9a); it isn't wired into the tap/ball/pose geometry yet, since an empty profile would change
  nothing.
- **Import:** Analyse › Import from camera (Files with chunked copy-not-move, progress and a
  free-space check; Photos), recognition on every library pick, then the question, then the check
  (or the goal picker when coming from the card).
- **Import card** on Home, opt-in from Me › Settings › Cameras (the only Photos access request;
  limited access works; denied explains the manual route). Checked on app open and foreground.
- **Auto-cut:** the planner (1 s before release, 2 s after, 1.5 s after the bounce, real time,
  joined when close) and `DeliveryClipExporter` (passthrough clips, original untouched), both
  tested. **The "Keep only the deliveries" UI is not built**: replacing a session's video with
  cuts needs the evidence-reel timings remapped and a confirmed delete, a separate PR.
- **Contract 1.3:** `input.capture {source, cameraModel, recordedFps, fileFps, lensMode}` and
  warning `LENS_NOT_CORRECTED`; engines write 1.3.

**Left:** the "Keep only the deliveries" screen (S6) and delete-original confirmation; the S0
"Add your camera" card; fitting the real Nano lens profile (T9) and applying it to taps, ball
centres and pose joints (with Ravi); re-tuning `BallDeliveryScan` for a raised Nano; detecting
re-encoded or truncated copies; `BGContinuedProcessingTask` for long copies; batch import
("Analyse all"); a share-sheet target; confirming the DJI file pattern, silent slow motion and
any rate metadata on a real file (T1); Pro packaging (needs F3 and pricing).

**Founder tests to run first:** **T1** (does an 8× file say 30 fps, is it silent, what's the
name and metadata: decides whether the question appears at all), **T2** (cable to Files or
Photos: the main route), **T5** (is Standard/Dewarp available at 240), then **T9** (checkerboard
for the lens profile) and **T3** (Mimo copies vs originals, for the import card).
