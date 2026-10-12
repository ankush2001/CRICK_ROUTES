# Ball tracking: research, feasibility and plan

> **Current context — 2026-10-12:** The research below is dated 2026-10-02; its “nothing here is in the app” status describes that checkpoint. Real ball processing is now implemented through the Expo native module and shared TypeScript calibration/speed code. [Analytics validation](migration/analytics-validation.md) distinguishes tested source/emulator behavior from outstanding physical accuracy acceptance.

Owner: Vision Lab (Kenji: research, prototype and models; Ravi: engine; Nia: evaluation data).
State as of **2026-10-02**. Research and docs only: **nothing here is in the app**. The
user-facing capture guide is in [HOW_TO_RECORD.md](HOW_TO_RECORD.md); the speed prototype and its
results are in [SPEED.md](SPEED.md).

Sources are public pages, cited inline and listed in §9. Quotes are kept to a minimum.
**Unverified** marks anything we could not check ourselves; **(calc)** marks a number we
worked out from geometry rather than measured.

## 1. Short answer

- **One phone can do ball tracking for club cricket, but not to Hawk-Eye standard, and the
  camera position decides what can be measured.** The only independent tests of a single-phone
  app (FullTrack AI, two peer-reviewed studies) found that **length agreed with 3D motion capture
  to within about −0.9 m to +0.3 m, line to within about −15 cm to +10 cm** (95 % limits), and
  **speed read about 3 km/h high for pace and 4 km/h high for spin** against a radar gun, with
  limits of agreement wider than ±3 %. That is the realistic benchmark for us.
- **Calibration, not ball detection, limits accuracy.** Our own prototype tracked 7 of 7 balls
  from behind the bowler with plain image processing at 240 fps ([SPEED.md](SPEED.md)). Every
  error budget we have is dominated by how well the camera's position and tilt are known. From
  behind the bowler, a length error grows with the **square of the distance divided by the camera
  height** (§4.1), which is why a higher camera and **calibrating from both ends of the pitch**
  matter more than any model.
- **No single position gives everything.** Behind the bowler sees **line, length, swing and turn**
  well and speed only fairly. Side-on sees **speed, length and bounce height** well but cannot see
  line. Our batting analysis already wants side-on.
- **Recommended order:** (0) the shared on-device tracker and calibration → (1) **pitch map:
  length**, then (2) **line in coarse zones** → (3) **speed** → (4) **bounce height** →
  (5) **swing** → (6) **spin (turn off the pitch)**. Spin rate (revolutions) is not feasible
  from phone video and is not planned. Pitch location goes first because its accuracy bar is
  coarse (length zones are 1.5–3 m long), the contract field and pitch-map UI already exist, and
  **it can be validated for free** with tape marks on the pitch. Speed needs a radar gun (money).
- **Data:** no public cricket ball dataset we found passes our rules. Roboflow sets say
  "CC BY 4.0" but give no provenance (very likely broadcast frames); the TrackNet datasets are
  broadcast footage under academic-only terms. **Plan: our own consented clips, auto-labelled by
  the classical tracker and checked by Nia, plus synthetic balls rendered onto our own background
  plates.**
- **"How to record" is a feature, not a help page:** pick a goal → setup diagram → checklist →
  live framing check (stumps at both ends, level, 240 fps, light) → calibration (AR on Pro phones,
  tapping on others) → "don't move the phone" → per-ball "measured" or "not measurable, because…".

## 2. How others do it

