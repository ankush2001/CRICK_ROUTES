# Ball speed: feasibility, design and plan

Owner: Vision Lab (Kenji: prototype and models; Ravi: engine; Nia: evaluation data). State as of
**2026-10-02**: Mac prototype in [`ml/speed/`](../ml/speed/README.md), tried on one clip. **Speed is not
in the app** and stays out until it passes the accuracy plan in §7.

## 1. Short answer

- **Yes, an iPhone at 240 fps can see the ball** from behind the bowler with plain image
  processing (no trained model): all 7 deliveries in the founder's clip were tracked from the
  bowler's hand to the bounce or the batter, 79–118 frames each.
- **Speed can be estimated from that angle, but not yet to the standard we want.** On this clip
  the five deliveries with a visible bounce came out at **86–103 km/h, each with a 95 % range of
  about ±9 to ±14 km/h**. The ship bar we propose is **±5 km/h on 90 % of balls**. Nothing has
  been compared with a radar gun yet, so these are estimates.
- **What limits it** is calibration, not tracking: from a 1.45 m tripod the bounce is seen at a
  shallow angle, so a 0.3° error in the camera's tilt moves the bounce by tens of centimetres.
  Pro phones can measure that tilt better (ARKit with LiDAR); a **side-on camera** avoids the
  problem altogether. §5 has the recommended setups.
- **Ball speed needs a calibrated camera and the ball seen from release to bounce.** Without
  those, the app says "not measurable", never a guess. Two of the seven balls had no bounce we
  could find, so they would show "not measurable" today.

## 2. How it works (approach)

Speed is distance over time. Time is easy: 240 fps gives a frame every 4.2 ms and the video's
own timestamps. Distance is the hard part from behind the bowler, because the ball flies almost
straight away from the lens. The prototype gets it in five steps:

1. **Find deliveries** from motion alone (`motion_scan.py`, `find_deliveries.py`): a 270-px,
   every-8th-frame scan of the whole clip; a delivery is the bowler's last strides at the bottom
   of the picture while the rest of the scene is quiet and the camera is still.
2. **Track the ball** (`track_ball.py`): "brighter than the frame 3 before and 3 after" picks out a
   moving white ball and cancels everything still; a white, round, right-sized filter and a
   constant-velocity tracker keep the one long track that shrinks as it flies away.
3. **Follow it to the bounce** (`extend_track.py`): beyond about 9 m the ball is 4–6 px and faint
   against the pitch, so a weaker detector looks only where physics says the ball must be. After
   the bounce the ball climbs back up the picture: that frame is the bounce.
4. **Calibrate the camera** (`calibrate.py`) from the painted creases at the bowler's end
   (bowling and popping creases 1.22 m apart, return creases 2.64 m apart) and the stumps
   (0.711 m): focal length, camera height, distance behind the stumps and tilt. On this clip:
   focal length 1282 ± 15 px, camera 1.45 m high and 3.1–3.6 m behind the stumps, fit error
   2 px. The far popping crease, predicted 19 m away, lands at the batter's feet, a good check.
5. **Fit the flight** (`speed_fit.py`): release position and velocity, air drag, and a vertical
   acceleration left free (gravity minus spin lift), projected through the camera to match every
   tracked frame, with the bounce pinned to the calibrated pitch. Speed is read at the first
   tracked point, 0.3–0.6 m out of the hand, which is what a radar gun reports as release speed
   (drag costs about 0.5 km/h over that gap).

**A trap we found.** Gravity alone could set the scale (the image path bends by an amount that
depends on distance), so the bounce would not be needed. But a seam-up ball with backspin gets
Magnus lift; the fitted vertical acceleration on this clip was −7.0 to −10.7 m/s² instead of
−9.81. Assuming plain gravity then puts the ball at the wrong distance: with backspin lift (the
usual case for seamers) **the speed comes out too high**, with topspin dip too low. On this clip
the gravity-only answers were off by up to 35 km/h (a unit test shows the bias). Lift may be one
reason published studies found a rival app reading higher than a radar gun ([MARKET.md](MARKET.md), C10). So the bounce,
a point we can locate on the calibrated pitch, is the anchor, and a ball without a found bounce
is "not measurable".

