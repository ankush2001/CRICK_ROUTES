# ML: what the Vision Lab measures, how sure it is, and what data it uses

Owner: Vision Lab (Ravi: engine; Nia: data, evaluation set and this register). State as of **2026-09-30**, pose engine phase 1 (stream N).

**Update 2026-10-02 (engine v0.2.0, contract 1.2):** for clips filmed from behind the bowler at
120+ fps with a both-ends calibration, the engine now also tracks the ball and measures **length
only** (§1b). Line and speed are not measured. Length is not validated against ground truth yet.

**Short version:** the on-device engine measures the batter's body movement, not the ball. It has
not yet been checked against labelled clips, so it is labelled "On-device (beta)" and no confidence it
reports goes above 0.8 until the evaluation set says otherwise. Since 2026-10-01 it is the default for
your own videos on a real iPhone (founder decision: the simulated engine ignored the video and showed
example deliveries, which misled). The simulator and test launches still default to the simulated engine.

## 1. What's measured, and how

The on-device engine (`ondevice-pose`, v0.1.0) runs Apple Vision's `VNDetectHumanBodyPoseRequest`
on the user's own video, on the phone. Nothing is uploaded.

| Step | Where | What it does |
|---|---|---|
| Frame reading | `CRPoseVision/VisionPoseSource` (Apple-only target) | `AVAssetReader` decodes the video; about 15 frames a second are sampled (≈2,700 pose detections for a 3-minute clip). Portrait video is turned upright first. |
| Pose | same | Vision returns up to 19 joints per person, each with its own confidence. Joints below 0.3 are treated as not seen. |
| Everything else | `CREngines/Pose*` (pure Swift, Foundation only) | Batter tracking, smoothing, delivery segmentation, metrics, confidence and the contract result. Unit-tested with synthetic keypoint sequences. |

**Following the batter.** The largest confident person in each frame gives the batter's usual
spot (median position). In every frame the engine then follows the person nearest that spot, so a
bowler running past or a keeper further back is ignored. Gaps of up to 2 frames are filled by
interpolation; each landmark is smoothed with a 3-frame median then a 3-frame average. All
distances are measured in the batter's own body units (leg length = hip → knee → ankle; torso =
neck → hip centre), so camera distance doesn't matter.

**Delivery segmentation.** Body activity = the average speed of head, wrists and ankles, in leg
lengths per second. A delivery is a still stance (activity below 0.45 for at least 0.6 s)
followed within 1.5 s by a burst (activity above 1.0). The first movement starts where the stance
ends (the *onset*); the *shot moment* is the fastest-hands frame within 1.5 s of the onset; the
response ends when the batter is still again. Playback covers 2 s before the onset to 0.8 s after
the response, never overlapping the next ball.

| Contract field | Measured as | Needs |
|---|---|---|
| `movement.initial` (FORWARD / BACK / NONE) | From the stance position (last 0.4 s), which foot first moves 0.12 leg lengths along the pitch: the front foot towards the bowler = FORWARD; either foot away from the bowler = BACK; both feet within 0.05 = NONE; anything in between = not measurable. | Side-on camera. The bowler's side comes from the camera position the user gave (off side: a right-hander's bowler is image-right; leg side: image-left; mirrored for left-handers). With no position given, it's guessed from which way the head leans in the stance (lower confidence). From behind the batter or bowler it's **not measurable**: forward and back run into the picture. |
| `movement.frontFootStrideLegLengths` (new in contract 1.1) | The front foot's largest move towards the bowler, in the batter's leg lengths. Forward movements only. | As above. |
| `movement.frontFootStrideM` | The same stride mapped to metres through the pitch calibration (tap-to-calibrate homography). | A calibration. Otherwise omitted. Ankles sit slightly above the ground plane, so this is an estimate. |
| `movement.headStability` (0–1) | How far the head moved **relative to the hips** from the onset to the shot moment: 0 torso lengths = 1, 0.5 or more = 0. Stepping into the shot doesn't count; swaying, dipping or falling away does. | Head and hips visible. Any camera position. |
| `movement.balanceAtContact` (0–1) | Over 0.3 s from the shot moment: how far the upper body's centre (between neck and hips) is outside the feet along the image's x axis. Over the feet = 1; 0.3 leg lengths or more outside = 0. Without ball tracking, the fastest-hands moment stands in for contact. | Feet, hips and neck visible. |
| Session `metrics[]` | `pose_forward_first_movement_share`, `pose_front_foot_stride_leg_lengths` (median), `pose_head_stability` (median), `pose_balance` (median). Each has a sample size (deliveries measured), a confidence (their mean) and evidence delivery ids. | — |

