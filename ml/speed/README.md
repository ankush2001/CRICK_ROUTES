# Ball speed: feasibility prototype (Vision Lab)

> **Current context — 2026-10-12:** The Python scripts remain a research prototype; production behavior now exists separately in retained Swift engines, the Expo native module and shared TypeScript ball/speed code. The prototype results below do not establish current device accuracy. See [analytics validation](../../docs/migration/analytics-validation.md).

Python, Mac only, classical computer vision (no trained model). It answers one question: can a
single iPhone filming at 240 fps from behind the bowler measure ball speed, and how well?
Design, results and the plan are in [docs/SPEED.md](../../docs/SPEED.md). Nothing here ships in
the app.

Clips are never committed (`*.mov`, `*.mp4` and `ml/**/frames/` are in `.gitignore`). All work
files go to a temp folder (`WORK` below, e.g. `$TMPDIR/cr-speed`); delete it when done.

## Setup

```sh
python3 -m venv $TMPDIR/cr-speed/venv
$TMPDIR/cr-speed/venv/bin/pip install -r ml/speed/requirements.txt   # needs ffmpeg on PATH too
```

## Pipeline

| Step | Script | What it does | Cost on the 283 s, 2.2 GB clip |
|---|---|---|---|
| 1 | `motion_scan.py` | Streams 270-px-wide greyscale frames (every 8th) through ffmpeg; per frame: camera shift and changed pixels in 16 horizontal bands. Nothing written but a small `.npz`. | about 4 min, once |
| 2 | `find_deliveries.py` | Bowler's last strides at the bottom of the picture, rest of the scene quiet, camera still → candidate windows. | instant |
| 3 | `track_ball.py` | Per candidate, 2 s of full-resolution crop: "brighter than both neighbours" difference, white/round/size filter, greedy constant-velocity tracker; the ball is the long track that shrinks. | about 5 s each |
| 3b | `extend_track.py` | Follows the ball further down the pitch with a weak detector in a small window around the physics prediction; finds the bounce (the ball climbs back up the picture). | about 2 s each |
| 4 | `calibrate.py` | From rough taps on one still per camera setup (`setups.json`): snaps the creases, solves focal length (shared across setups), camera position and tilt. | seconds |
| 5 | `speed_fit.py` | Fits the flight (gravity + drag + free spin lift) to the track, anchored by the bounce on the calibrated pitch; error budget → a 95 % range. | about 6 s each |
| – | `render_samples.py` | Small, blurred-background JPGs for review (`samples/`). | – |
| – | `run_clip.py` | Steps 1-3 in one go. | – |

```sh
W=$TMPDIR/cr-speed; P=$W/venv/bin/python; V=/path/to/clip.mov
$P ml/speed/run_clip.py $V --work $W                       # steps 1-3: candidates + tracks
$P ml/speed/calibrate.py ml/speed/setups.json --frames "$W/still_{t}.jpg" --out $W/cams.json --shared-f
$P ml/speed/extend_track.py $V --cams $W/cams.json --setup d2 --track $W/c4.json --out $W/d2_x.json
$P ml/speed/speed_fit.py --cams $W/cams.json --setup d2 --track $W/d2_x.json
```

Stills for calibration are one full-resolution frame per camera setup
(`ffmpeg -ss T -i clip.mov -frames:v 1 still_T.jpg`).

## Tests

```sh
cd ml/speed && $TMPDIR/cr-speed/venv/bin/python -m unittest test_speed.py -v
```

Synthetic data only: crease snapping and camera recovery on a drawn pitch, the flight fit
recovering a known speed and spin lift, the gravity-only bias that makes the bounce anchor
necessary, bounce detection and the delivery scan rule.
