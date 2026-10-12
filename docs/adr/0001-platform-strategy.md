# ADR 0001: Platform strategy (native vs cross-platform)

> **Current context — 2026-10-12:** Superseded for current implementation by the approved [Expo migration](../superpowers/specs/2026-10-12-expo-migration-design.md). This ADR records the earlier separate SwiftUI/Kotlin strategy. Current development uses one Expo app plus TypeScript core and required Swift/Kotlin native adapters; old long-lived branch instructions no longer apply.

| | |
|---|---|
| **Status** | Proposed. Waiting on the founder; then an owners' board vote (Aria, Dev, Maya) |
| **Date** | 2026-10-05 |
| **Author** | Dev (CTO), with Aria's product and market view taken from [MARKET.md](../MARKET.md) and her role |
| **Question** | "Should we rewrite in React Native (or similar) so we're on all phones and save money, or will we lose UI quality and features?" |
| **Recommendation** | **Keep the iPhone app as it is. Build a separate Android app in Kotlin, on the shared `contract/` and golden fixtures. Write its core as plain Kotlin so we could share it later (KMP-ready). Ship match scoring on Android first; video analysis comes later, phone by phone.** |

---

## For the founder: the short version

We should **not** rewrite the app in React Native, Flutter or a similar tool. We should keep the iPhone
app and **build a separate Android app** that reads the same rulebook (`contract/`) and passes the same
test matches.

The reason: the part of Crick Routes that makes it special is the camera and video analysis (slow-motion
recording, body tracking, ball tracking). Every "write once, run everywhere" tool hands exactly that
part back to separate iPhone and Android code anyway. A rewrite would throw away a working, tested
iPhone app so we could share the easy parts (screens and lists), while the hard parts still get built
twice. It wouldn't save much money either. Our real costs are small (Apple US$99 a year, Google
US$25 once, and cheaper test machines for Android), because AI agents do the coding. Our real limits
are time, testing on real phones and your review time.

