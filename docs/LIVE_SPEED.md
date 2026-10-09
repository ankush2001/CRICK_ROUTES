# Live mode: ball speed and length after each ball (beta)

Owner: Vision Lab (Ravi: engine and pipeline; Kenji: tracker and fit; Tara: capture UX). State as
of **2026-10-06**. Founder request the same day: *ball speed should show after each ball when we
are doing live recording; map it correctly; improve accuracy; integrate it properly.* This
revises decision **D7** ("process after recording, not live", docs/BALL_TRACKING.md §10): live
per-ball results are now wanted, and **the full analysis after recording stays authoritative**.
Background: [SPEED.md](SPEED.md) (the fit and its ranges), [BALL_TRACKING.md](BALL_TRACKING.md)
(the tracker), [HOW_TO_RECORD.md](HOW_TO_RECORD.md) (the setup).

## 1. What the player sees

1. New analysis › goal **Speed** or **Pitch map** (behind the bowler) › pick the ball (**Leather**,
   **Tennis** or **Not sure**) › Video › **Live mode (beta)**.
2. The camera opens at the best high-frame-rate format the phone has (240 fps on every iPhone
   since the XS; the chip says the real rate, for example "1080p · 240 fps").
3. **Calibrate first.** "Calibrate" freezes the picture; the six taps are the same screen as after
   recording (both stumps, four crease ends) and the engine's own check. The phone's tilt (Core
   Motion gravity) is saved with the taps. Then: **"Don't move the phone."** If the calibration
   puts the phone under about 1.8 m: "Raise the phone if you can".
4. Record. After each ball, about a second after it bounces, a large card:
   **"Ball 4 · ≈ 112 km/h · 104–120 · Beta"** with the length zone ("Good length"), a haptic tap and,
   if turned on, a voice: "Ball four, about one hundred and twelve". Underneath: the last few
   balls, the median and the fastest. A ball with no speed says why and the fix, for example
   "Bounce not seen: raise the phone".
5. If the phone is knocked: **"Phone moved: recalibrate"**, live results pause, recording carries on.
   "Recalibrate" freezes a frame and repeats the taps without stopping the recording.
6. If the phone gets hot: a heat chip. Warm (`serious`): live results for every other ball.
   Hot (`critical`): live results stop, recording carries on.
7. Stop. The full analysis runs as today (pose, every ball, every calibration segment) and is the
   result that is kept. Where it disagrees with what was shown live by more than the live range,
   the ball says **"updated after full analysis"**. The live numbers are kept next to the session
   for evaluation.

## 2. Pipeline

```
Camera: AVCaptureVideoDataOutput, 420f (YUV), best HFR format, no audio
  capture queue, every frame (our work ≤ ~0.3 ms; the recording never waits for analysis):
    ├─ AVAssetWriter (HEVC, the camera's recommended settings): the whole recording
    └─ LiveFrameTap (CRBallVision)
         ├─ every 8th frame: a 270-px-wide grey scan frame              → pipeline
         └─ only while armed: a byte copy of the flight region (Y + CbCr) → pipeline (bounded)
  analysis queue (LiveBallPipeline, utility QoS), per batch of pending frames:
    1. scan frame → BallDeliveryScan (the post-analysis scan, unchanged) → live trigger:
       the bowler's last strides at the bottom of the picture, the rest quiet, the phone still → arm
    2. crops → upright max(R,G,B) / spread frames (BT.709 from YUV), in parallel
       → BallDetector (unchanged, streaming: frames t−3, t, t+3) → detections
    3. every 12 frames: BallTracker.ball + the post-analysis confirmation rules; once the
       ball's track has ended: its bounce, or BallExtender (unchanged) fed from a 48-frame
       ring and then live frames
    4. bounce → BallAnalysis.measure (length zone + BallSpeed fit with the ball type) → LiveBallResult
  main actor: HUD card, haptic, optional voice; results kept for reconciliation
```