| System | Method (public description) | Camera setup | Frame rate | Accuracy claims | Independent checks and limits |
|---|---|---|---|---|---|
| **Hawk-Eye** | Ball found in each camera's image; 3-D position by **triangulating at least two cameras at the same instant**; a trajectory is fitted and extended to predict the path after the batter ([Wikipedia](https://en.wikipedia.org/wiki/Hawk-Eye)) | Up to about 10 fixed, calibrated high-speed cameras around the ground, usually under the stand roofs | Secondary sources disagree (about 100–120 fps, or 340 fps) — **unverified** | Quoted as 2.6 mm, or a 3.6 mm average error on Hawk-Eye's own site (both tennis figures) | The mm figure covers the **seen** flight only; a 2008 paper questioned the predicted path after the bounce in cricket, where little flight is visible before the pad ([Wikipedia](https://en.wikipedia.org/wiki/Hawk-Eye)). Not a model for one phone, but it sets the vocabulary: seen vs predicted path. |
| **FullTrack AI** (Maiden AI) | One phone on a tripod; **proprietary AI** (method not published). Processing appears to happen after upload ("wait 45 seconds after the video uploads") ([FAQ](https://www.fulltrack.ai/faq)) | Tripod **about 4 m behind the non-striker's stumps, about 1.3 m high**, tilted forward to show more pitch and less sky ([FAQ](https://www.fulltrack.ai/faq)) | Not stated; the speed study used an iPhone X at its default setting — **unverified** | No accuracy figures published by the vendor that we could find | **Speed** vs a Stalker Pro IIs radar, 1,081 deliveries (783 pace, 298 spin), phone 1.66 m high, 4 m behind the stumps: FullTrack read **+0.77 m/s (≈ +2.8 km/h) for pace and +1.18 m/s (≈ +4.2 km/h) for spin**; ICC 0.87–0.90 for pace, 0.72–0.76 for spin; limits of agreement **exceeded the ±3 % allowable difference** ([Shorter et al. 2025, SAGE](https://journals.sagepub.com/doi/10.1177/17479541241284714), [open copy](https://rune.une.edu.au/server/api/core/bitstreams/117c8d6b-dcc0-4848-bdbb-5fb90deae4b5/content)). **Line and length** vs 3D motion capture, 836 deliveries: ICC > 0.96; limits of agreement **line −0.15 to +0.10 m, length −0.88 to +0.27 m**; length SEM 0.47 m; line CV 24 %; the uncertainty area was larger for balls pitched beyond 8 m ([Sports Biomechanics 2024](https://www.tandfonline.com/doi/full/10.1080/14763141.2024.2381108), [conference version](https://www.researchgate.net/publication/380363194_THE_VALIDITY_OF_USING_THE_FULLTRACK_AI_APP_TO_DETERMINE_CRICKET_BOWLING_LINE_AND_LENGTH_COMPARED_TO_3D_MOTION_CAPTURE)). Full texts of the line-and-length papers were not readable to us (403); figures come from their abstracts. |
| **PitchVision PV/One** | Two HD cameras (one on the batter, one on the bowler) **plus sensors at the bowling crease and a sensor-equipped pitch mat**, feeding a laptop in real time ([Red Bull](https://www.redbull.com/in-en/pitchvision-pv-one)) | Fixed academy install | Not stated | Line, length, swing/deviation, pace, front-foot position; reports "accepted" by national boards (vendor wording) | No independent accuracy figures found. The **sensor mat** gives it the bounce point directly, which is exactly the hard part for cameras. |
| **Rapsodo (cricket)** | Patent: **radar plus stereo cameras** (wide-angle up-facing, telephoto front-facing), 100–300 fps, radar triggers capture; outputs launch speed, direction and spin ([US 12,036,441](https://patents.google.com/patent/US12036441B2/en)) | A dedicated device near the crease | 100–300 fps (patent) | Not in the patent | Shows that **spin rate needs radar or a telephoto view of the seam**, not a wide phone view. |
| **SwingVision (tennis)** | One iPhone or iPad; ball trajectory, speed, depth, line calls ([App Store](https://apps.apple.com/us/app/swingvision-tennis-pickleball/id989461317)) | Raised behind the baseline (on the fence) | Not stated | Vendor says 97 % of calls correct for balls within 10 cm of the line ([tennis.com](https://www.tennis.com/news/articles/fair-play-swingvision-puts-its-electronic-line-calling-to-the-test-in-tournament-play)) | A validation study ([MDPI 2023](https://www.mdpi.com/2076-3417/13/10/6195)) reported speed differences of up to about 6–11 km/h; its speeds read lower than TV radar because it reports an **average over the flight, not the peak** — **from a search summary; full text blocked (403)**. Lesson for us: **say which speed we report** (release speed, as SPEED.md does). |
| **Phone pitch-speed apps (baseball)** | Time the ball between **two known points** (release and the plate, 18.4 m) in 240 fps slow motion; speed = distance ÷ frames ([App Store example](https://apps.apple.com/us/app/baseball-radar-gun/id1248662974)) | Usually side-on or behind, handheld or tripod; user marks frames | 240 fps recommended | One app claims ±0.5 mph (vendor, **unverified**); a general guide suggests 3–5 mph errors depending on angle and light ([ScienceInsights](https://scienceinsights.org/how-to-measure-pitch-speed-radar-guns-to-apps/), low-quality source) | The side-on "known distance, count frames" idea is sound; its weak spot is knowing where the release really was. Our side-on design times the ball between two calibrated points instead. |

**What this tells us**

1. The market leader uses **exactly our prototype's camera position** (behind the bowler's stumps,
   1.3–1.7 m), and its independently measured errors match what our geometry predicts for that
   height (§4.1). We can match it with the same setup and should beat it with a higher camera and
   two-end calibration — **to be measured**, not assumed.
2. Its **speed bias** (reads high) fits the spin-lift trap we found ([SPEED.md](SPEED.md) §2):
   assuming plain gravity from behind the bowler overstates the speed of backspun seam deliveries.
   This is our explanation, not the authors'.
3. Nobody publishes a single-phone **spin rate**. Hardware with radar or sensors (Rapsodo,
   PitchVision) is how others get swing, spin and the bounce point reliably.

## 3. Methods

### 3.1 Single-camera trajectory reconstruction

One camera gives a direction to the ball, not its distance. Three things fix the distance:

1. **The pitch plane (homography).** The pitch is flat and its markings are known (20.12 m
   between stumps, popping crease 1.22 m in front, return creases 2.64 m apart, stumps 0.711 m
   tall). Four or more known ground points give the image ↔ pitch mapping, which turns the
   **bounce point** into metres on the pitch. The contract already stores it
   (`input.calibration.homography`, `TAP_4PT`).
2. **The bounce as an anchor.** At the bounce the ball is on the plane, so its 3-D position is
   known exactly (given the calibration). Our prototype finds the bounce as the frame where the
   ball, having moved down the picture, starts climbing back up.
3. **A physics fit.** Release position and velocity, air drag, and a free vertical acceleration
   (gravity minus spin lift) projected through the camera to every tracked frame, pinned at the
   bounce ([SPEED.md](SPEED.md) §2). A free lateral acceleration in the same fit is **swing**; the
   change of direction across the bounce is **turn (spin deviation)**.

Without a bounce (full tosses, yorkers hidden by the batter) the distance is poorly fixed, and the
honest result is "not measurable".

### 3.2 Finding a small, fast ball

| Approach | How | Fits us when | Status |
|---|---|---|---|
| **Classical difference images** | A pixel brighter than both the frame 3 before and 3 after; white, round, right-sized blobs; a constant-velocity tracker; a physics-guided weak detector for the far, faint part | Tripod, 240 fps, plain background | **Works: 7 of 7 balls** on the founder's floodlit clip (`ml/speed/track_ball.py`, `extend_track.py`) |
| **Apple Vision `VNDetectTrajectoriesRequest`** | Built-in, stateful detector of objects moving on **parabolic** paths; returns the detected and projected points, the parabola's coefficients and a confidence; settings for frame spacing, minimum trajectory length (≥ 5 points) and object radius; iOS 14+ ([docs](https://developer.apple.com/documentation/vision/vndetecttrajectoriesrequest)). Apple says it **needs a tripod and a still background**, and that a bounce starts a new trajectory ([guide](https://developer.apple.com/documentation/vision/identifying-trajectories-in-video)) | A cheap first detector for the pre-bounce flight, and an "is there a ball here?" check | **Untested on cricket.** Unknown whether it finds a 4–6 px ball 15 m away; worth a one-day spike before writing our own Swift detector |
| **Learned heatmap networks (TrackNet family)** | A small fully-convolutional network takes 3 consecutive frames and outputs a heatmap of the ball's position; built for tiny, fast, blurred balls in tennis and badminton ([TrackNet](https://arxiv.org/abs/1907.03698); a multi-sport baseline [WASB, MIT-licensed code](https://github.com/nttcom/WASB-SBDT)) | Busy backgrounds (nets, people, fielders), handheld wobble, bad light | Later. Core ML can run a small network of this kind on the Neural Engine, but **we have no rights-cleared training data yet** (§5) and their published weights are trained on academic-only data |

Recommendation: ship **classical first** (it already works on a tripod), spike **Vision
trajectories** for a day, and train a **TrackNet-style model only** once our own auto-labelled
set exists, to cut the "not measurable" rate in nets and matches.

### 3.3 Apple frameworks that matter

| Need | API | Note |
|---|---|---|
| 240 fps capture | `AVCaptureDevice.Format` with a 240 fps `videoSupportedFrameRateRanges` | Apple lists **1080p at 240 fps on every iPhone our iOS 18 minimum supports** (iPhone XS / XR and later); iPhone 16 Pro and 17 Pro also record **4K at 120 fps** ([iPhone 16 Pro specs](https://support.apple.com/en-bh/121031), [iPhone 17 specs](https://www.apple.com/iphone-17/specs/), [iPhone 15](https://support.apple.com/en-us/111831)). Prefer 1080p 240 for tracking: twice the timing resolution matters more than extra pixels. |
| Focal length per frame | `AVCaptureConnection` camera-intrinsic-matrix delivery | Removes the focal length from the unknowns. **Not yet checked at 240 fps on a device.** |
| Tilt and roll | Core Motion gravity vector while on the tripod | About 0.1–0.2° ([SPEED.md](SPEED.md) §6, our estimate). |
| Height and distance on Pro phones | ARKit with LiDAR (`sceneDepth`, plane detection) | LiDAR reaches about 5 m, so it can measure the pitch near the bowler's crease from a tripod 3–4 m back, not the ball. **ARKit records at 60 fps at most**, so calibrate in AR, then switch to 240 fps capture without moving the tripod ([SPEED.md](SPEED.md) §3). LiDAR is on Pro models from iPhone 12 Pro; iPhone 17, Air and non-Pro models need the tap flow. |
| Decoding | `AVAssetReader` on short windows around each delivery | Never decode a whole 240 fps clip at full size (the prototype's 283 s clip is 2.2 GB, about 470 MB a minute). |

### 3.4 Realistic single-phone accuracy, per metric

| Metric | Best camera | Benchmark (independent) | Our evidence | Realistic target for us (to be measured) |
|---|---|---|---|---|
| **Length** (bounce distance from the batter's stumps) | Behind the bowler, raised; side-on also good | FullTrack: −0.88 to +0.27 m (95 %) | Bounce found on 5 of 7 balls; positions plausible, **not checked against truth** | ±0.5 m on 90 % of balls from 2–2.5 m height with two-end calibration (calc, §4.1) |
| **Line** (across the pitch) | Behind the bowler | FullTrack: −0.15 to +0.10 m (95 %) | None yet | ±10 cm (calc). Our line zones `MIDDLE` (10 cm wide) and `OFF_STUMP`/`LEG_STUMP` (15 cm wide) are **finer than any single phone can promise**; see decision D4 |
| **Speed** (release) | Side-on (timed); behind the bowler (bounce-anchored) | FullTrack: +2.8 km/h pace, +4.2 km/h spin bias, limits wider than ±3 % | Behind, 1.45 m: 95 % ranges ±9 to ±14 km/h, **no radar check yet** | Side-on ±3–5 km/h (calc, §4.2); behind-bowler raised ±5–8 km/h (calc). Ship bar stays ±5 km/h on 90 % ([SPEED.md](SPEED.md) §7) |
| **Bounce** (where and when; height at the batter) | Side-on for height; any for the bounce frame | None found | Bounce frame to ±1 frame (4 ms) on 5 of 7 | Bounce point = the length/line rows. Height at the popping crease ±10–15 cm side-on (calc), not measured |
| **Swing** (sideways movement in the air) | Behind the bowler | None found for phones | None | Only reportable when larger than the line error (roughly 15–20 cm or more). Coarse labels ("in", "out", "straight") first |
| **Turn** (spin deviation off the pitch) | Behind the bowler | None found | None | Hard: only 2–5 m of flight after the bounce before the bat or pad. Coarse direction first, degrees later if the data supports it |
| **Spin rate** (rev/s) | — | Done with radar or telephoto cameras (Rapsodo patent) | — | **Not feasible** from a wide phone view (the ball is 4–20 px). Not planned |

## 4. Why the camera position decides accuracy

### 4.1 Behind the bowler: length error grows with distance² ÷ height

From a camera at height *h* looking at a ground point *d* metres away, a small error δθ in the
viewing angle (tilt calibration, or one pixel) moves the point along the pitch by about
**d² ÷ h × δθ** (δθ in radians). For a bounce 16 m from the camera (calc):

| Camera height | Per 1 px (1/1282 rad, the founder's phone) | Per 0.3° tilt error |
|---|---|---|
| 1.3 m (FullTrack's advice) | 15 cm | 1.0 m |
| 1.45 m (founder's clip) | 14 cm | 0.9 m |
| 2.5 m (our proposal) | 8 cm | 0.5 m |

That is why FullTrack's length limits are about a metre wide, and why our two fixes are:
1. **Raise the camera to 2–2.5 m** (a light stand, not a standard tripod).
2. **Calibrate from both ends.** If the far popping crease and the batter's stumps are visible,
   the bounce is **interpolated** between known points 3–4 m and about 25 m from the camera
   instead of extrapolated from the bowler's end. Tilt error then largely cancels. Our prototype
   used the far crease only as a check; the next prototype step is to use it in the fit.

Line is easier from behind: across the picture, 1 px is about 1.2 cm at the bounce (calc). The
risk is a small **yaw** error (0.3° is 8 cm at 16 m), which the line between the two sets of
middle stumps removes. Hence "both sets of stumps visible" is the most important framing rule.

### 4.2 Side-on: speed and length well, line not at all

Side-on, the ball crosses the picture. Calibrating the **vertical plane through the stumps**
(tap the top and base of both sets of stumps: four points, known 20.12 m apart and 0.711 m tall)
gives metres along the pitch and height directly. On the founder's phone (focal length 1282 px,
landscape view about 74° wide), framing 24 m of pitch needs the phone **about 16–18 m from the
middle of the pitch** (calc). There the ball is about 5–6 px and 1 px is about 1.25 cm.

- **Speed:** timed over about 10 m of flight with frame timestamps; pixel error is negligible
  (about 0.3 %). The main error is the ball's distance from the stumps plane: a ball 0.5 m nearer
  or further than the stumps line at 17 m is scaled by about 3 %, so **±3–4 km/h** at 110 km/h
  (calc). Knowing over/round the wicket narrows it.
- **Length** reads straight off the calibrated plane (same depth caveat, a few cm).
- **Bounce height** at the batter is the image's vertical: well measured.
- **Line and swing** are depth, invisible side-on: **not measurable**.

Open questions: whether the ultra-wide (0.5×) camera records 240 fps on each model (it would let
the phone sit closer, useful in nets); whether net mesh in front of the lens spoils detection.
Both are **untested**.

### 4.3 Summary by position

| Feature | Behind the bowler (raised) | Side-on (square, landscape) | Behind the batter |
|---|---|---|---|
| Length | ✅ good if raised and both ends calibrated | ✅ good | ⚠️ the batter hides the bounce often |
| Line | ✅ good | ❌ not measurable | ⚠️ batter in the way |
| Speed | ⚠️ fair (bounce-anchored) | ✅ best | ⚠️ fair |
| Bounce height | ⚠️ fair | ✅ best | ⚠️ |
| Swing | ✅ visible | ❌ | ⚠️ |
| Turn | ⚠️ short segment | ❌ | ⚠️ |
| Batting pose (current engine) | ❌ forward/back invisible | ✅ (what the engine wants) | ❌ |

**Recommendation:** behind the bowler (raised) is the **ball-tracking camera**; side-on stays the
**batting camera** and adds speed, length and bounce height. Two phones at once would give
everything, but syncing them is a separate project, not planned now.

## 5. Data we could legally use

Rules ([ML.md](ML.md) §4, [NEXT.md](NEXT.md) §3): our own recordings, explicit opt-in
contributions, public datasets whose licence permits ML training **and** commercial use, and
synthetic data. No scraping of YouTube, broadcast footage or other apps.

| Source | Licence / terms | ML training | Commercial | Verdict |
|---|---|---|---|---|
| **Founder's own clips** (e.g. `ses_1790779986_fb09.mov`, 240 fps, behind the bowler) | Founder's consent ([ML.md](ML.md) §4) | Yes for own nets; the match clip waits for Maya (other players visible) | Yes | ✅ **Primary source.** Auto-label with the classical tracker (§3.2), Nia checks a sample |
| **Planned "validation day" clips** (§7) | Founder's consent; anyone else in frame needs their consent (Maya to set the form) | Yes, once consented | Yes | ✅ Also gives ground truth |
| **Opt-in contributed clips** (future) | A consent flow that Nia owns (not built) | Only if the consent says so | Only if the consent says so | ⏳ Later |
| **Synthetic: rendered balls on our own background plates** | Our code and our footage; renders are ours | Yes | Yes | ✅ **Recommended.** See below |
| **Kubric** (Google's synthetic video generator) | Code Apache-2.0 ([GitHub](https://github.com/google-research/kubric)); the licences of any 3-D assets or HDRI skies it pulls in vary and were **not checked** | Yes, with our own assets | Yes, with our own assets | ⚠️ Usable as a tool; use our own ball model and plates only |
| **Roboflow Universe cricket-ball sets** (74 to 3,723 images each, labelled "CC BY 4.0") ([example](https://universe.roboflow.com/cricket-rfyd8/cricket-balls-l1us5), [another](https://universe.roboflow.com/cricket-2rxrt/cricket-ball-detection)) | Licence is **declared by the uploader**; no provenance given; the pages were not readable to us (403). Frames of this kind usually come from broadcasts or YouTube | Unknown: an uploader cannot license footage they don't own | Unknown | ❌ **Do not use** unless an uploader documents that they filmed it themselves; Maya decides |
| **TrackNet tennis dataset** | Built from a **broadcast** of the 2017 Universiade final ([dataset page](https://hyper.ai/en/datasets/15851)) | — | — | ❌ Broadcast footage |
| **TrackNetV2–V4 badminton datasets** | **Academic and research use only; commercial use prohibited** ([TrackNetV4 terms](https://time.griffith.edu.au/paper-sites/tracknet-v4/)) | Research only | No | ❌ |
| **WASB code** (multi-sport ball detection baseline) | Code MIT ([GitHub](https://github.com/nttcom/WASB-SBDT)); its pretrained weights come from datasets with their own terms (not stated on the page) | Code: yes | Code: yes | ⚠️ Code may be read as a reference; **do not use its weights** |

**Synthetic data plan (cheap and rights-clean).**
1. Background plates: frames of our own tripod clips with no ball in flight (between deliveries).
2. A ball: a 71–72 mm sphere with seam texture in red, white, pink and tennis-ball yellow.
3. Flights from the same physics model the fit uses (release 1.8–2.3 m high, 60–150 km/h, drag,
   lift, swing, a bounce with realistic loss of speed and turn), projected through the plate's
   calibrated camera.
4. Rendering with **motion blur matched to the exposure time**, image noise matched to the clip's
   ISO, and the codec's compression applied after.
5. Labels for free: per-frame position, bounce frame and point, true speed. Useful both for
   training a detector and for **testing the speed and pitch fits against known truth**.

Synthetic data teaches, but **only real clips with independent ground truth (§7) can be used for
accuracy claims**.

## 6. Recommendation: what to build, in order

| # | Feature | Camera | Expected accuracy (to be measured) | Validation (cost) | Effort (estimate) |
|---|---|---|---|---|---|
| 0 | **Foundation:** Swift port of the classical tracker (vImage/Metal difference images, `AVAssetReader` windows), bounce finder, two-end calibration, capture at 240 fps with the framing check, contract plumbing; a one-day spike on Vision trajectories | Both | — | Synthetic flights + the founder's clip as golden fixtures | 3–4 weeks (Ravi, Kenji); capture UI 1–2 weeks (Theo, Mei) in parallel |
| 1 | **Pitch map: length** (`PITCH_LOCATION`, `ball.pitch.y`, length zones) | Behind the bowler, raised; side-on also | ±0.5 m on 90 % (zones 1.5–3 m long, so most balls land in the right zone; a confidence near zone edges) | Tape marks every 1 m; a second phone close to the landing area at 240 fps as ground truth (§7). **Free** | 1 week after #0 |
| 2 | **Line** (`ball.pitch.x`) in **coarse zones** until the stump-level zones are proven | Behind the bowler | ±10 cm (calc); FullTrack's −15 to +10 cm is the benchmark | Same session as #1 | 3–5 days |
| 3 | **Speed** (`BALL_SPEED`), side-on timed and behind-bowler bounce-anchored | Side-on best | Side-on ±3–5 km/h; behind ±5–8 km/h raised (calc); today ±9–14 at 1.45 m | **Radar gun or bowling machine: costs money** ([SPEED.md](SPEED.md) §7) | 1–2 weeks after #0, plus the session |
| 4 | **Bounce height** at the popping crease (and bounce timing) | Side-on | ±10–15 cm (calc) | A marked height board at the batter's end | 1 week; needs a contract field |
| 5 | **Swing** (lateral movement before the bounce) | Behind the bowler | Coarse labels only while the line error is ±10 cm | A bowling machine with swing settings, or labelled sessions | 1–2 weeks |
| 6 | **Turn off the pitch** (spin deviation) | Behind the bowler | Coarse direction first | Labelled spin sessions | 2 weeks |
| — | Spin rate (rev/s), DRS-style "would it hit the stumps" | — | Not feasible / not honest from one phone | — | Not planned. A predicted path beyond what was seen would break our honesty rules |
| Later | **Learned ball detector** (TrackNet-style, Core ML) | Both | Lowers "not measurable" in nets and matches | Our auto-labelled set + synthetic, held-out test clips | 2–3 weeks once 2,000+ labelled ball frames exist |

Why pitch location before speed, although speed is what we prototyped: it is the same tracker
and calibration, its accuracy bar is coarse, the contract field and the pitch-map UI already
exist (it shows "Pitch map unavailable" today), and it can be validated this month **without
spending money**. Speed follows as soon as the radar session is approved.

**Contract additions** (shared files; integrator and owners' board), on top of SPEED.md §9:
- `deliveries[].ball.bounceHeightAtCreaseM` (`MeasuredNumber`), `ball.swingM` and
  `ball.turnDeg` (optional `MeasuredNumber`s, later);
- capabilities `BALL_BOUNCE`, `SWING`, `SPIN_DEVIATION` (later);
- warnings `BOUNCE_NOT_FOUND`, `BALL_OUT_OF_FRAME`, `STUMPS_NOT_VISIBLE`, `LIGHT_FLICKER`;
- `input.calibration.method` values `TAP_STUMPS_BOTH_ENDS` and `ARKIT_LIDAR`;
- a **coarse line zone config** for single-phone engines (decision D4).

## 7. Validation needed before anything ships

Nothing is shown in the app until it is measured. Each feature gets a report in this file:
"agreed with ground truth on N of M balls", per setup, per phone, with the engine version.

| Feature | Ground truth | How | Ship bar (proposed) |
|---|---|---|---|
| Length and line | **Marked targets:** tape or chalk lines across the pitch every 1 m from the batter's stumps, and lengthwise at middle, off and leg stump; a second iPhone at 240 fps a few metres from the landing area, side-on, reads the bounce point against the marks (about ±5 cm, to confirm). A bowling machine on a fixed setting gives repeatable bounces | 60+ balls per setup: pace and spin, day and floodlights, Pro and non-Pro phone | Length within ±0.5 m on 90 %; line within ±10 cm on 90 %; zone agreement 85 %+; "not measurable" ≤ 20 % |
| Speed | Radar gun (±1–2 km/h) behind the bowler, aligned with the delivery to limit the cosine error, or a bowling machine checked by radar | 30+ balls per setup ([SPEED.md](SPEED.md) §7) | ±5 km/h on 90 %; bias < 2 km/h; 95 % range contains the radar value ≥ 90 % |
| Bounce height | A board with height marks at the popping crease, filmed by the second phone | 30+ balls | ±10 cm on 90 % (proposed) |
| Swing and turn | Bowling machine swing/spin settings; ball path against lengthwise marks | 30+ balls each | Direction right on 90 % before any number is shown |

Notes: the radar is itself not perfect (it reads low if not in line with the ball's path; the
FullTrack speed study did not correct for this). Clips stay outside git; Nia logs truth values
next to clip times; people in frame give consent first (Maya).

## 8. The "How to record" feature (for Mei and Theo)

Content is in [HOW_TO_RECORD.md](HOW_TO_RECORD.md). The feature should have:

1. **Goal picker:** "Pitch map and line/length", "Ball speed", "My batting", with the matching
   setup (behind the bowler, raised / side-on).
2. **Setup card:** a diagram, distance and height, what you need (tripod or light stand).
3. **Pre-recording checklist** (tick boxes; nothing is blocked, but unticked items lower the
   expected result).
4. **Live framing check** in the camera view, each a green/amber/red chip:
   - **Stumps at both ends visible** (user taps them; later, detected automatically);
   - **Phone level** (Core Motion roll within ±2°, tilt shown);
   - **240 fps on** (from the active capture format; amber at 120, red below);
   - **Enough light** (exposure duration and ISO from the camera; amber when the picture will be grainy);
   - **Phone still** (gyro; red while it moves);
   - **Storage** (about 0.5 GB a minute at 1080p 240 fps).
5. **Calibration:** Pro phones scan the bowler's end in AR for a few seconds; every phone taps
   the stump bases and crease corners at both ends (the tap flow is also the fallback). It ends
   with "**Don't move the phone now.**" If the first frames don't match the calibration, the app
   says "The phone moved: calibrate again".
6. **After recording:** for each ball, "measured" or "not measurable" with the reason and one tip
   ("No bounce seen: move the phone so the whole pitch is in view").

## 9. Sources

- Hawk-Eye: [Wikipedia](https://en.wikipedia.org/wiki/Hawk-Eye); secondary frame-rate claims (low quality, unverified): [KitPlus](https://kitplus.com/articles/hawk-eye-accuracy-and-believability-in-cricket/239)
- FullTrack AI: [FAQ](https://www.fulltrack.ai/faq) · [App Store](https://apps.apple.com/us/app/fulltrack-ai/id1568524044)
- FullTrack speed vs radar: Shorter, Tissera, Huynh, Benson, *International Journal of Sports Science & Coaching* 20(1), 2025 — [SAGE](https://journals.sagepub.com/doi/10.1177/17479541241284714), [open PDF (UNE)](https://rune.une.edu.au/server/api/core/bitstreams/117c8d6b-dcc0-4848-bdbb-5fb90deae4b5/content)
- FullTrack line and length vs 3D motion capture: *Sports Biomechanics* 2024 — [T&F](https://www.tandfonline.com/doi/full/10.1080/14763141.2024.2381108), [ISBS conference version](https://www.researchgate.net/publication/380363194_THE_VALIDITY_OF_USING_THE_FULLTRACK_AI_APP_TO_DETERMINE_CRICKET_BOWLING_LINE_AND_LENGTH_COMPARED_TO_3D_MOTION_CAPTURE) (abstract figures only)
- PitchVision: [Red Bull](https://www.redbull.com/in-en/pitchvision-pv-one) · [Digit](https://www.digit.in/features/general/sports-tech-meet-pitchvision-your-techie-cricket-coach-29540.html)
- Rapsodo cricket patent: [US 12,036,441 B2](https://patents.google.com/patent/US12036441B2/en)
- SwingVision: [App Store](https://apps.apple.com/us/app/swingvision-tennis-pickleball/id989461317) · [tennis.com](https://www.tennis.com/news/articles/fair-play-swingvision-puts-its-electronic-line-calling-to-the-test-in-tournament-play) · [MDPI validation study](https://www.mdpi.com/2076-3417/13/10/6195) (blocked; search summary only)
- Baseball phone speed: [Baseball Radar Gun+ (App Store)](https://apps.apple.com/us/app/baseball-radar-gun/id1248662974) · [ScienceInsights](https://scienceinsights.org/how-to-measure-pitch-speed-radar-guns-to-apps/)
- Apple: [VNDetectTrajectoriesRequest](https://developer.apple.com/documentation/vision/vndetecttrajectoriesrequest) · [Identifying trajectories in video](https://developer.apple.com/documentation/vision/identifying-trajectories-in-video) · [iPhone 16 Pro specs](https://support.apple.com/en-bh/121031) · [iPhone 17 specs](https://www.apple.com/iphone-17/specs/) · [iPhone 15 specs](https://support.apple.com/en-us/111831)
- Learned trackers: [TrackNet (arXiv 1907.03698)](https://arxiv.org/abs/1907.03698) · [TrackNetV3 paper](https://people.cs.nycu.edu.tw/~yushuen/data/TrackNetV3.pdf) · [WASB-SBDT](https://github.com/nttcom/WASB-SBDT) · [TrackNetV4 terms](https://time.griffith.edu.au/paper-sites/tracknet-v4/) · [TrackNet tennis dataset](https://hyper.ai/en/datasets/15851)
- Datasets and tools: [Roboflow cricket-balls](https://universe.roboflow.com/cricket-rfyd8/cricket-balls-l1us5) · [Roboflow cricket-ball-detection](https://universe.roboflow.com/cricket-2rxrt/cricket-ball-detection) · [Kubric](https://github.com/google-research/kubric)

## 10a. Status: phase 0 (foundation) and phase 1 (length) built, 2026-10-02

Founder decisions: **D1** pitch map before speed (length first, then line) and **D7** processing
after recording, not live: both ✅ 2026-10-02. Speed waits for a tall stand and a radar session.

Built (Ravi, PR "Ball tracking foundation and pitch map length"); details in
[ML.md](ML.md) §1b:
- the classical tracker ported to Swift (`CREngines/Ball*`, pure and unit-tested) with AVFoundation
  frame reading in a new Apple-only target `CRBallVision`, run after recording, merged with the
  pose result into one on-device result;
- **two-end calibration** from tapped stump bases and crease ends (`PitchCalibration`): homography,
  then a full camera refined over every tap, with an optional Core Motion gravity prior;
- **length** for every ball with a bounce, mapped to the contract's length zones with a confidence
  that falls near zone edges and is capped at 0.8; everything else is "not measurable" with a
  reason;
- contract **1.2** (additive): `ball.lengthM`, `calibration.extraImagePoints`, method
  `TAP_STUMPS_BOTH_ENDS`, warnings `BOUNCE_NOT_FOUND`, `BALL_OUT_OF_FRAME`, `STUMPS_NOT_VISIBLE`.

**Results on the founder's clip** (ML.md §1b has the table): the Swift engine confirmed the same
7 deliveries the prototype found (automatically; the prototype needed an eye check), found the
bounce on 6 of 7 (the prototype's re-run 4, its documented run 5), on the same frames, and gives
the same lengths as the prototype through the prototype's camera (within 0.12 m). The two-end
calibration gives lengths 0.4–1.6 m shorter than the bowler's-end calibration on every ball.
**Which is right is unknown until the validation day (§7, D5): nothing about real length accuracy
can be claimed yet.**

In the app since Cycle 2 #1 (Theo): the tap-to-calibrate step after recording and the length
strip for length-only results (DESIGN.md "Calibration", "Length strip").

Not done yet (next PRs):
- **Line** (phase 2) and **coarse line zones (D4)**: the tracker already has the lateral position;
  it is not reported until D4 is decided and the validation day measures it.
- **AR / LiDAR calibration** (`ARKIT_LIDAR`, Pro phones): noted, not built.
- **Gravity from the recording:** the calibration accepts it, but nothing records Core Motion yet
  (How-to-record screens).
- **Camera-moved check:** the founder's clip moved between balls; the engine assumes one
  calibration per clip. Re-fitting the near crease per delivery is the follow-up.
- **Speed of the scan:** 95 s for a 283 s clip on a Mac; to be measured on a phone and sped up.
- **Pose from behind the bowler** follows the largest person (often the bowler near the camera);
  the pose part should be limited to the far end when the camera is behind the bowler.

## 10. Decisions needed

| # | Decision | Who | Kenji's recommendation |
|---|---|---|---|
| D1 | **Feature order:** pitch map (length, then line) before speed | Aria, founder | Yes: same foundation, free validation, UI already waiting. **Founder ✅ 2026-10-02** |
| D2 | **Equipment (costs money):** a light stand or tall tripod (2–2.5 m) for behind-bowler tests; a radar gun bought or hired for speed | Founder | Stand now (cheap); radar when #3 starts |
| D3 | **Camera roles:** behind the bowler (raised) is the ball camera; side-on stays the batting camera and adds speed, length and bounce height | Board | Yes |
| D4 | **Line zones:** `MIDDLE` is 10 cm wide, finer than one phone can promise. Use coarse line zones (for example leg side / at the stumps / just outside off / wide) for single-phone results until validation supports stump-level zones | Dev (contract), Maya (honesty) | Coarse zones, with stump-level zones shown only when the measured error allows |
| D5 | **Validation day** at the nets: tape marks on the pitch (ground's permission), a second phone, the founder bowling or a bowling machine; consent for anyone in frame | Founder, Maya | One session covers length, line and bounce height |
| D6 | **Third-party data:** none of the public cricket sets pass our rules; confirm we use only our own clips and synthetic data | Maya | Confirm |
| D7 | **Processing after recording, on device, not live** (a 240 fps live tracker would heat the phone and isn't needed for nets feedback) | Dev | After recording, per delivery. **Founder ✅ 2026-10-02. Revised 2026-10-06 (founder):** live per-ball speed and length while recording in the app ([LIVE_SPEED.md](LIVE_SPEED.md)); the analysis after recording stays authoritative |
| D8 | **Contract 1.2 additions** listed in §6 and [SPEED.md](SPEED.md) §9 | Dev, integrator | Add as optional fields when #1 starts |