The plan is to put **match scoring, teams and live following on Android first** (about 4–6 weeks of
build time, plus Google's 14-day test period). Body-movement analysis follows a few weeks later. The
slow-motion pitch map comes last, and only on Android phones that can really record at 240 frames a
second; many popular Indian phones under ₹20,000 probably can't. To start, you need to decide three
things: whether to buy one Android test phone, whether to create a Google Play account (US$25), and
whether to recruit 12 testers.

---

## 1. Context

### 1.1 The business goal
- **India first.** On StatCounter, Android had **92.44 %** of mobile OS share in India in July 2026 and iOS
  had **7.5 %** ([StatCounter, India mobile OS](https://gs.statcounter.com/os-market-share/mobile/india)).
  Lena's flag in [MARKET.md](../MARKET.md) (backlog item 24, "not checked") is now confirmed.
- Our competitor for players' time, CricHeroes, says it has 30M+ registered users ([MARKET.md](../MARKET.md), self-reported).
- **Aria's product view (from her role and MARKET.md; her vote is still to come).** Scoring and live
  following are the **growth loop**. A match has 22 players and their families, and in India 9 in 10 of
  them are on Android. Today a club team can't score a match together in Crick Routes if the scorers use
  Android, and parents abroad can only follow through the web page. The **differentiator** is the
  technique ↔ match link (MARKET.md gap: "nobody joins a net-session technique video to the match record").
  That makes Android scoring the urgent part, and Android video the important but harder part.
- The money in India is premium-skewed: Counterpoint says **22 %** of phones shipped in India in 2025
  cost ₹30,000 or more, and Apple had **28 %** of value
  ([GSMArena on Counterpoint, Feb 2026](https://m.gsmarena.com/counterpoint_1_in_5_smartphones_shipped_in_india_in_2025_were_premium_models-amp-71366.php)).
  So iPhone users matter for revenue. Mid-range Android users matter for reach.

### 1.2 What exists today (measured on `main` at `a27c695`, 2026-10-05)

The first commit was on **2026-09-29**, so this is about **one calendar week** of agent work in **209
commits**. The brief says "about 3 weeks of tested work", which is a fair guess at the person-effort.

| Part | Files | Lines (Swift) | Apple-specific? |
|---|---|---|---|
| `CRCore` sources: `CRScoring` 3,827 · `CREngines` 3,648 · `CRDomain` 2,370 · `CRContract` 555 | 51 | **10,400** | **No.** Foundation only, runs on Linux |
| `CRCore` Apple frame readers: `CRPoseVision` (Vision body pose) 127 · `CRBallVision` (AVAssetReader, 240 fps windows) 183 | 2 | 310 | Yes |
| `CRCore` tests | 38 | 7,134 | Mostly no |
| `CRDesign` (tokens, SwiftUI components) | 5 | 859 | Yes (SwiftUI) |
| App: `Data/` (stores, auth, Keychain, Firebase sync) | 26 | 4,752 | Partly |
| App: `Features/` (14 feature folders, Matches alone 5,177) and `App/`, `Engines/` | 111 | 21,041 | Yes (SwiftUI, AVFoundation, PhotoKit…) |
| App unit tests and UI tests | 42 | 6,579 | Yes |
| **Total** | | **51,125** | |

- **Tests:** 448 `@Test` cases in the packages, 293 in the app, and 23 XCUITest methods.
- **Shared, platform-neutral assets:** `contract/` (39 files): the analysis JSON schema, zone, pattern,
  metric and drill configs, 9 analysis fixtures, the match schema and golden matches, and the Python
  validator. The `firebase/` rules (with 63 emulator tests) and the live-follow web page (`firebase/hosting`)
  are also shared.
- **Apple frameworks in use:** SwiftUI, Swift Charts, AVFoundation/AVKit, Vision, Core Motion, PhotoKit,
  Keychain (`Security`), `ImageRenderer` share cards, PDF export, MessageUI, Contacts, plus the Firebase
  iOS SDK 12.19.2 and GoogleSignIn 10.0.0. Planned: ARKit/LiDAR calibration, Live Activities, widgets.
- `android/` is empty. Android Studio isn't installed, and the Mac has about 14 GB free.

**What this tells us:** about **28 %** of our non-test code (the pure-Swift core) is already free of
Apple code, and it's precisely specified by the contract and fixtures. The rest is UI, plus a thin but
critical layer of camera, video and ML code.

### 1.3 The hardest features, and what Android offers

| Feature | iOS today | Android equivalent | Facts and risk |
|---|---|---|---|
| **240 fps capture** | `AVCaptureDevice` formats. Apple lists 1080p at 240 fps on every iPhone our iOS 18 minimum supports ([BALL_TRACKING.md](../BALL_TRACKING.md) §5) | Camera2 constrained high-speed sessions, or **CameraX 1.5 high-speed video** (`Recorder.getHighSpeedVideoCapabilities`; experimental API, Oct 2025) | **Device-dependent.** CameraX can only offer high speed when the phone maker filled in the `CamcorderProfile` high-speed entries. Google names only Pixel phones and a few models as confirmed ([Android Developers Blog, Oct 2025](https://android-developers.googleblog.com/2025/10/high-speed-capture-and-slow-motion.html)). Phone makers' own camera apps can record slow motion that third-party apps can't reach ([Samsung developer forum](https://forum.developer.samsung.com/t/slow-motion-camera-240fps-how-to/12114)). Spot checks on GSMArena: **Pixel 9a** lists 1080p@240 fps; **Redmi Note 14 5G** lists 1080p@30 fps only; **Galaxy A56** lists no slow motion ([Pixel 9a](https://www.gsmarena.com/google_pixel_9a-13478.php), [Redmi Note 14 5G](https://www.gsmarena.com/xiaomi_redmi_note_14_5g-13385.php), [Galaxy A56](https://www.gsmarena.com/samsung_galaxy_a56-13603.php)). **How many mid-range Indian phones expose 240 fps to apps is unknown (unverified); we have to measure it** (see Phase 0). |
| **Decoding frames after recording** (D7) | `AVAssetReader` windows | `MediaCodec` / Media3 frame extraction | Works everywhere, but speed varies by chip. Indian shipments are 47 % MediaTek and 29 % Qualcomm (Counterpoint, above). |
| **Body pose** | Vision `VNDetectHumanBodyPoseRequest`, 19 joints | **MediaPipe Pose Landmarker**: Android, iOS, web and Python; 33 landmarks; lite, full and heavy models; IMAGE, VIDEO and LIVE_STREAM modes ([Google AI Edge docs](https://developers.google.com/edge/mediapipe/solutions/vision/pose_landmarker)) | Good fit: our engine (`CREngines/Pose*`) already takes keypoints, so the Android source needs a 33→19 mapping and a re-check of thresholds on the evaluation set. Vendor benchmarks show millisecond-level latency on flagship NPUs and GPUs ([Qualcomm AI Hub](https://aihub.qualcomm.com/jobs/jgzmedwzp)). **Mid-range latency is unverified.** It matters less because we process after recording. |
| **Trained models** (Kenji: shot classifier, ball detector) | Core ML (planned via Create ML) | LiteRT, the successor to TensorFlow Lite (2024) | **Train in PyTorch and export to both formats.** A Create ML Action Classifier only produces Core ML. This is a decision for every option, not just native. |
| **Calibration** | Tap-to-calibrate (done) + Core Motion gravity; ARKit/LiDAR planned for Pro phones | Tap-to-calibrate (port) + Android gravity sensor; ARCore Depth | ARCore Depth uses **depth from motion**: "valid depth data are only available after the user has started moving their device" ([ARCore Depth](https://developers.google.com/ar/develop/depth)). That fits badly with a still tripod, so **the tap flow is the Android path.** LiDAR has no general Android equivalent; a few phones have time-of-flight sensors. |
| **Platform extras** | Widgets, Live Activities, App Clips (planned) | Glance widgets, ongoing notifications | **Native-only in every option.** No cross-platform UI tool draws WidgetKit, ActivityKit or App Clips; they're always written in SwiftUI. |

---

## 2. Decision drivers (in priority order)

1. **Time to Android users in India**, scoring first.
2. **Don't degrade the differentiator:** the 240 fps capture, pose and ball-tracking pipeline, and its honesty rules.
3. **Keep what's tested.** 51k lines and about 760 tests that agents and the founder have verified,
   including on-device golden tests on the founder's own clip.
4. **What agents build and test reliably**, with the fewest languages and bridges per feature.
5. **Ongoing cost:** two UIs vs one; CI minutes (macOS minutes count 10×, Linux 1× on GitHub Free,
   per [TESTING.md › CI cost](../TESTING.md#ci-cost)); disk on the Mac.
6. **Platform feel and accessibility** (Dynamic Type/VoiceOver; font scaling/TalkBack; Liquid Glass on iOS 26).

---

## 3. Options

### Option 1: Stay native. SwiftUI on iOS; Kotlin and Jetpack Compose on Android; shared `contract/` and fixtures
This is the plan of record ([PLAN.md](../PLAN.md) §10).
- **Hard features:** first-class access on both platforms: Camera2/CameraX, MediaCodec, MediaPipe/LiteRT and ARCore on
  Android, with nothing between our code and the camera. iOS is unchanged.
- **UI:** Material 3 on Android and SwiftUI on iOS. TalkBack, font scaling and Glance come from the platform.
- **Shared:** the contract, JSON configs (patterns, metrics, drills, zones), golden matches and analysis
  fixtures, Firestore rules and the live-follow web page. **Logic is ported, not shared:** the scoring
  engine and domain rules get a Kotlin implementation that must pass the same fixtures.
- **Cost:** Android is built once (estimates in §5). After that, every UI feature is built twice. Logic stays cheap
  to keep in step because the fixtures say exactly what the right answer is.
- **Risk:** parity drift between the two implementations. Mitigation: the fixtures run in both CIs,
  rules live in data (`contract/config`), and a contract change needs both platforms green.

### Option 2: Kotlin Multiplatform (KMP), with the core in Kotlin and native UIs
- **2a. Port `CRCore` to Kotlin and use it on both platforms.** iOS would swap 10,400 tested Swift lines for a
  Kotlin/Native framework. Swift Export (calling Kotlin as idiomatic Swift) was still "experimental" in
  JetBrains' Aug 2025 roadmap, with a stable release *targeted* for 2026, and build speed was named "a
  common Kotlin/Native concern" ([JetBrains KMP roadmap, Aug 2025](https://blog.jetbrains.com/kotlin/2025/08/kmp-roadmap-aug-2025/)).
  A July 2026 post describes Swift Export as reaching **alpha** ([youngju.dev, Jul 2026](https://www.youngju.dev/blog/2026-07-16-kotlin-swift-export-alpha.en), secondary source).
  Until it's stable, Swift sees Kotlin through an Objective-C header: sealed classes and enums with
  payloads, `suspend` and `Flow` cross the boundary awkwardly. **Net effect today:** iOS loses
  native Swift types and gains a second toolchain in the Xcode build, and Android gets nothing extra
  compared with Option 1. The pixel loops in the ball tracker under Kotlin/Native on iOS haven't been
  benchmarked (unverified).
- **2b. Write the Android core in pure Kotlin, KMP-ready, and keep Swift on iOS.** In practice this is
  Option 1 with a cheap hedge: no Android imports in `:core`, so it could later become a KMP module if
  we ever want one core. **This is what we recommend for the Android core.**

### Option 3: Compose Multiplatform (shared Kotlin UI on both platforms)
- Stable on iOS since **1.8.0 (May 2025)**, "production-ready" by JetBrains' account
  ([JetBrains, May 2025](https://blog.jetbrains.com/kotlin/2025/05/compose-multiplatform-1-8-0-released-compose-multiplatform-for-ios-is-stable-and-production-ready/)).
  It draws its own UI rather than using SwiftUI or UIKit controls. JetBrains was still rebuilding iOS
  text input for "a more native appearance and behavior" in Aug 2025 (roadmap above).
- **For us:** rewrite all 21k lines of SwiftUI features plus the app tests in Kotlin; lose SwiftUI
  idioms (Liquid Glass `glassEffect`, native sheets and navigation feel, Swift Charts); the
  widgets, Live Activities and App Clips stay in SwiftUI anyway. Camera, Vision, AVFoundation and ARKit become
  `expect`/`actual` native code per platform. How well VoiceOver and XCUITest drive a canvas-drawn UI
  needs a spike (unverified).

### Option 4: Flutter (Dart)
- Mature. Impeller is the only renderer on iOS from Flutter 3.29
  ([summary](https://ecorpit.com/impeller-mandatory-flutter-android-ios-2026/), secondary source).
  Flutter's own docs note that while an iOS platform view (for example a native camera preview) is on screen, the refresh rate
  is capped at 80 fps ([Flutter docs, iOS platform views](https://docs.flutter.cn/platform-integration/ios/platform-views)).
- **For us:** a full rewrite of UI *and* logic into Dart. Per-pixel 240 fps frame work isn't
  realistic in Dart, so the vision engine stays in Swift on iOS and gets a native Android version anyway
  (or moves to C++ over FFI, which is a third language). Firebase works through the FlutterFire plugins (not
  re-verified for this ADR).

### Option 5: React Native / Expo (TypeScript)
- The New Architecture (Fabric, TurboModules, Hermes) is mainstream in 2026, and Nitro Modules are spreading
  ([Callstack, 2026](https://www.callstack.com/events/react-and-react-native-the-year-kick-off)).
  **VisionCamera V5** was rewritten on Nitro, with typed native frame-processor plugins
  ([Margelo, VisionCamera V5](https://margelo.com/blog/whats-new-in-visioncamera-v5)).
- **For us:** we process *after* recording (D7), so live frame processors don't help. Decoding
  240 fps windows, the ball detector's difference images and Vision/MediaPipe pose all have to be **native
  modules on each platform** (Swift + Kotlin) or shared C++ via JSI. A feature like the pitch map
  would then touch TypeScript, Swift, Kotlin and generated bridge code, which is the hardest
  combination for agents to write *and* test. The iOS UI would be rebuilt with React Native components, so it
  wouldn't feel native out of the box. Firebase works through React Native Firebase (community
  maintained, not re-verified).

### Option 6: Skip ("write Swift, get Android") and Swift on Android
- **Skip** is free and open source since 2025. *Skip Lite* turns Swift into Kotlin; *Skip Fuse* compiles
  Swift natively for Android, and SwiftUI maps to Jetpack Compose ([Skip, "Skip 2026"](https://skip.dev/blog/skip-2026/), Dec 2025).
  Its 2026 post lists integrations (Firebase, SQLite, Bluetooth…) but **no AVFoundation, Vision,
  camera or Core ML equivalents**. Our capture, decode and pose code would be hand-written Kotlin inside
  `#if SKIP` blocks, and Swift Charts, PhotosUI, `ImageRenderer`, MessageUI and Contacts all need
  checking. Skip estimates the Swift runtime plus Foundation at **about 60 MB** of app size today
  ([Skip on Swift 6.3, Mar 2026](https://skip.dev/blog/swift-63-android-support/)). That's a real cost
  on budget Indian phones and data plans; how much Play's per-ABI splits reduce it is unverified. It's a
  small ecosystem, and agents have seen less of it.
- **The Swift SDK for Android became official in Swift 6.3** (March 2026), with swift-java for calling it
  from Kotlin ([swift.org, Swift 6.3 released](https://www.swift.org/blog/swift-6.3-released/)).
  That opens a narrow but interesting **variant (6b)**: compile only the pure `CRCore` (10.4k lines,
  Foundation-only, already runs on Linux) for Android, and call it from a Kotlin/Compose app with
  **JSON across the boundary**. The contract is JSON already. Gain: one implementation of the
  scoring engine and the vision maths. Cost: the ~60 MB runtime, a young toolchain (debugging and build
  times are flagged as "will get better"), and JNI on every call.

### Not considered
PWAs and web apps, except the live-follow page we already have.

---

## 4. Comparison

Ratings are Dev's judgment from the evidence above: ●●● strong · ●● acceptable · ● weak.

| | 1. Native ×2 + contract | 2a. KMP core on both | 2b. Kotlin core, KMP-ready (Android only) | 3. Compose MP | 4. Flutter | 5. React Native | 6. Skip | 6b. Swift core on Android, Compose UI |
|---|---|---|---|---|---|---|---|---|
| 240 fps capture, decoding, pose, ball tracking | ●●● direct | ●●● (UI native) | ●●● | ●● via `expect/actual` | ● native plugins + FFI | ● native modules + JSI | ● hand-written Kotlin | ●●● |
| Keeps today's tested iOS app | ●●● untouched | ● core replaced | ●●● | ● UI rewritten | ● everything rewritten | ● everything rewritten | ●● restructured | ●●● |
| UI quality and platform feel | ●●● | ●●● | ●●● | ●● (iOS non-native) | ●● | ●● | ●● (Android via mapping) | ●●● |
| Accessibility (VoiceOver/TalkBack, text size) | ●●● | ●●● | ●●● | ●● (spike needed) | ●● | ●● | ●● | ●●● |
| Widgets / Live Activities / App Clips | native | native | native | native anyway | native anyway | native anyway | native anyway | native |
| Code shared between platforms | contract, configs, fixtures, rules, web | + core logic | contract… (+ core later) | + UI + logic | + UI + logic | + UI + logic | + most code | + core logic |
| Work for *every future screen* | ×2 | ×2 | ×2 | ~×1 | ~×1 | ~×1 | ~×1 | ×2 |
| Languages per video feature | 1 per platform | 2 on iOS | 1 per platform | 2 | 3 | 3–4 | 2 + bridges | 2 on Android |
| Agent reliability (write and test) | ●●● | ●● | ●●● | ●● | ●● | ●● (great at TS, weak at the bridges) | ● (niche) | ●● |
| App size | baseline | + Kotlin/Native framework on iOS (unverified) | baseline | + runtime | + engine | + JS runtime | ~60 MB runtime | ~60 MB runtime |
| Time to Android scoring | ~4–6 wk | ~6–9 wk | ~4–6 wk | ~6–10 wk | ~6–10 wk | ~6–10 wk | ? (spike) | ~5–7 wk |
| Maturity risk | low | medium (Swift Export) | low | medium | low | low | high | medium |

---

## 5. Cost

### 5.1 Effort (calendar weeks at today's pace: 2 agents at a time, founder reviewing)
These are **estimates**, calibrated on one data point: the iOS app reached its current state in about
one calendar week of greenfield agent work. A port has a finished spec but also more device testing,
so treat every range as **±50 %**. Typing isn't the bottleneck. On-device verification, CI minutes,
usage limits and founder review are.

| Path | To Android scoring + teams + live follow | To Android video (pose) | To Android pitch map (supported phones) | iOS during the work |
|---|---|---|---|---|
| **1 / 2b. Native Android on the contract** | 4–6 wk | +2–3 wk | +3–5 wk (after the device survey) | Keeps shipping |
| 2a. KMP core on both | 6–9 wk (iOS core swap + re-verification first) | +2–3 wk | +3–5 wk | Core re-verified; risk of regressions |
| 3–5. Compose MP / Flutter / React Native rewrite | 6–10 wk to rebuild both apps to today's level | +2–3 wk (native modules anyway) | +3–5 wk (native modules anyway) | **Frozen or regressing** for 6–10 wk |
| 6. Skip | unknown until a 1-week spike; high variance | — | — | Restructured |
| 6b. Swift core on Android | 5–7 wk (toolchain + JNI setup first) | +2 wk | +3–4 wk (maths shared) | Keeps shipping |

**Why cross-platform doesn't get Android users sooner:** for Android alone, someone still has to port the
scoring engine (to Kotlin, Dart or TypeScript) and build the Android screens once. Cross-platform also
redoes the iOS screens. It only saves effort on *future* screens, never on the camera and ML work.

### 5.2 Money

| Item | Native ×2 | Cross-platform | Source |
|---|---|---|---|
| Apple Developer Program | US$99/yr (needed for TestFlight/App Store either way) | same | brief; Apple's program page (not re-checked today) |
| Google Play Console | **US$25 once**, no yearly fee | same | [Google Play Console help](https://support.google.com/googleplay/android-developer/answer/6112435) |
| Play's rule for new **personal** accounts | **12 testers opted in for 14 days in a row** before production access | same | [Google Play Console help: testing requirements](https://support.google.com/googleplay/android-developer/answer/14151465) |
| CI | Android builds and JVM tests on **Linux** (1× minutes vs 10× for macOS), so very cheap; the iOS cost is unchanged | One project, but both platforms still build (macOS for iOS) | [TESTING.md › CI cost](../TESTING.md#ci-cost) |
| Test hardware | One Android phone that exposes 240 fps to apps (for example the Pixel 9a lists 1080p@240; ₹49,968 for 256 GB on GSMArena). A budget phone is optional for the low-end path | same | GSMArena (above) |
| Developer salaries | **None:** agents write the code | None | — |

Cross-platform tools save money by **not paying for two teams of human developers**. We don't pay for
that, so most of the saving doesn't apply to us. Our real costs are agent usage, CI minutes, device
testing and founder time, and a rewrite spends all four.

### 5.3 Ongoing maintenance
- With two native UIs, each new screen is built twice. This is softened because the **spec is shared**:
  contract fields, JSON rulebooks, golden fixtures and copy. We can also generate design tokens for both
  platforms from one JSON file.
- The engine logic (scoring, patterns, metrics) is kept in step by fixtures, not by hand. Any contract
  change needs both CIs green.
- Expect a feature to cost noticeably **less than 2×** a single-platform build, but more than 1×
  (Dev's estimate; we'll measure it in Phase 2 and revisit this ADR).

### 5.4 Risk register

| Risk | Native ×2 | Rewrite options |
|---|---|---|
| Throwing away tested work (51k lines, ~760 tests, on-device golden tests) | None | High: rebuilt and re-verified |
| Regressions in crash-safe scoring (journal, atomic writes, fuzz tests) | iOS untouched; Android ported against the same fixtures and fuzz specs | Rewritten on both platforms at once |
| 240 fps on Android | Same everywhere: **depends on the phone, not the framework** | Same |
| Firebase SDKs | First-party iOS and Android SDKs | Wrappers (FlutterFire, RN Firebase, GitLive for KMP), not re-verified |
| Disk on the Mac (about 14 GB free) | Android SDK and Gradle caches add several GB (estimate). Mitigation: build in Linux CI and test on a real phone over USB, with no local emulator | Same, plus JS or Dart toolchains |
| Two implementations drift | Medium: fixtures in both CIs | Low for logic |

---

## 6. Decision

**Option 1 with 2b: stay native.** Keep the SwiftUI iPhone app unchanged. Build a **Kotlin + Jetpack
Compose Android app** on the shared `contract/`, with its core (`:core:contract`, `:core:scoring`,
`:core:domain`, `:core:engine`) written in **pure Kotlin with no Android imports**. That keeps it testable on
the JVM in Linux CI and KMP-ready if we ever want one core. Ship it in the order **scoring → video
pose → pitch map**, with a measured device survey before any promise about Android slow motion.

Also, for every option: **Kenji trains future models in PyTorch and exports both Core ML and LiteRT**
rather than using Create ML only.

### 6.1 What we keep
Everything on iOS. Plus, as the Android spec: `contract/` (schemas, configs, fixtures, golden matches,
validator), `firebase/` rules and tests, the live-follow web page, [DESIGN.md](../DESIGN.md),
[SCORING.md](../SCORING.md), [ML.md](../ML.md), [BALL_TRACKING.md](../BALL_TRACKING.md) and the honesty rules.

### 6.2 Phased plan

| Phase | What gets built | Owner (suggested) | Effort | Exit check |
|---|---|---|---|---|
| **0. Groundwork** (in parallel) | Gradle project in `android/` (modules per [PLAN.md](../PLAN.md) §10); an Ubuntu CI job (build, JVM tests, contract fixtures); design tokens from one JSON; **device survey app**: a tiny debug build that reports `getHighSpeedVideoCapabilities`, Camera2 high-speed sizes, the chip and MediaPipe pose speed, run on the founder's and friends' phones | Dev, Quinn, Mei | ~1 wk | CI green on Linux; survey results for 5–10 real Indian phones in `docs/` |
| **1. Scoring core** | Kotlin port of `CRContract` + `CRScoring` + the scoring parts of `CRDomain`; every golden match and the edit/undo fuzz spec pass | Omar | 1–2 wk | Same fixture outputs as Swift, byte for byte where the contract says so |
| **2. Android scoring app (first release)** | Matches (scoring pad, scorecards, edit any ball, never lose a match), Teams and stats, Google sign-in (Credential Manager), Firestore sync, live following, share cards and PDF export | Priya, Zara, Leo, Mei, Ivy (TalkBack/font scale) | 2–3 wk | Closed test on Play with 12 testers for 14 days (start recruiting in Phase 1), then India production |
| **3. Video + pose** | Import and record (30/60 fps), Media3 playback, MediaPipe Pose Landmarker as the keypoint source, port of `CREngines/Pose*`, analysis screens, Review Deck | Ravi, Nia | 2–3 wk | Same results as iOS on shared keypoint fixtures; evaluation-set numbers per platform in ML.md |
| **4. Pitch map (supported phones)** | 120/240 fps capture where the survey says it works, tap-to-calibrate, port of the ball tracker; a clear "your phone can't record slow motion for the pitch map" path otherwise | Ravi, Kenji, Theo | 3–5 wk | Founder-clip golden test passes on Android; Maya signs off the wording for unsupported phones |
| **Later** | Widgets (Glance), ongoing match notification, coach links: each built per platform from one spec | Theo | per feature | — |

**About 9–14 weeks** to near-parity, with **Indian users scoring on Android in about 6–8 weeks**
(4–6 weeks of build plus Play's 14-day closed test, which overlaps the end of the build).

### 6.3 Decision points
1. **After Phase 0 (device survey):** if fewer than about half of the surveyed mid-range phones
   (₹10–30k) expose 120 fps or more to apps, Android's video offer at launch is **pose analysis only**
   (that works at 30 fps), and the pitch map is labelled "on supported phones". Aria and Maya decide the
   wording. The framework choice doesn't change.
2. **Before Phase 3 (optional spike, 3 days):** try variant **6b**, `CREngines` compiled with the Swift 6.3
   Android SDK and called with JSON from Kotlin. Adopt it for the **vision engine only** if
   (a) it adds under ~25 MB to the per-device download, (b) a 240 fps window processes no slower than the
   Kotlin port, and (c) it builds in Linux CI. Otherwise port to Kotlin.
3. **After Phase 2:** measure what parity costs (the share of work spent "doing it again for Android").
   If it's routinely over ~70 % of the original effort, or the two scoring implementations have drifted
   more than once, revisit **KMP for the shared core** (2a), by then with Swift Export hopefully stable.

### 6.4 What would make us change our mind
- **Drop iOS** (if India-only economics say so): stay native Kotlin; nothing else changes.
- **Swift Export goes stable and Kotlin/Native builds stay fast** → move the logic core to KMP on both
  platforms (one scoring engine), still with native UIs.
- **The app becomes mostly forms and lists** (for example a league-admin product) with little camera
  work → a shared UI (Compose MP) becomes worth it for those screens.
- **We hire human developers** who are strong in one cross-platform stack → re-run this ADR, because then salaries dominate.
- **The Swift-on-Android runtime shrinks to a few MB** → 6b becomes the default for the whole core.

---

## 7. Consequences
- **Positive:** the iPhone app keeps shipping with no regression risk. Android gets first-class camera and ML
  access, and Android CI is cheap (Linux). The contract keeps doing the job it was designed for.
  Agents work in one language per platform.
- **Negative:** every new screen is built twice. Two scoring implementations must stay identical. The team needs
  Android skills (Kotlin/Compose agents) and an Android device in the loop.
- **Neutral:** the 240 fps limits on Android are hardware and phone-maker limits that **every** option inherits.

## 8. What the founder needs to decide
1. **Approve the direction** (native Android on the contract; no rewrite), so the owners' board can vote and
   record it in [DECISIONS.md](../DECISIONS.md).
2. **Buy one Android test phone** that exposes 240 fps to apps (a Pixel a-series is the safe choice; about ₹50k
   for the Pixel 9a as listed). Optionally add a budget phone. *(Costs money: founder's yes needed.)*
3. **Create a Google Play Console account** (US$25 once; personal or organisation). A personal account needs **12
   testers for 14 days** before going public, so start finding testers early. *(Costs money; account creation is yours to do.)*
4. **Android Studio on the Mac or not:** recommended *not* (disk). Build in Linux CI and install on the
   phone over USB.
5. **Priority:** confirm "Android scoring first, video later" (Aria's call, founder's yes).

## 9. Sources
1. [StatCounter: mobile OS market share, India](https://gs.statcounter.com/os-market-share/mobile/india) (July 2026: Android 92.44 %, iOS 7.5 %)
2. [GSMArena on Counterpoint: India 2025 shipments](https://m.gsmarena.com/counterpoint_1_in_5_smartphones_shipped_in_india_in_2025_were_premium_models-amp-71366.php) (Feb 2026)
3. [Android Developers Blog: high-speed capture and slow motion with CameraX 1.5](https://android-developers.googleblog.com/2025/10/high-speed-capture-and-slow-motion.html) (Oct 2025)
4. [Samsung developer forum: 240 fps slow motion from third-party apps](https://forum.developer.samsung.com/t/slow-motion-camera-240fps-how-to/12114)
5. GSMArena spec pages: [Pixel 9a](https://www.gsmarena.com/google_pixel_9a-13478.php), [Redmi Note 14 5G](https://www.gsmarena.com/xiaomi_redmi_note_14_5g-13385.php), [Galaxy A56](https://www.gsmarena.com/samsung_galaxy_a56-13603.php)
6. [Google AI Edge: MediaPipe Pose Landmarker](https://developers.google.com/edge/mediapipe/solutions/vision/pose_landmarker); [Qualcomm AI Hub profile (vendor benchmark)](https://aihub.qualcomm.com/jobs/jgzmedwzp)
7. [ARCore Depth API](https://developers.google.com/ar/develop/depth)
8. [JetBrains: Compose Multiplatform 1.8.0, iOS stable](https://blog.jetbrains.com/kotlin/2025/05/compose-multiplatform-1-8-0-released-compose-multiplatform-for-ios-is-stable-and-production-ready/) (May 2025); [JetBrains KMP roadmap](https://blog.jetbrains.com/kotlin/2025/08/kmp-roadmap-aug-2025/) (Aug 2025); [Swift Export alpha (secondary)](https://www.youngju.dev/blog/2026-07-16-kotlin-swift-export-alpha.en) (Jul 2026)
9. [swift.org: Swift 6.3 released (official Android SDK)](https://www.swift.org/blog/swift-6.3-released/) (Mar 2026); [Skip: Swift 6.3 Android support](https://skip.dev/blog/swift-63-android-support/); [Skip 2026](https://skip.dev/blog/skip-2026/)
10. [Margelo: VisionCamera V5](https://margelo.com/blog/whats-new-in-visioncamera-v5); [Callstack: React Native in 2026](https://www.callstack.com/events/react-and-react-native-the-year-kick-off)
11. [Flutter docs: iOS platform views](https://docs.flutter.cn/platform-integration/ios/platform-views); [Impeller in 2026 (secondary)](https://ecorpit.com/impeller-mandatory-flutter-android-ios-2026/)
12. [Google Play Console help: registration](https://support.google.com/googleplay/android-developer/answer/6112435) and [testing requirements for new personal accounts](https://support.google.com/googleplay/android-developer/answer/14151465)

**Unverified and flagged in the text:** how common app-accessible 240 fps is on Indian mid-range
phones; MediaPipe latency on mid-range chips; Kotlin/Native pixel-loop speed on iOS; app-size overheads
other than Skip's own ~60 MB figure; Firebase wrapper maturity per cross-platform stack; VoiceOver and
XCUITest on Compose MP. Every effort figure is Dev's estimate (±50 %).
