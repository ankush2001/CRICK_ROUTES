# CRICK ROUTES — Product & Architecture Plan (Phase 0/1 draft)

> **Current context — 2026-10-12:** Historical native-client plan and decision record. The 2026-10-12 Expo migration supersedes separate-client development and old branch/toolchain instructions. Use [HANDOFF.md](HANDOFF.md), [mobile setup](../mobile/README.md) and [parity](migration/parity.md) for current architecture, commands and gaps; original decisions below retain their dates.

> Status: **planning v0.3 — Phase 0 complete** — no code yet. Decisions marked **[Q]** are waiting on product answers.

## Decisions log
| Date | Decision |
|---|---|
| 2026-09-29 | Footage: support **all four** — tripod nets, handheld phone, 120/240 fps slo-mo, match/broadcast clips. → Each video gets a **Capture Profile** (`TRIPOD_NETS`, `HANDHELD`, `HIGH_FPS`, `BROADCAST`) detected from metadata + user answer; the data-availability matrix gates metrics per profile. Broadcast clips: pose/shot only, no pitch map unless calibrated. |
| 2026-09-29 | Git: **monorepo folders** on `main` (`contract/`, `docs/`, `ios/`, `android/`) + short-lived feature branches. |
| 2026-09-29 | Build order: **iOS vertical slice first**, Android follows the proven spec. |
| 2026-09-29 | Min OS: **iOS 18** (Liquid Glass gated to iOS 26+), **Android minSdk 26**. |
| 2026-09-29 | Outcomes/runs: **user labels via Review Deck** (`source: USER_LABELED`). Outcome-dependent metrics show "label N balls to unlock" when unlabelled. |
| 2026-09-29 | Bowler info per session: **type (pace/spin/machine), arm + angle (over/around), speed (manual/machine), named bowlers** → new `Bowler` model; per-bowler patterns across sessions; zone config chosen by bowler type. |
| 2026-09-29 | V1 audience: **club / academy batter** — coaching tone: clear, encouraging, cricket vocabulary, no jargon-heavy biomechanics. |
| 2026-09-29 | Auth: **Sign in with Apple (iOS) / Google (Android, via Credential Manager)**, behind a replaceable `AuthService`. Needs Apple Developer + Google Cloud OAuth setup; a `MockAuthService` stays for simulator/tests/previews. No backend in V1 → identity token verified server-side later; V1 stores the user locally (Keychain / DataStore + encrypted prefs). |
| 2026-09-29 | Identity: **Crick Routes**, **floodlit-dark** visual direction (§13). |
| 2026-09-29 | Zones: **use default thresholds** (§7), separate pace/spin configs, versioned `ZoneConfig`. |
| 2026-09-29 | Toolchain: user installing **Xcode**; Android Studio later. Phase 1 (contract + pure-Swift domain + tests) proceeds with Command Line Tools meanwhile. |
| 2026-09-29 | Mock engines on both platforms **replay the shared fixtures** (with simulated progress) rather than each owning a generator → guaranteed identical demo data. |
| 2026-09-29 | Video phase: quality gate before upload (≥20 s, ≤90 min, ≥24 fps; <100 fps warns pitch map is approximate). Mock engine fits fixture balls to the real clip (≥12 s per ball, <12 balls → `INSUFFICIENT_DATA`) and uses the user's bowlers; user footage always shows the "simulated, doesn't describe your batting" notice. Videos live in Application Support (excluded from iCloud backup). Camera records video only (no mic permission). |
| 2026-09-29 | Pattern rules live in `contract/config/patterns.v1.json` (data, not code) so iOS/Android share one rulebook. Rules require min samples, a confidence floor, and (where relevant) lift over a baseline; missing data yields "not measurable" with the missing inputs named. |
> Working name: *Crick Routes* (from the project folder). Replaceable.

---

## 1. Product understanding

A batting-analysis app for an individual batter (later: coach/team). The batter records or uploads a net/match video; the system splits it into deliveries, works out where each ball pitched and what the batter did, and turns that into **evidence-backed** coaching: patterns, cautious weakness candidates, drills, and progress over time.

