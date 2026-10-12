# Ball engine validation data (Vision Lab)

> **Current context — 2026-10-12:** These data and Swift reference checks remain valid historical comparison tools. The current Expo pipeline adds Android native extraction and shared TypeScript math; see [analytics validation](../../docs/migration/analytics-validation.md). Prototype agreement is not labelled cricket/radar accuracy.

Numbers only: no video, frames or crops are ever committed here.

`founder_clip_reference.json` holds, for the 7 deliveries of the founder's clip
`ses_1790779986_fb09.mov` (240 fps, behind the bowler; the clip stays on the founder's machine):

- `taps`: the both-ends calibration taps in upright 1080 × 1920 pixels. Near end: the crease
  corners where the snapped popping and return creases of `ml/speed/setups.json` meet, and its
  stump taps. Far end: stump base, stump top and popping-crease ends tapped by eye on 6× crops
  (Ravi, 2026-10-02; about ±2 px).
- `python`: the prototype (`ml/speed/`) re-run on 2026-10-02: first tracked time, bounce
  (time, u, v) and length from its bowler's-end calibration; `python_camera` is that camera.
- `documented`: the numbers in docs/SPEED.md §11.

The Swift engine is compared with it by a local-only test (the clip is needed):

```sh
cd ios/Packages/CRCore
CR_FOUNDER_CLIP=/path/to/ses_1790779986_fb09.mov swift test -c release -Xswiftc -enable-testing \
  --scratch-path $TMPDIR/cr-ravi/pkg --filter FounderClip
```

Results are in docs/ML.md §1b. These are not ground truth: real accuracy needs the validation day
(docs/BALL_TRACKING.md §7).