**Not measurable (left out, as the contract designs):** where the ball pitched, line and length,
ball speed, release and bounce times, contact timing, point and quality, shot type and direction,
runs and dismissals, and `headOverBall`. The engine declares only `POSE` and
`DELIVERY_SEGMENTATION`; every result carries a `BALL_NOT_DETECTED` warning saying so. In the app
the pitch map shows "Pitch map unavailable" and ball-based skills (footwork-to-length, shot
selection, contact, attack, scoring zones) show as not measurable; head stability and balance are
scored from the pose values. `engine.isSimulated` is `false` because nothing is invented; every
value's `source` is `ESTIMATED` (inferred by a model), never `MEASURED`.

**Result status.** No batter found (in under 5% of frames, or legs never seen) → `FAILED` /
`NO_BATTER_DETECTED`. A batter but no stance-then-shot → `FAILED` / `NO_DELIVERIES_DETECTED`. An
unreadable file → `CORRUPT_VIDEO`; Vision failing on every frame → `PROCESSING_ERROR`. Fewer than
12 deliveries → `INSUFFICIENT_DATA`. Mean confidence under 0.45 → `LOW_CONFIDENCE`. Otherwise
`PARTIALLY_ANALYZED` (the ball is never tracked).

## 1b. Ball tracking and length (pitch map, phase 0 + 1; engine v0.2.0, contract 1.2)

Founder decisions D1 (pitch map before speed, length first) and D7 (process after recording, not
live), 2026-10-02. Design and research: [BALL_TRACKING.md](BALL_TRACKING.md).

The on-device engine (`OnDeviceAnalyticsEngine`, still id `ondevice-pose` so the app's
"On-device (beta)" label is unchanged) runs the pose analysis above and, **only** when the clip
was filmed **from behind the bowler** at **120 fps or more** with a **`TAP_STUMPS_BOTH_ENDS`
calibration**, the ball tracker. Both results are merged into one contract result.

| Step | Where | What it does |
|---|---|---|
| Frame reading | `CRBallVision/AVBallFrameSource` (Apple-only) | `AVAssetReader`, after recording. The whole clip once as 270-px greyscale (every 8th frame, 4×4 block averages); then only 2 s full-resolution windows, cropped to where the ball can fly, as V = max(R, G, B) and spread = max − min. Portrait clips are turned upright. |
| Calibration | `CREngines/PitchCalibration` | The six pitch points (stump bases and popping-crease ends at both ends, plus the stump tops if tapped) → a ground-plane homography (normalised DLT) → camera (focal length, tilt, height, position) by decomposition, refined by Levenberg–Marquardt over every tap. An optional Core Motion gravity vector pins tilt and roll (σ 0.15°); nothing records it yet. Rejected when the taps don't fit a camera behind the bowler, or fit worse than 8 px. |
| Delivery scan | `CREngines/BallDeliveryScan` | Port of `find_deliveries.py`: the bowler's strides at the bottom of the picture, the rest quiet, the phone still. Camera shift by normalised block matching (the prototype used phase correlation). |
| Ball detection and tracking | `CREngines/BallDetector`, `BallTracker` | Port of `track_ball.py`: brighter than both frames 3 either side, white, round, right-sized blobs, greedy constant-velocity tracks; the ball is the long track that shrinks. |
| Confirmation (new) | `BallAnalysis.rejection` | The prototype confirmed candidates by eye. Here a track must start 9 px or more across, head within 30° of the batter's stumps, and come from a quiet scene (8 blobs a frame or fewer). |
| Bounce | `BallExtender` | Port of `extend_track.py`: a weak detector in a small window around the predicted position, then the lowest point in the picture followed by three points that climb back up. The prediction is a quadratic in time over the last 20 image positions (the prototype used a 3-D physics fit). A bounce already inside the main track is found too. |
| Length | `PitchCalibration.lengthFromBatterStumps` | The bounce pixel's ray meets the plane one ball radius (3.6 cm) above the pitch; length = 20.12 m − that point's distance from the bowler's stumps. |