The one principle that governs everything:

**VIDEO-FIRST, ANALYTICS-ENGINE-INDEPENDENT** — both apps consume one versioned `AnalysisResult` contract. Mock, on-device CV, and cloud CV are interchangeable producers of that contract.

What makes it *valuable* (and what I'd build the identity around): **every claim is traceable to the balls that produced it.** Tap any insight → see the exact deliveries, on the pitch map, as a video playlist. That is the product's differentiator and it is what keeps the AI honest.

---

## 2. Improvements / new ideas on top of the brief

These are my proposed additions. Each is small in V1 but shapes the architecture now.

| # | Idea | Why it matters | V1 scope |
|---|------|----------------|----------|
| 1 | **Evidence Reel** — every metric, pattern and recommendation carries `evidenceDeliveryIds`. Tapping it filters the pitch map and plays those balls back-to-back. | Turns "trust me" analytics into "see for yourself". Core differentiator. | ✅ Build |
| 2 | **Capture Coach** — guided recording: pick camera position (side-on / behind bowler / behind batter), on-screen framing guides, fps/resolution check, stability warning. | The #1 cause of bad CV is bad footage. Controlling capture is cheaper than smarter models. | ✅ Guides + metadata checks. No live CV. |
| 3 | **Tap-to-calibrate** — user taps 4 reference points (both sets of stumps / crease ends) on a paused frame → homography stored with the video. | Real pitch coordinates without needing stump detection on day one. The future CV engine can reuse or replace it. | ✅ Store calibration; mock engine ignores it. |
| 4 | **Review Deck** — after analysis, swipe through low-confidence deliveries: confirm/correct outcome, shot type, "not a delivery". | Human-in-the-loop raises confidence *and* creates labelled training data for the real CV engine. | ✅ Build (simple) |
| 5 | **Contract-first shared schema** — JSON Schema + golden fixture files in `contract/` on `main`. Both apps decode the same fixtures in unit tests. | Guarantees iOS/Android parity and makes engine replacement testable. | ✅ Build |
| 6 | **Data-availability matrix** — each metric declares what inputs it requires (fps, camera angle, calibration, labels). Missing input → metric shows "Not measurable from this video" + what would unlock it. | Enforces "never claim a metric we can't measure" in code, not just copy. | ✅ Build |
| 7 | **Closed drill loop** — a recommendation targets a specific metric; next session auto-compares *that* metric in *that* zone. | Makes "progress" meaningful instead of a generic score. | ✅ Basic |
| 8 | **Session modes**: Nets (throwdowns/bowlers), Bowling machine (known speed/line), Match. | Mode decides which data exists (runs? speed?) → drives graceful degradation. | ✅ Mode field + degradation |
| 9 | **Confidence as visual grammar** — low-confidence markers are hollow/faded; aggregates show *n* and a confidence band. | Honesty is visible without extra text. | ✅ Build |
| 10 | **Clip-first upload (future)** — on-device delivery segmentation, upload only delivery clips, not a 20-min video. | Privacy + bandwidth + server cost. | ⏭ Future |

---

## 3. Top technical challenges (honest)

1. **Ball tracking from phone video.** A 130 km/h ball travels ~36 m/s → **~1.2 m between frames at 30 fps**. Bounce point from 30 fps footage is guesswork. Reliable pitch maps need **120–240 fps** and a stable, calibrated camera. → Capture Coach must push high-fps slo-mo recording.
2. **Camera calibration.** Pixels ≠ pitch. Needs a homography from known reference points (stumps are 20.12 m apart). Handheld/moving cameras break this.
3. **Delivery segmentation** in long videos with idle time, walk-backs, multiple bowlers. Achievable (motion + pose cues), but needs tuning.
4. **Bat detection & bat path** — thin, fast, motion-blurred. Hardest pose-adjacent problem; realistically future/cloud.
5. **Outcome/runs** — not visible in net footage. Must come from user labels or match mode.
6. **Two native codebases staying in parity** — mitigated by the shared contract + fixtures + one design spec.
7. **Video ↔ pitch map ↔ timeline sync** without jank — single source of truth for "current delivery" per screen.
8. **Large video handling** — never load into memory; stream from file URLs, generate thumbnails lazily.

What *is* realistic on-device soon: **pose estimation** (Apple Vision `VNDetectHumanBodyPose` / ML Kit Pose / MediaPipe) → head stability, front/back foot movement, balance. That is the natural first real engine.

---

## 4. System architecture

```
                         ┌────────────────── contract/ (main) ──────────────────┐
                         │ JSON Schema · analysisVersion · golden fixtures      │
                         └───────────────┬──────────────────────┬───────────────┘
                                         │                      │
        ┌──────────── iOS (SwiftUI) ─────┴───┐   ┌──── Android (Compose) ───┴────────┐
        │ Features (Home, Capture, Analysis, │   │ Features (same IA, native idioms) │
        │ PitchMap, Progress, Settings)      │   │                                   │
        │        ▲ ViewModels (@Observable)  │   │        ▲ ViewModels (StateFlow)   │
        │ Domain: AnalysisService, Insights, │   │ Domain: AnalysisService, Insights,│
        │   WeaknessRules, Recommendations   │   │   WeaknessRules, Recommendations  │
        │ Data: Repositories (protocols)     │   │ Data: Repositories (interfaces)   │
        │   ├ LocalStore (JSON/SwiftData)    │   │   ├ Room + DataStore              │
        │   ├ AuthService (Mock | Remote)    │   │   ├ AuthService (Mock | Remote)   │
        │   └ AnalyticsEngine (protocol)     │   │   └ AnalyticsEngine (interface)   │
        │        ├ MockAnalyticsEngine  ◀V1  │   │        ├ MockAnalyticsEngine ◀V1  │
        │        ├ OnDevicePoseEngine   (V2) │   │        ├ OnDevicePoseEngine  (V2) │
        │        └ CloudAnalyticsEngine (V3) │   │        └ CloudAnalyticsEngine(V3) │
        └────────────────────────────────────┘   └───────────────────────────────────┘
                                         │ (V3)
                               ┌─────────▼──────────┐
                               │ API gateway / REST │──▶ Object storage (private, presigned)
                               │ Auth · Sessions    │──▶ Postgres
                               │ Analysis jobs      │──▶ Queue ─▶ GPU CV workers (Python)
                               └────────────────────┘
```

**Key rule:** Insights (weakness rules, metric scoring, recommendations) live in the app's **domain layer**, computed from `deliveries` — *not* inside the mock engine. So when the real engine arrives it only has to produce deliveries + raw observations; scoring and recommendations keep working unchanged. (Engine may optionally supply its own metrics; the contract allows both.)

---

## 5. Analytics-engine abstraction

```swift
protocol AnalyticsEngine: Sendable {
    var descriptor: EngineDescriptor { get }            // id, version, capabilities
    func submit(video: VideoAsset, context: AnalysisContext) async throws -> AnalysisJob
    func progress(jobId: AnalysisJob.ID) -> AsyncStream<AnalysisProgress>
    func result(jobId: AnalysisJob.ID) async throws -> AnalysisResult
    func cancel(jobId: AnalysisJob.ID) async
}
```
Kotlin mirrors it with `suspend fun` + `Flow<AnalysisProgress>`.

- `EngineDescriptor.capabilities` — e.g. `[.deliverySegmentation, .pitchLocation, .pose, .shotClassification]`. The UI and the data-availability matrix read this, so a pose-only engine automatically hides pitch-map claims.
- `AnalysisContext` — session mode, batting hand, camera position, fps, calibration, user labels.
- `AnalysisProgress` — `{ state, stage, fraction, message }`.
- **States:** `UPLOADED → QUEUED → PROCESSING(stage) → COMPLETED | PARTIALLY_ANALYZED | LOW_CONFIDENCE | INSUFFICIENT_DATA | FAILED(reason)`. Implemented as a tested state machine; illegal transitions throw.
- **Stages** (user-visible copy): Preparing video → Detecting deliveries → Mapping pitch → Analysing movement → Generating insights → Done.
- Engine chosen by DI config, never by a view.

---

## 6. Versioned analysis contract (draft)

```jsonc
{
  "analysisVersion": "1.0",
  "engine": { "id": "mock", "version": "0.1.0", "isSimulated": true },
  "sessionId": "ses_01J…",          // ULIDs everywhere
  "createdAt": "2026-09-29T10:00:00Z",
  "status": "COMPLETED",
  "input": { "fps": 240, "resolution": [1920,1080], "cameraPosition": "SIDE_ON",
             "calibration": { "method": "TAP_4PT", "homography": [/*9*/] } | null },
  "overallConfidence": 0.78,
  "deliveries": [ /* Delivery[] */ ],
  "metrics":   [ /* optional engine-supplied TechnicalMetric[] */ ],
  "warnings":  [ { "code": "LOW_FPS", "message": "…", "affects": ["pitchLocation"] } ]
}
```

**Delivery (improved model)** — every measured field is a `Measured<T>`:

```jsonc
"pitch": { "value": { "x": 0.18, "y": 6.4 }, "confidence": 0.87, "source": "ESTIMATED" }
// source ∈ MEASURED | ESTIMATED | USER_LABELED | SIMULATED | UNAVAILABLE
```

| Group | Fields |
|---|---|
| Identity | `id, sessionId, index, bowlerId?` |
| Timing (video seconds) | `tStart, tRelease?, tBounce?, tContact?, tEnd` |
| Ball | `pitch {x,y m}`, derived `lengthZone`, `lineZone`, `speedKph?`, `deviation?` (swing/seam, future) |
| Batter movement | `initialMovement (FORWARD/BACK/NONE/ACROSS)`, `frontFootStride m?`, `headStability 0-1?`, `headOverBall bool?`, `balanceAtContact 0-1?` |
| Bat / contact | `contactTiming (EARLY/ON_TIME/LATE/MISSED)?`, `contactPoint (IN_FRONT/UNDER_EYES/BEHIND)?`, `batPath?` (future) |
| Shot | `shotType (LEAVE/DEFENCE/DRIVE/CUT/PULL/…)`, `intent (LEAVE/DEFEND/ATTACK)`, `direction degrees?` (wagon-wheel) |
| Outcome | `outcome (DOT/RUNS/BOUNDARY/BEATEN/EDGE/WICKET/…)?`, `runs?` — **usually user-labeled** |
| Meta | `overallConfidence`, `reviewState (UNREVIEWED/CONFIRMED/CORRECTED/REJECTED)` |

Zones (`lengthZone`, `lineZone`) are **derived client-side** from `pitch` + a versioned `ZoneConfig`, so thresholds can change without re-analysis.

---

## 7. Cricket analytics model

**Pitch coordinate system (normalised, handedness-aware):**
- Origin = middle stump at the batter's end. `y` = metres towards the bowler (0 → 20.12). `x` = metres lateral, **positive = off side** (mirrored for left-handers so all logic is written once).
- Stumps span ±0.114 m (22.86 cm). Pitch width ±1.52 m.

**Default length zones (pace; spin has its own config)** — *configurable, to be confirmed with you:*
Yorker 0–2 m · Full 2–4 m · Half-volley overlaps Full (reach-dependent, future) · Good 4–7 m · Back of length 7–9 m · Short 9–12 m · Bouncer = short + rise (needs height data → future).

**Default line zones:** Down leg < −0.25 · Leg stump −0.25…−0.06 · Middle −0.06…0.06 · Middle/off 0.06…0.114 (merged) · Off stump 0.114…0.25 · Outside off 0.25…0.6 · Wide outside off > 0.6.

**Skill framework** (Stance, Movement, Head, Bat, Shot selection, Contact, Scoring, Conditions) implemented as a config table: `metricId → required inputs → formula → min sample → evidence`. Metric card output:

```
FOOTWORK  72/100   · 34 deliveries · confidence MEDIUM
How it's calculated → (expandable)
Observation → Interpretation → Possible impact → Recommendation   (+ Evidence Reel)
```

**Weakness detection** = declarative rules, e.g.
```yaml
id: off_stump_channel_good_length
where: { lengthZone: GOOD, lineZone: [OFF_STUMP, OUTSIDE_OFF] }
signals: [ contactTiming == LATE, initialMovement == NONE, outcome in [BEATEN, EDGE] ]
min_samples: 8        # never from one ball
min_rate: 0.4
min_confidence: 0.6
wording: CAUTIOUS     # "possible difficulty…", never "you can't play…"
drill: drill_offstump_leave_defend
```

**AI coaching layer** — LLM gets only the structured facts JSON (counts, patterns, confidences, evidence IDs) and a strict system prompt; its output is validated so every number in the text must exist in the input. V1: template-based summary (no LLM) behind the same `CoachingSummaryProvider` interface.

---

## 8. What each metric needs (data-availability matrix, excerpt)

| Metric | Needs | From a 30 fps handheld phone video? |
|---|---|---|
| Delivery count/timestamps | any video | ✅ realistic (future CV) |
| Head stability, foot movement, balance | pose, side-on or front-on | ✅ realistic (on-device pose) |
| Pitch location | ≥120 fps, fixed camera, calibration | ⚠️ poor at 30 fps |
| Ball speed | high fps + calibration | ❌ / manual or bowling-machine setting |
| Swing/seam deviation | high fps, behind-bowler view | ❌ future |
| Bat path, bat-face angle | high fps + bat detection | ❌ future/cloud |
| Runs, outcome, wickets | not in footage | 🏷 user label / match mode |

---

## 9. iOS architecture

- **Swift 6, SwiftUI, iOS 18 minimum [Q]**; iOS 26+ gets native Liquid Glass (`glassEffect`), older falls back to `.ultraThinMaterial`.
- **MVVM + unidirectional flow** with `@Observable` view models, Swift Concurrency (`async/await`, `AsyncStream`), `NavigationStack` with typed routes.
- **Modules (local Swift Packages):** `CRModels` (contract types, Codable) · `CRDomain` (zones, rules, scoring, recommendations — pure Swift, heavily tested) · `CREngines` (protocol + `MockAnalyticsEngine`) · `CRData` (repositories, persistence, auth) · `CRDesign` (tokens + components) · feature modules.
- **Video:** AVFoundation/AVKit (`AVPlayer` + periodic time observer for sync), `AVAssetImageGenerator` for thumbnails, `PhotosPicker`, camera via `AVCaptureSession` (high-fps formats).
- **Charts:** Swift Charts for distributions/trends; **custom SwiftUI `Canvas`** for pitch map and wagon wheel.
- **Persistence:** SwiftData or plain JSON files per session (recommend JSON — mirrors the contract 1:1). Keychain for tokens.
- **DI:** lightweight environment-based container; no third-party dependency.
- **Tests:** Swift Testing for domain/contract/state machine; XCUITest smoke flow; snapshot tests optional.
- **Third-party deps: zero in V1.**

## 10. Android architecture

- **Kotlin 2.x, Jetpack Compose, Material 3 (Expressive), minSdk 26 [Q]**, targetSdk latest.
- **MVVM + UDF**: `ViewModel` exposing `StateFlow<UiState>`, events as sealed interfaces.
- **Gradle modules:** `:core:model` · `:core:domain` · `:core:engine` (+ `:engine:mock`) · `:core:data` · `:core:designsystem` · `:feature:*` · `:app`. Version catalog + convention plugins.
- **Libraries:** Hilt (DI), Coroutines/Flow, kotlinx.serialization (contract), Room + DataStore, Navigation Compose (type-safe routes), **Media3 ExoPlayer**, CameraX (high-speed where supported), Coil (video frames), WorkManager (future upload).
- **Charts:** custom **Compose `Canvas`** for pitch map/wagon wheel; **Vico** for standard charts (or Canvas only if we want zero chart deps).
- **Tests:** JUnit5/Kotest for domain, Turbine for flows, Compose UI tests, Roborazzi snapshots (optional).

## 11. Backend / API (designed now, built V3)

REST + JSON, contract types generated from `contract/schema`:

```
POST   /v1/auth/register | /login | /refresh | /logout | /password/forgot
GET    /v1/me                         PATCH /v1/players/{id}
POST   /v1/videos                     → { videoId, uploadUrl (presigned, resumable) }
POST   /v1/videos/{id}/complete
DELETE /v1/videos/{id}                (hard delete video + derived clips)
POST   /v1/analysis-jobs              { videoId, context } → { jobId }
GET    /v1/analysis-jobs/{id}         (poll) + SSE /events later
GET    /v1/sessions?cursor=           GET /v1/sessions/{id}   (includes AnalysisResult)
PATCH  /v1/sessions/{id}/deliveries/{did}   (Review Deck labels)
GET    /v1/players/{id}/progress?metric=&from=
```
Suggested stack: FastAPI (Python, shares code with CV workers) or Go; Postgres; S3-compatible private bucket; Redis/SQS queue; GPU workers. Ownership enforced on every query (`owner_id`), roles `PLAYER | COACH | TEAM_ADMIN` in schema from day one.

## 12. Video-analysis pipeline (future engine)

```
Ingest (metadata, fps check) → Frame sampling → Calibration (tap-4pt ⇒ auto stump/crease detection)
→ Person detection + tracking (select batter) → Pose estimation → Delivery segmentation
→ Ball detection/tracking (high fps) → Bounce + contact detection → Image→pitch homography
→ Feature extraction → Shot classification → Confidence estimation → AnalysisResult v1.x
```
Rollout: **V2 on-device pose engine** (movement/head/balance only; pitch map from user taps) → **V3 cloud engine** (ball tracking, shot classification).

---

## 13. UI/UX architecture

**Tabs:** Home · Sessions · **＋ Analyse** (centre action) · Progress · Profile.

**Analysis screen (the heart):**
```
┌ Video (sticky, collapsible to mini-player on scroll) ┐
├ Delivery scrubber — dots on timeline, colour = outcome, opacity = confidence
├ Segmented: [Pitch map] [Wagon wheel] [Deliveries]
├ Selected delivery sheet (bottom sheet, draggable)
├ Insights (Observation → Interpretation → Impact → Drill) + Evidence Reel
```
One `AnalysisPlaybackState { currentDeliveryId, filter }` per screen; video, scrubber, pitch map and detail all read/write it → sync is structural, not wired ad hoc.

**Visual language (original):** dark-first "floodlit night game" — deep pitch-green-black background, chalk-white type, a single electric accent (e.g. lime/volt) for the selected ball, turf-ochre for the pitch strip. Glass only on floating layers (player controls, sheets, tab bar). Large numerals (SF Pro Rounded / Roboto Flex). Motion: ball-drop animation when markers appear, spring on selection, no ambient animation.

**Screen inventory (V1):** Onboarding · Login/Sign-up/Forgot · Home · Player profile (edit) · New session (mode, camera position) · Capture Coach / Picker · Video preview + metadata · Calibration (optional) · Upload/processing · Analysis · Delivery detail · Review Deck · Session insights · Recommendations/drill detail · Progress · History · Settings · All error/empty states.

---

## 14. Git strategy — one recommendation to change the brief

The brief asks for long-lived `main`, `ios`, `android` branches. The problem: the shared contract lives on `main`, and platform branches that never merge back drift, make PR review awkward, and hide cross-platform parity breaks.

**Recommended:** single trunk (monorepo), platform **folders**, short-lived feature branches:
```
main
├── contract/     schema + fixtures + ZoneConfig (source of truth)
├── docs/
├── ios/          Xcode project + Swift packages
└── android/      Gradle project
feature/ios-pitch-map, feature/android-auth, …  → merged via PR
```
Tags `ios-v0.1`, `android-v0.1`. CI jobs per folder. **If you prefer the original three-branch model**, I'll do it and have `ios`/`android` regularly merge `main` so contract updates flow in. **[Q]**

Commit plan follows the brief's list (Initial architecture → Design system → Auth → …), one commit per logical step.

---

## 15. V1 mocked vs future

| Mocked in V1 (clearly labelled "Simulated analysis") | Real in V1 | Future |
|---|---|---|
| Delivery detection, pitch locations, pose metrics, shot classification, confidences | Video pick/record/preview/metadata, fps & quality checks, calibration taps, playback sync, zones, rules, scoring, recommendations, progress, Review Deck labels, local persistence | On-device pose engine, cloud CV, real auth/backend, uploads, coach mode, LLM coaching |
| Auth (local mock service) | | |
| Upload (simulated progress, cancel, retry, failure injection) | | |

Mock engine: **seeded, deterministic** generator producing 50–100 deliveries per session with realistic distributions (bowler "plans", batter "profile" with built-in tendencies so weakness rules actually fire), plus scenario packs for every error state (`LOW_FPS`, `MULTIPLE_BATTERS`, `BALL_NOT_DETECTED`, `INSUFFICIENT_DELIVERIES`, `FAILED`).

---

## 16. Tooling & environment check (done 2026-09-29)

| Item | Status | Action |
|---|---|---|
| Xcode | ❌ **not installed** (only Command Line Tools, Swift 6.4) | Install Xcode from the App Store, then `sudo xcode-select -s /Applications/Xcode.app` |
| iOS Simulator | ❌ (needs Xcode) | comes with Xcode |
| Android Studio / SDK | ❌ **not installed** (no SDK, no adb, no Gradle) | Install Android Studio (bundles SDK + emulator) |
| JDK | ✅ OpenJDK 17 | fine for AGP |
| git | ✅ 2.32 (old but OK) | optional `brew install git` |
| **Graphify** | ⚠️ Installed, but it is a **code/document knowledge-graph tool**, not a charting library | Not suitable for in-app charts. Useful later for mapping the codebase/docs. |
| In-app charts | — | iOS: Swift Charts + Canvas. Android: Compose Canvas (+ Vico optional). |

Without Xcode/Android Studio I can still write the contract, domain logic and tests (pure Swift runs with CLT; Kotlin domain can run via Gradle wrapper + JDK), but I cannot build or run the apps.

---

## 17. Roadmap

| Phase | Deliverable | Exit criteria |
|---|---|---|
| 0 Discovery | Answers to question groups | Critical decisions locked |
| 1 Architecture | This doc finalised, `contract/` schema v1.0 + fixtures | Fixtures validate against schema |
| 2 Design | Design tokens, component spec, key screen mocks (Analysis, Home, Pitch map) | Approved visual direction |
| 3 Repo | git init, structure, .gitignore, README, CI skeleton | Clean first commits |
| 4 iOS foundation | Packages, design system, navigation shell | Runs in simulator |
| 5 Android foundation | Modules, design system, nav shell | Runs in emulator |
| 6 Auth | Mock auth service, persistence, logout | Tests pass both platforms |
| 7 Dashboard | Home, profile, history (fixture data) | |
| 8 Video | Pick/record/preview/metadata/simulated upload & states | All video states reachable |
| 9 Analytics abstraction | Engine protocol, mock engine, state machine | Engine swap test passes |
| 10 Pitch map | Interactive map, zones, filters, confidence encoding | |
| 11 Delivery analysis | Timeline + video + map sync, detail sheet | Final-product-test steps 5–8 |
| 12 Batting analytics | Metrics + matrix + "how calculated" | |
| 13 Recommendations | Rules, cautious wording, drills, Evidence Reel | |
| 14 Progress | Cross-session trends, drill loop | |
| 15 Polish | Motion, a11y, errors/empties, perf | |
| 16 Testing | Full test pass, parity fixtures on both | |

I'd build **iOS first to a vertical slice** (Phases 4→11 thin) to validate UX, then Android follows the proven spec — faster than two parallel half-finished apps. **[Q]**