**Independent check.** A second estimate that uses no flight fit at all: the start point from the
ball's size in pixels (range = focal length × 71.5 mm ÷ diameter) and the end point from the
bounce on the pitch. It agrees with the fit to within 3–16 km/h (it reads lower on every ball),
which is consistent with the ranges above and says the ranges are not too generous.

## 3. LiDAR: calibration, not tracking

LiDAR on Pro iPhones reaches about 5 m and samples at about 60 Hz. A bowled ball travels about
0.5 m between LiDAR samples and is beyond 5 m within 0.1 s of release, so **LiDAR cannot track the
ball**. It is still useful for the part that limits accuracy, calibration:

- ARKit with LiDAR finds the pitch surface at the bowler's end (within the 5 m range from a
  tripod 3–4 m behind the stumps) and gives the camera's height above it and its tilt, aligned
  to gravity, in metres;
- ARKit also reports the camera's focal length for its video format.

Speed then comes from the 240 fps video, timed over distances on the calibrated pitch.

## 4. Capture requirements

| Need | Why | Behind-bowler (this clip) |
|---|---|---|
| 240 fps (120 fps minimum, wider range) | 4 ms timing; at 30–60 fps the ball is a long smear and the bounce falls between frames | ✅ 240 fps, 1080p |
| Tripod, not moved during a delivery | The calibration is for one camera position | ✅ still during each ball; the tilt changed between some balls, so each was calibrated on its own |
| Bowler's end creases and stumps in view | Calibration | ✅ |
| The ball in view from the hand to the bounce | The bounce is the anchor | ✅ 5 of 7 |
| Floodlights or daylight, no backlight | A white ball against a bright pitch is faint (it was 10–20 grey levels near the bounce) | ⚠️ night, worked |
| Known ball type (leather or tennis) | Drag and size differ; worth ±3–4 km/h in the error budget if unknown | ❌ not recorded |
| Camera height 2 m or more (proposed) | A steeper view of the bounce makes the tilt error matter less | ❌ 1.45 m |

## 5. Recommended setups

1. **Behind the bowler, raised (fits nets and matches).** Tripod 3–4 m behind the bowler's
   stumps, phone at **2–2.5 m** if possible, portrait or landscape, 240 fps. Same pipeline as the
   prototype. A higher camera sees the bounce at a steeper angle; the calibration error (the
   largest term) shrinks roughly in proportion to the height, so about 1.7 times smaller at
   2.5 m. **Not yet measured.**
2. **Side-on, square of the pitch (best accuracy, already the batting-analysis camera).**
   Landscape, 240 fps, about 12–15 m from the middle of the pitch, both creases in frame. The
   ball crosses the picture instead of flying into it, so each frame gives its position along the
   pitch directly and speed is timed over a known stretch (for example 10 m). We expect a few
   km/h from geometry alone, but that is a calculation, not a measurement, and the prototype does
   not do this angle yet. This is also the
   camera the pose engine wants ([ML.md](ML.md)), so one clip could give both footwork and speed.

Both work on any iPhone that records 240 fps; Pro phones make calibration quicker and better
(§6).

## 6. Pro and non-Pro paths

| Step | iPhone Pro (LiDAR) | Other iPhones |
|---|---|---|
| Focal length | ARKit / AVFoundation camera intrinsics for the recording format | Same (AVFoundation intrinsic matrix delivery), else a per-model table, refined by the crease fit |
| Tilt and roll | ARKit gravity-aligned pose: about 0.1° | Core Motion gravity while on the tripod: about 0.1–0.2° |
| Height and distance to the stumps | LiDAR plane fit of the pitch near the bowler's crease, plus the stumps tap to confirm | User taps the stump bases and the four crease corners (the existing tap-to-calibrate), pitch length 20.12 m |
| Then | Switch from the AR session to a 240 fps capture **without moving the tripod**; the first video frame is checked against the calibration (creases re-fit; if they moved more than a few px, warn "camera moved"). ARKit itself records at 60 fps at most, so it cannot be the recorder | Record at 240 fps |
| Expected accuracy | Best; to be measured (§7) | Close to Pro on a steady tripod; to be measured |

## 7. Accuracy plan (before speed appears in the app)

- **Reference:** a radar gun (sports radar, ±1–2 km/h) behind the bowler, or a bowling machine
  with a known setting checked by the radar. Note: buying or hiring a radar gun or machine time
  costs money, so it needs the founder's yes.
