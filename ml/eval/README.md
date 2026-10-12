# Evaluation set (Vision Lab, Nia)

> **Current context — 2026-10-12:** This evaluation tooling targets the preserved Swift engine and consented local clips. Its aggregate results do not automatically validate the Expo Android/ML Kit pipeline. Paired labelled cross-platform evaluation remains required; see [analytics validation](../../docs/migration/analytics-validation.md).

How often the on-device engine agrees with a person, per metric (docs/ML.md §5). **Clips and their
label files never go in git**: only this tool, the label schema, a synthetic example and the
aggregate numbers (`contract/config/accuracy.v1.json`, the table in docs/ML.md §5) are committed.

| File | What |
|---|---|
| `label.py` | The labelling tool (Mac; needs `ffmpeg`/`ffprobe`, and Tkinter + Pillow for the window) |
| `labels.schema.json` | The label format, version 1 |
| `example.labels.json` | A synthetic example (made-up numbers, no real clip) |
| `test_label.py` | Tests for the tool's file handling: `python3 -m unittest discover -s ml/eval` |

## Label a clip

```sh
python3 ml/eval/label.py init ~/clips/ses_123.mov --camera BEHIND_BOWLER --hand RIGHT --bowler PACE --by founder
python3 ml/eval/label.py gui  ~/clips/ses_123.mov
```

This writes `~/clips/ses_123.mov.labels.json` next to the clip. In the window: ←/→ one frame,
Shift ten frames, ↑/↓ one second; **a** adds a delivery at this frame (its release), **r** moves the
release here, **b** then a click marks the bounce (a click anywhere opens a full-resolution zoom),
**v** bounce not visible, **c** bounce can't tell, **n**/**p** next/previous ball, and a menu per
label. It saves after every change.

- **Release:** the first frame where the ball is clearly out of the bowler's hand.
- **Bounce:** the frame where the ball's path in the picture turns from going down to going up,
  and the ball's centre in that frame. `NOT_VISIBLE` for a full toss or a bounce hidden by the batter.
- **First movement / head moved / balance at contact:** what you can see. From behind the bowler,
  forward and back run into the picture, so first movement is usually `CANT_TELL`.
- **Length band:** your estimate, only when clearly inside a zone; otherwise `CANT_TELL`.
  `lengthM` is for tape-mark ground truth (validation day) only.
- Use `CANT_TELL` whenever you're unsure. A guess is worse than no label.
- Label **before** looking at the app's result for the clip if you can (`"blind": true`).

For a phone that moved between balls, add one `calibrations` entry per stretch (`fromSeconds` and
the eight taps in upright pixels). `sheet` makes contact sheets for a quick look
(`--diff` shows the change from the frame before, so a small ball stands out); `check` validates.

## Run the evaluation

```sh
make eval CR_EVAL_DIR=~/clips EVAL_SUMMARY="one founder clip"
```

It runs the on-device engine on every labelled clip on the Mac, prints a row per ball (terminal
only), and writes `contract/config/accuracy.v1.json` and the table in docs/ML.md §5. A 283 s
240 fps clip takes about 10 minutes.