**Contract (1.2, additive):** `deliveries[].ball.lengthM` (`MeasuredNumber`, `ESTIMATED`), the
release and bounce times in `timing`, capability `PITCH_LOCATION` in the result only when the
tracker ran, and per-ball reasons as warnings: `BOUNCE_NOT_FOUND`, `BALL_OUT_OF_FRAME`,
`STUMPS_NOT_VISIBLE` (taps unusable, or the calibration too uncertain where that ball bounced),
plus `NO_CALIBRATION` and `LOW_FPS` when the tracker didn't run. `ball.pitch` (line) and
`speedKph` stay empty: **line and speed are not measurable yet.** Session metrics
`ball_length_m_median` and `ball_length_measured_share` carry their sample sizes.

**Confidence (length).** σ = √(bounce pixel ±1 px² + half the last frame's travel² + the
calibration's covariance propagated to the length² + 0.10 m model²). Confidence is the smaller of
(a) 1.0 at σ ≤ 0.15 m falling to 0.3 at σ = 1.0 m and (b) the chance the ball is in the length
zone it falls in (pace or spin zones from `contract/config`), **capped at 0.75** (Medium, never High) until the
validation day (`BallThresholds.unvalidatedLengthCap`). Under 0.3 the length is left out.
Every number is in `BallThresholds`.

**Not measurable, and why (each says so in a warning):** no bounce seen (full balls, yorkers, the
batter in the way); the ball left the picture; no both-ends calibration; under 120 fps; side-on
or behind-the-batter clips (pose only, as before); a calibration too uncertain at the bounce.

### Swift vs Python on the founder's clip (2026-10-02)

`ses_1790779986_fb09.mov`, 240 fps, 283 s, behind the bowler at 1.45 m, floodlights (never
committed). The prototype was re-run the same day; the Swift engine ran in a local-only test
(`CRBallVisionTests/FounderClipTests`, `CR_FOUNDER_CLIP=…`). Each ball has its own calibration
(the tilt changed between balls). Both-ends taps: near end from the snapped crease lines of
`ml/speed/setups.json`, far end tapped by eye on 6× crops (`ml/ball/founder_clip_reference.json`).

| | Python prototype | Swift engine |
|---|---|---|
| Motion candidates | 13 | 13 (a different set: the scan differs in detail) |
| Confirmed deliveries | 7, **by eye** | **7, automatically, the same 7, no extras**; release frames identical |
| Bounces found | 4 on re-run (d2, d3, d5, d6); 5 documented in SPEED.md (also d1) | **6**: d1–d6. d4 is new: checked by eye on difference images, the ball does come down and climb back at the found point. d7: none (both) |
| Bounce frame and pixel, where both found | — | same frame on d2, d3, d6; d5 one frame (4 ms) earlier; within 1.2 px (the port removes a 1 px offset the prototype's OpenCV opening adds) |
| Length, prototype's camera (bowler's end only) | d2 9.5, d3 8.4, d5 9.9, d6 8.2 m (d1 8.3 documented) | Swift bounces through the same camera: 9.39, 8.38, 9.78, 8.20 m (d1 8.17): **within 0.12 m** |
| Length, both-ends calibration (Swift) | — | d1 6.91, d2 8.52, d3 6.83, d4 6.99, d5 9.41, d6 7.81 m; σ 0.27–0.61 m; confidence 0.51–0.80 |

So the **tracker is a faithful port** (same balls, same bounce frames, the same lengths through
the same camera), and it finds two bounces the prototype missed. The **two calibrations disagree
by 0.4–1.6 m** (both-ends gives shorter lengths on every ball). That is exactly the uncertainty
BALL_TRACKING.md §4.1 predicts at a 1.45 m camera height, and we **cannot say which is right
without ground truth**: real length accuracy needs the validation day (tape marks every metre, a
second phone at the landing area; BALL_TRACKING.md §7). Until then lengths are `ESTIMATED`,
capped at 0.8, and the app does not show them (see below).

Other findings: decoding the whole clip for the scan took 95 s on the Mac (release build); a
phone will be slower, so the scan is the first thing to speed up. The floodlights flicker at
240 fps (whole frames change by about 10 grey levels frame to frame); the detector copes, the
first camera-shift estimate didn't.

**In the app (Cycle 2 #1):** the tap-to-calibrate screen collects the both-ends taps after a
Pitch map video is recorded or picked (checked with the same fit and 8 px limit), and length-only
results show a **length strip** (docs/DESIGN.md "Calibration" and "Length strip"): each ball's
length with its badge, counts per zone, the median with its sample size, and every unmeasured
ball's reason. Line is still never drawn.

## 2. Confidence rules

Every value has its own confidence, 0–1, rounded to 2 decimals. It is a product of:

| Factor | Rule |
|---|---|
| Joint quality | The detector's mean confidence for the joints used, mapped 0.2 → 0 and 0.8 → 1. |
| Coverage | Share of frames in the window where those joints were seen. |
| Frame count | Frames seen ÷ 6 (÷ 4 for balance's short window), capped at 1. |
| Direction certainty | 1 with a side-on camera position; 0.7 × agreement when guessed from the head. |
| Capture | Tripod or high fps 1; handheld 0.6 (plus a `CAMERA_MOVING` warning); broadcast 0.5. |
| Margin (first movement) | How clearly past the threshold: 0.5–1. Both feet crossing in the same frame: 0.5. |
| Stride | 0.9 × the movement's base; in metres 0.75 ×. |

Then:
- **Floor:** below **0.3** a value is not reported at all ("not measurable"), never shown with a shaky number.
- **Cap:** no value, delivery or session confidence goes above **0.8** until the evaluation set has measured real accuracy (`PoseThresholds.unvalidatedConfidenceCap`).
- **Delivery confidence** = the mean of the segmentation confidence (stance length × burst clarity × joint quality) and the confidences of the values measured.
- The app's skill metrics count a value only at 0.6 or more (`metrics.v1.json`), so many beta values will be shown per ball but left out of skill scores.

Every threshold lives in one struct, `PoseThresholds`, so the evaluation can tune them.

## 3. Known limits

- **Not validated.** The thresholds come from reasoning and synthetic tests, not labelled clips. Until the evaluation set (below) reports per-metric agreement, treat every number as a beta estimate.
- **No ball.** Deliveries are found from the batter's body, so a ball the batter barely moves for (some leaves) can be missed, and a big fidget after a long stance can be counted. Release, bounce and contact times are not known.
- **2-D only.** Side-on: movement across the crease (towards off or leg) is invisible, so `ACROSS` is never reported. From behind: forward and back are invisible. Balance is only judged along the image's x axis.
- **The "shot moment"** is the fastest-hands frame, a stand-in for contact.
- **15 frames a second** is enough to see a stride, not to time a trigger movement finely.
- **One batter.** The person nearest the batter's usual spot is followed; a coach standing close by can confuse it (a `MULTIPLE_BATTERS` warning shows when someone of similar size is often in frame).
- **Speed.** About 2,700 detections for a 3-minute clip; on older phones a long clip can take a minute or more. Not yet measured on the founder's iPhone.
- **Not on the iOS simulator.** The simulator's Vision has no body-pose model ("Missing weights path cnn_human_pose"), so every frame fails and the engine reports `PROCESSING_ERROR` ("Body tracking isn't available"), never numbers. It works in `swift test` on the Mac and should on a real iPhone; the first real-device run is still to do.
- **Checked end to end only on videos without people** (the `make clips` clips and generated movies): the engine runs and honestly reports "no batter". Detection on real batters is what the evaluation set will check.

## 4. Dataset register

Every dataset the Vision Lab uses is listed here before it is used, with its licence. The data
guardrails are in [NEXT.md](NEXT.md) §3: our own recordings, explicit opt-in contributions,
public datasets whose licence permits ML training (and commercial use), and synthetic data only.
**No scraping** of YouTube, broadcast footage or other apps.

| Dataset | Source | Licence / consent | ML training allowed | Commercial use | Used for | Stored | Status |
|---|---|---|---|---|---|---|---|
| Founder's own net recordings | Founder (Ankush), own clips | Founder's consent, 2026-09-30 ([DECISIONS.md](DECISIONS.md)) | Yes | Yes (own footage) | Evaluation set (idea #1) and training | Outside git, on the founder's machine; clips are never committed | ✅ consented |
| Founder's ball-speed clip `ses_1790779986_fb09.mov` (2026-09-30, 283 s, 240 fps, behind the bowler, floodlights) | Founder (Ankush), own recording | Founder's own recording, consented (task brief 2026-10-01). Other players are visible (it looks like a match): Maya to confirm use for evaluation ([SPEED.md](SPEED.md) §12) | Not for training until Maya confirms | Not until confirmed | Ball-speed feasibility prototype (`ml/speed/`, [SPEED.md](SPEED.md)) | Outside git, on the founder's machine (`crick-routes-device-backup/2026-10-01/Videos/`); never committed. Only small blurred-background JPGs in `ml/speed/samples/` | ✅ consented (own recording) |
| Founder's clip `ses_1790779986_fb09.mov`, used again 2026-10-02 | Same as above | As above | No training | — | Swift-vs-Python check of the ball engine (§1b). Only pixel coordinates of taps and the prototype's numbers are in git (`ml/ball/founder_clip_reference.json`); no frames or crops | Outside git | ✅ (Maya still to confirm evaluation use: other players visible) |
| Synthetic ball flights (rendered discs on a flat pitch) | Generated in tests (`BallSynthetic.swift`) | Our own code | Yes | Yes | Unit and end-to-end tests of the ball engine | In git (code only) | ✅ in use |
| Synthetic pose sequences | Generated in tests (`PoseSynthetic.swift`) | Our own code | Yes | Yes | Unit tests and the golden fixture | In git (code only) | ✅ in use |
| Synthetic test videos (no people) | `ios/tools/make_test_clips.sh`, generated movies in tests | Our own code | n/a | n/a | End-to-end "it runs" checks | `$TMPDIR`, never committed | ✅ in use |

## 5. Evaluation set plan (idea #1, next cycle)

Goal: before any accuracy claim, know how often each metric agrees with a person.

1. **Clips.** 20–50 of the founder's own net-session clips (consented, above), filmed side-on from a tripod, a mix of pace and spin, forward and back play. Kept outside git in a folder `make eval` reads (`CR_EVAL_DIR`).
2. **Labels (Nia).** A small labelling view built on the Review Deck: for each delivery, the onset time, the first movement (forward / back / none), front-foot landing, and "head moved: yes / no". Labels are saved as JSON next to the clips, not in git. A second pass by another person on 10 clips measures how much two humans agree (the ceiling for the engine).
3. **Runner (`make eval`, local only).** Runs `PoseAnalyticsEngine` over every clip, matches engine deliveries to labelled ones (onset within 0.5 s), and reports:
   - segmentation: recall and precision of deliveries;
   - first movement: agreement and a confusion table (forward / back / none);
   - stride: mean absolute error in leg lengths (and in metres for calibrated clips);
   - head stability and balance: agreement with the yes / no labels at the 0.75 threshold the skill metrics use;
   - each against confidence bands, to check that high confidence really means more agreement.
   CI never runs it (idea #18 was rejected: real clips stay off GitHub).
4. **Report here** per metric: "agreed with a person on N of M labelled deliveries", with the date and engine version.
5. **Then:** tune `PoseThresholds`; raise the confidence cap only for metrics that clear the bar (proposed: 85% agreement on at least 40 deliveries); metrics below the bar stay "not measurable" in the app; the in-app "How accurate is this?" sheet shows these numbers; the owners' board decides when the "beta" label can go.