- **Sessions:** at least **30 balls** per setup we want to ship (behind-bowler raised; side-on),
  mixed pace (60–130 km/h) and spin, leather and tennis ball, day and floodlights, on a Pro and a
  non-Pro iPhone. Nia logs each ball's radar reading with its clip time; clips stay outside git
  (register in [ML.md](ML.md)).
- **Metrics:** for each ball, error = our speed − radar; report mean error (bias), the share of
  balls within ±5 km/h, how often the radar value falls inside our 95 % range (it should be about
  95 %), and the share of balls where we said "not measurable".
- **Ship bar (proposed):** within **±5 km/h on at least 90 %** of the balls we give a number for,
  bias under 2 km/h, the range containing the radar value at least 90 % of the time, and "not
  measurable" on no more than 20 % of balls. A setup that misses the bar stays out of the app.
- **Owners' board** reviews the report; Maya checks the wording and the confidence rules.

## 8. How it would appear in the app (after validation; no UI change now)

- Per delivery: **"91 km/h"** with the range under it, **"80–102 km/h"**, and a confidence badge:
  **High** when the 95 % half-width is 5 km/h or less, **Medium** up to 10 km/h. Wider than
  10 km/h: no number, just **"Speed not measurable"**, with the reason ("no bounce seen",
  "camera not calibrated", "frame rate under 120 fps", "camera moved").
