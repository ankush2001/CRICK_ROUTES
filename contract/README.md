# Analysis contract v1.4

> **Current context — 2026-10-12:** This remains the versioned analysis authority. The current Expo app consumes it through `packages/core/` and native adapters in `mobile/modules/cr-analysis/`; original Swift/Kotlin references remain preserved. Validate changes with `make validate` and shared/native tests relevant to the change.

**1.4** (additive, 2026-10-18, Vision Lab, striker crop): `deliveries[].movementGap`
(`BATTER_HIDDEN`, `BATTER_TOO_FAR`, `BATTER_NOT_FOUND`), why a ball has no body-movement
measurements (`movement` is then omitted; never both), and warning `BATTER_NOT_VISIBLE` naming those
balls before the colon. Set by the on-device engine's striker crop (behind the bowler), which marks
frames where the batter is hidden or too small as not visible instead of guessing. Engines on this
contract write `"1.4"`.

**1.3** (additive, 2026-10-06, Camera Lab, Camera Link phase 1): `input.capture` with `source`
(`PHONE`/`IMPORT`), `cameraModel`, `recordedFps` (the true rate), `fileFps` and `lensMode`
(`STANDARD`/`WIDE`/`UNKNOWN`); warning `LENS_NOT_CORRECTED`. When `recordedFps` is set,
`input.fps` equals it; delivery timings stay in file (playback) seconds. `session-machine-lhb`
now carries an Osmo Nano 8× capture. Engines on this contract write `"1.3"`.

**1.3** (additive, 2026-10-06, Vision Lab, ball speed beta): `deliveries[].ball.speedRangeKph`
(`[low, high]` km/h, the 95 % range of `speedKph`), `deliveries[].ball.speedMethod` (`BOUNCE_FIT`
behind the bowler, `SIDE_ON_TIMING` side-on, not built yet) and warning `SPEED_NOT_MEASURABLE` (the
balls named before the colon, or the whole video; the message says why). A non-simulated `speedKph`
always comes with its range; `BALL_SPEED` is in `engine.capabilities` only when a speed was measured.
1.3 is the union of both additive sets (Camera Link capture and ball speed).

**1.2** (additive, 2026-10-02, Vision Lab, pitch map phase 1): `deliveries[].ball.lengthM`, the
bounce's distance from the batter's stumps (= `pitch.y`) for engines that measure length but not
line; calibration method `TAP_STUMPS_BOTH_ENDS` with `calibration.extraImagePoints` (bowling-crease
ends, optional stump tops); warnings `BOUNCE_NOT_FOUND`, `BALL_OUT_OF_FRAME`, `STUMPS_NOT_VISIBLE`.
Older results decode unchanged; unknown enum values in older apps decode as `UNKNOWN`. Line-zone
coarsening for single-phone engines (decision D4) is **not** in 1.2: it comes with the line PR.

**1.1** (additive, 2026-09-30, stream N): `movement.frontFootStrideLegLengths`, the front-foot
stride in the batter's own leg lengths, which a pose-only engine can measure without a pitch
calibration. 1.0 results stay valid and decode unchanged; engines on this contract write `"1.1"`.

The single source of truth between analytics engines and both apps.

## Files

| Path | Purpose |
|---|---|
| `schema/analysis-result.schema.json` | `AnalysisResult` — what any engine returns |
| `schema/zone-config.schema.json` | Length/line threshold config |
| `config/zones.pace.json`, `config/zones.spin.json` | Default thresholds (pace also used for machines) |
| `config/patterns.v1.json` | Focus-area / strength rules evaluated client-side |
| `fixtures/*.json` | Golden sessions. Both apps' tests decode all of them; both mock engines replay the simulated ones |
| `tools/generate_fixtures.py` | Seeded generator (stdlib only) — output is byte-identical across runs |
| `tools/validate.py` | Schema + semantic validation (`pip install -r tools/requirements.txt`) |

## Rules

1. **Pitch coordinates are in the batter frame, metres.** Origin = middle stump at the batter's
   end; `y` towards the bowler; `x` **positive = off side for both hands**. Analysis logic is
   written once; only the pitch-map *drawing* mirrors for left-handers.
2. **Missing means omitted.** An engine that cannot measure something leaves the field out —
   never `0`, never a guess without a low confidence.
3. **Every measurement carries `confidence` (0–1) and `source`.** `SIMULATED` values must be
   labelled in UI; a simulated engine must emit the `SIMULATED_DATA` warning.
4. **Zones are derived, not stored.** Clients classify `ball.pitch` with a `ZoneConfig`, so
   thresholds can change without re-analysis.
5. **Versioning.** `1.x` adds optional fields only (old clients ignore them). A breaking
   change becomes `2.0` with a client-side migration; stored sessions keep their version.

## Fixtures

| File | Scenario |
|---|---|
| `session-nets-pace-rhb` | 84 balls, tripod 120 fps, two pace bowlers — main demo |
| `session-nets-mixed-rhb` | 66 balls, pace + spin (exercises spin zones) |
| `session-machine-lhb` | 60 balls, left-hander, bowling machine, 240 fps |
| `session-handheld-low-confidence` | 30 fps handheld, uncalibrated → `LOW_CONFIDENCE` |
| `session-broadcast-partial` | Match clips, no pitch mapping → `PARTIALLY_ANALYZED` |
| `session-insufficient-data` | 4 balls → `INSUFFICIENT_DATA` |
| `session-failed-unsupported` | No batter found → `FAILED` with recovery text |
| `session-ondevice-pose-ball` | **Real engine output (1.3), pose + ball:** the combined on-device engine's merge of the pose fixture's batter with six tracked balls (behind the bowler, both-ends calibration). `PITCH_LOCATION` for length only (`ball.lengthM`, no `pitch`), release and bounce times, `BOUNCE_NOT_FOUND` and `BALL_OUT_OF_FRAME` warnings, one ball-only delivery. **Speed golden (1.3):** three balls with `speedKph` + `speedRangeKph` + `BOUNCE_FIT`, `BALL_SPEED`, and `SPEED_NOT_MEASURABLE` naming the balls with no speed and why (no bounce, range too wide, out of frame). Written by `CREnginesTests` (`CR_WRITE_BALL_FIXTURE=1`) |
| `session-ondevice-pose` | **Real engine output (now written as 1.3):** the on-device pose engine run on a synthetic pose sequence. 14 balls, `POSE` + `DELIVERY_SEGMENTATION` only, no ball data, `ESTIMATED` sources, `PARTIALLY_ANALYZED`. Written by `CREnginesTests` (`CR_WRITE_POSE_FIXTURE=1`), not by `generate_fixtures.py`; a test fails if the engine's output drifts from it |

The simulated batter has deliberate tendencies (plays at/late on good length in the off-stump
channel; commits forward to back-of-length) so weakness rules have real signal to find.