Everything after the copy is the post-analysis code, called on frames from memory instead of
from the file (`CREngines/LiveDeliveryDetector.swift`). Only the trigger is new: the post-analysis
judges 0.5 s windows of the scan after the fact; live mode arms on the first scan frame with the
bowler at the bottom of the picture and stays armed until 1.5 s after the strides stop (the
post-analysis's own tail), at most 4 s.

**Capture settings.** 4:2:0 full range (what the encoder takes and the tap reads), late frames
kept rather than dropped, **video stabilisation off** (it would shift the picture against the
taps), the recording's orientation taken from gravity when it starts, so the file, the copies and
the gravity prior agree. The format chip shows the real rate the camera was set to.

**Memory is bounded.** The flight region on the founder's clip is 1080 × 691 px: about 1.1 MB a
frame as YUV, 1.5 MB converted. Pending copies are capped at 0.5 s (120 frames); converted frames
are kept for 48 frames (the extender starts up to ~25 frames behind the newest). Worst case about
250 MB, normally far less. If the analysis falls 0.5 s behind, that delivery's window is dropped
and the HUD says it **will be measured after recording**; the recording is never touched.

## 3. Latency

Target: the card **1–3 s after the bounce**. The bounce is confirmed by three rising points after
it (about 15 ms at 240 fps) or when the extender stops; the fit with its error budget takes
~25 ms on an M1. So the floor is well under a second; what matters is whether the analysis keeps
up with 240 fps while armed. Measured numbers: §9.

## 4. Thermal and battery

The cost of 240 fps is mostly the camera and the HEVC encoder, which the Camera app pays too. Our
extra work: the scan (about 30 small frames a second, always) and, only while armed (about 2–4 s
per delivery, so 5–10 % of a net session), the conversion and detector on the flight region.
Policy (`LiveThermalPolicy`, from `ProcessInfo.thermalState`):

| State | Live analysis | Shown |
|---|---|---|
| nominal, fair | every ball | heat chip hidden (fair: "Warm") |
| serious | every other delivery; the HUD stops animating | amber chip: "Phone is warm: live results for every other ball" |
| critical | off (no scan, no copies); recording continues | red chip: "Phone is hot: live results paused. Recording continues" |

The setup text says it plainly: **phones get hot recording 240 fps in the sun**; shade the phone,
take it out of its case, and stop between spells. Battery use is not measured yet (§8, T6).

## 5. Live vs post-analysis

| | Live | After recording (authoritative) |
|---|---|---|
| Frames | the flight region, from memory, converted from the camera's YUV | the file, decoded by AVAssetReader |
| Deliveries | found from the scan as they happen | the scan over the whole clip, plus pose |
| Calibration | the one in force (the latest taps) | every **calibration segment**, each ball with the one in force when it was bowled |
| Output | `LiveBallResult` (app-side) | the contract result (unchanged, 1.3) |

**Reconciliation** (`LiveReconciliation`): live balls are matched to the post-analysis deliveries
by release time (within 0.25 s). A speed outside the live range, a speed that became "not
measurable" (or the other way round), or a different length zone marks the ball "updated after
full analysis". A live ball with no match says "not confirmed by the full analysis". The live
log (results, segments, fps, dropped frames, reconciliation) is saved under `Live/<session>.json`
for evaluation; **no contract change**: nothing in the result needs the live numbers.

**Calibration segments.** `AnalysisContext.calibrationSegments` (start time, the taps, the gravity
or none) tells the post-analysis which stretch belongs to which calibration. A stretch after the
phone moved and before a recalibration has none, and the result says so (`CAMERA_MOVING`: "the
phone moved, so balls between 1:20 and 1:45 weren't measured").

## 6. Accuracy work in this release

1. **Ball type** (setup picker). The fit uses that ball's drag and radius; the "ball type" term in
   the range becomes the drag uncertainty of the known ball (±20 % of its drag) instead of
   leather-vs-tennis, so the range narrows when the player says which ball it is.
2. **Gravity at calibration.** The phone's gravity vector at the moment of the taps, in the
   picture's axes, constrains tilt and roll in `PitchCalibration.fit` (0.15°). If adding it makes
   the taps fit worse by more than 1 px, it is dropped (the camera and motion sensor may not be
   perfectly aligned; checked on the device, §8 T4).
3. **Calibration segments** when the phone moves (above): balls are never measured with a stale
   calibration.
4. **"Raise the phone"** when the calibration puts the camera under about 1.8 m (the calibration
   error, the largest term, shrinks roughly with height; SPEED.md §5).

**Next for accuracy** (not in this PR): the radar session that lifts "Beta" (SPEED.md §15, needs
the founder's yes: it costs money); side-on speed (SPEED.md §14); AR/LiDAR calibration on Pro
phones; checking the first recorded frames against the taps ("camera moved" from the picture, not
only the motion sensor); the camera's own intrinsics (focal length) at 240 fps; per-delivery
re-fit of the near crease; a contract field for the ball type (`input.ballType`, SPEED.md §9).

## 7. Failure modes

| What happens | What the player sees |
|---|---|
| No calibration (skipped) | "Calibrate to see speed after each ball"; recording works; the analysis after says "Pitch not calibrated" |
| Phone moved | "Phone moved: recalibrate"; no live results until recalibrated; that stretch isn't measured afterwards either |
| Analysis falls behind / memory | "Live check skipped that ball: it will be measured after recording" |
| Warm / hot | heat chip (§4) |
| Someone walks past, a throw from the field | the tracker's checks reject it: nothing shown (as after recording) |
| No bounce seen (full ball, yorker, batter in the way) | "Ball 5 · Speed not measurable · Bounce not seen: raise the phone" |
| Range too wide | "Range too wide: raise the phone and tap carefully" |
| Two balls within ~3 s (a machine on rapid feed) | the second may be missed live; the full analysis still finds it |
| Under 120 fps (format not available) | the fps chip is red; live results off; "Record at 240 fps" |
| A call, the app sent to the background, storage full | the recording stops and is kept up to that point (iOS stops the camera in the background) |
| Frames dropped by the camera | counted and kept in the live log; the analysis uses the file's own timestamps |

## 8. What the simulator can't test (the founder's phone can)

The camera, 240 fps capture and AVAssetWriter at 240 fps, the real latency on a phone, heat and
battery, Core Motion (tilt, the phone-moved guard), haptics, the voice with the silent switch,
VoiceOver, sunlight readability, memory pressure. On the Mac: the **replay harness** streams the
founder's clip through the same tap and pipeline at real-time pacing (§9), and unit tests cover
the ring buffer, the trigger, the phone-moved detector (fake motion), the thermal policy,
reconciliation and the HUD and VoiceOver words; one UI test shows the HUD from a seeded stream.

### Founder's on-device test (a net session)

Set up: a tall tripod or light stand **3–4 m behind the bowler's stumps, 2–2.5 m high**, in line
with middle stump, both sets of stumps and creases in view, weighted down. Bring a second phone
or a notebook for the notes below. Install the build from this PR (`make run-device`).

- **T1 Setup.** New analysis › Speed › ball type › Video › Live mode (beta). Note the fps chip
  (expect 240) and the format. Tap Calibrate, do the six taps, Use. Note whether "Raise the phone"
  appeared and the height it gave (expected about your stand's height).
- **T2 Per-ball results.** Record 2 overs (12 balls) of pace. For each ball note: did a card appear;
  roughly how long after the bounce (count "one-thousand-one"); the speed, range and length zone;
  any "not measurable" and its reason. Target: a card within 1–3 s for most balls with a visible bounce.
- **T3 Stop and compare.** Stop. Wait for the full analysis. On the result, note the balls marked
  "updated after full analysis" (how many, by how much). Screenshot the Speed card.
- **T4 Gravity.** Was there a "tilt not used" note after calibrating? (It means the motion sensor
  and the taps disagreed; tell Vision Lab.)
- **T5 Phone moved.** During a third over, nudge the tripod. Expect "Phone moved: recalibrate"
  within about a second and no live results until you recalibrate. Recalibrate (recording keeps
  going) and bowl a few more. After stopping, the balls between the nudge and the recalibration
  should say the phone moved.
- **T6 Heat and battery.** Note the battery % before and after 20 minutes of live recording, the
  heat chip's colour over time, and whether the phone felt hot. In sun if possible.
- **T7 Voice and accessibility.** Turn the voice on; check it speaks after each ball; flip the
  silent switch: it should stop. Try landscape, then portrait. Set the largest text size: the card
  must still be readable. Check the card in direct sunlight.
- **T8 Send back** the session's live log (Me › Settings › My videos keeps the video; the live
  log sits next to it) only if you're happy to: nothing leaves the phone otherwise.

## 9. Results on the Mac (replay harness)

Filled in below from `CRBallVisionTests/LiveReplayTests` (local only; the clip is never committed):

    CR_FOUNDER_CLIP=/path/ses_1790779986_fb09.mov swift test -c release -Xswiftc -enable-testing \
        --scratch-path <build>/pkg-release --filter LiveReplay

**Founder's clip, whole 283 s at real-time pacing** (`CR_LIVE_REPLAY_FULL=1`, Apple M1, release
build, 2026-10-06), recalibrating 5 s before each delivery as a player would after the phone moved
(it moved between balls in this clip):

| Ball | Live (km/h, 95 % range) | Offline engine | Live − offline | Length live / offline | Armed before release | Bounce → result |
|---|---|---|---|---|---|---|
| d1 | 94.1 (85.5–102.7) | 94.1 (85.5–102.7) | 0.0 | 6.91 / 6.91 m | 0.76 s | 86 ms |
| d2 | 97.2 (88.7–105.6) | 97.1 (88.6–105.6) | +0.1 | 8.53 / 8.52 m | 0.30 s | 69 ms |
| d3 | 97.3 (87.9–106.7) | 97.3 (87.9–106.8) | 0.0 | 6.83 / 6.83 m | 0.76 s | 85 ms |
| d4 | 93.8 (85.8–101.8) | 93.8 (85.8–101.8) | 0.0 | 6.99 / 6.99 m | 2.00 s | 70 ms |
| d5 | 98.4 (89.9–106.9) | 98.2 (89.7–106.7) | +0.2 | 9.41 / 9.41 m | 2.80 s | 80 ms |
| d6 | 105.5 (96.8–114.3) | 105.5 (96.8–114.3) | 0.0 | 7.81 / 7.81 m | 0.32 s | 73 ms |
| d7 | not measurable (no bounce seen) | not measurable (no bounce) | – | – | 0.30 s | – |

- **Live = offline**: the same 7 balls, the same release and bounce frames, speeds within
  0.2 km/h (the camera's YUV vs the decoder's RGB moves a pixel here and there), lengths within 1 cm.
- **Latency: 69–86 ms from the bounce to the result** (median 76 ms), far inside the 1–3 s target.
  Of that, about 40–55 ms is video the extender needs after the bounce; the rest is the fit.
- **Kept up**: 0 deliveries dropped; at most 16 camera copies waiting (67 ms); the analysis queue
  was busy 67 s of the 283 s, with 11,227 frames (16.5 % of the clip) analysed while armed.
- **False triggers**: the scan armed 23 times for 7 balls (people walking past, the bowler walking
  back); the tracker's checks rejected all 16: **no false ball shown**.
- The release always came after arming (0.30–2.80 s), so no pre-recording buffer is needed on this
  clip. Not ground truth: no radar gun yet (SPEED.md §15). The phone is not an M1: T2 measures it.