- Session summary: fastest and median speed over measured balls only, with the count ("median
  94 km/h over 5 of 7 balls").
- Calibration flow: Pro: "Point at the stumps" (AR, a few seconds); other phones: tap the stumps
  and crease corners. Both end with "Don't move the phone now".
- Honesty: `source` is `ESTIMATED` until the accuracy report is in; the "How accurate is this?"
  sheet shows the measured numbers from §7.

## 9. Contract fields

Already in the contract (1.1, no change needed to start):

| Field | Use |
|---|---|
| `engine.capabilities` contains `BALL_SPEED` | Only when the engine really measures it |
| `deliveries[].ball.speedKph` (`MeasuredNumber`: value, confidence, source) | Release speed; confidence from the 95 % half-width (for example 1.0 at ±2 km/h falling to 0.3 at ±10 km/h, under 0.3 = left out) |
| `deliveries[].timing.release`, `timing.bounce` | First tracked frame and the bounce frame |
| `deliveries[].ball.pitch` | The bounce point on the calibrated pitch (a by-product) |
| `input.fps`, `input.cameraPosition`, `input.calibration` | Gate: under 120 fps or no calibration means no speed |
| Warnings `NO_CALIBRATION`, `LOW_FPS`, `CAMERA_MOVING`, `BALL_NOT_DETECTED` | The "not measurable" reasons |

Proposed for a **1.2** minor bump (optional fields only; a shared-file change for the integrator
and the board):

- `deliveries[].ball.speedRangeKph`: `{ "low": number, "high": number, "level": 0.95 }`, so the app
  can show the range, not just a confidence;
- `deliveries[].ball.speedMethod`: `BOUNCE_ANCHORED` (behind the bowler) or `SIDE_ON_TIMED`;
- `input.calibration.method`: add `ARKIT_LIDAR` and `TAP_CREASES` (the 4-crease-corner tap) to
  the existing `TAP_4PT` and `AUTO_STUMPS`, and an optional `cameraHeightM` and `tiltDeg`;
- `input.ballType`: `LEATHER`, `TENNIS`, `OTHER` (drag and size);
- warning `BOUNCE_NOT_FOUND`.

## 10. Phased plan

| Phase | What | Who | Effort |
|---|---|---|---|
| 0 (done) | This prototype and design; 7 of 7 deliveries tracked on the founder's clip | Kenji | — |
| 1 | Accuracy session 1: radar gun, 30+ balls, behind-bowler at 1.5 m and at 2+ m, side-on; add side-on timing and the far-stumps tap to the prototype; report against §7 | Kenji, Nia (+ founder at the nets) | 1 week of work + one session; radar cost needs a yes |
| 2 | Board decision: which setups clear the bar | Owners' board, founder | — |
| 3 | On-device engine: Swift port of tracking and the fit (vImage / Metal for the difference images, 240 fps decode with AVAssetReader on short windows only), behind `AnalyticsEngine`, `BALL_SPEED` capability; synthetic-flight unit tests and golden fixtures | Ravi, Kenji | 2–3 weeks |
| 4 | Calibration UI: Pro AR flow and the tap flow, "don't move the phone", camera-moved check | Mei, Theo (UI), Ravi | 1–2 weeks |
| 5 | Contract 1.2 fields, results UI (range, badge, "not measurable"), "How accurate is this?" numbers | Integrator, Mei, Ivy, Maya review | 1 week |
| 6 | Accuracy session 2 on the shipped engine (Pro and non-Pro); remove "beta" only if it clears the bar | Nia, Quinn | 1 session + 2 days |

## 11. Results on the founder's clip (2026-09-30, `ses_1790779986_fb09.mov`)

Clip: HEVC, 1080 × 1920 portrait, 240 fps (239.9), 283 s, tripod behind the bowler's stumps,
floodlights. It looks like a match or match practice (a non-striker, a keeper and fielders), not
nets. Processing used only downscaled scans and 2–3 s cropped windows; the full clip was never
decoded at full resolution.

**Deliveries: 7 found, against the founder's "about 6".** The motion scan gave 13 candidates;
ball tracking confirmed 7 and rejected 6 (people walking past the phone, the camera being set up,
throws in the outfield). Founder: please confirm the count; if there were 6, one of these is not a
delivery (all 7 have a ball track from the bowler's hand towards the batter, so we think 7 is
right).

| # | Ball out of the hand (clip time) | Bounce | Frames tracked | Speed (95 % range) | Bounce from the batter's stumps | Size-and-bounce check | Spin lift (vertical accel.) |
|---|---|---|---|---|---|---|---|
| d1 | 56.59 s | 57.04 s | 107 | **87 km/h** (77–96) | 8.3 m | 83 km/h | −7.0 m/s² |
| d2 | 99.44 s | 99.83 s | 91 | **91 km/h** (81–102) | 9.5 m | 86 km/h | −8.3 m/s² |
| d3 | 141.38 s | 141.84 s | 99 | **89 km/h** (79–100) | 8.4 m | 79 km/h | −8.5 m/s² |
| d4 | 181.53 s | not found | 79 | **not measurable** | – | – | – |
| d5 | 212.05 s | 212.43 s | 85 | **95 km/h** (83–106) | 9.9 m | 79 km/h | −10.7 m/s² |
| d6 | 247.05 s | 247.45 s | 90 | **103 km/h** (89–117) | 8.2 m | 91 km/h | −10.1 m/s² |
| d7 | 273.67 s | not found | 118 | **not measurable** | – | – | – |

- **Ball tracking: yes, on every delivery.** Track fit error 0.5–0.9 px. The release point comes
  out 2.0–2.1 m high and 0.8–1.4 m in front of the bowling crease, 0.6–1.0 m to the left of the
  stumps (over the wicket), which is where a bowler releases. That is a sanity check the fit
  was not told about.
- **d4 and d7:** tracked to 16 m but no bounce found (full balls into the batter, or the bounce
  hidden by him). Gravity-only fits would say about 101 and 105 km/h, but §2 explains why we don't
  trust those, so the app would say "not measurable".
- **Error budget (typical ball, km/h, 95 %):** calibration (tilt and focal length) 8–13, ball type
  unknown 3–4, fit noise 2.5–3, bounce frame ±1 frame 1.5–2, start of track under 1. Calibration
  dominates, which is why §5 and §6 focus on it.
- Samples (blurred background, nobody identifiable): `ml/speed/samples/delivery_d2.jpg`,
  `delivery_d6.jpg`, `delivery_d7.jpg`.

## 12. Decisions needed

1. **Radar gun or bowling-machine session** (costs money): founder's yes to buy or hire one for
   phase 1.
2. **Which setup to build first:** side-on (best accuracy, same camera as batting analysis) or
   behind-bowler raised (what rivals use, works in matches). Kenji's recommendation: test both in
   phase 1, build side-on first if it clears the bar.
3. **Ship bar:** confirm ±5 km/h on 90 % of balls (plus the range-coverage and "not measurable"
   rules in §7).
4. **Contract 1.2** optional fields (§9): owners' board and the integrator.
5. **People in the founder's clips:** this clip shows other players (it looks like a match). The
   register records the founder's consent for his own recordings; Maya to confirm whether clips
   with other identifiable players can be used for evaluation (samples are blurred; clips never
   leave the founder's machine).
