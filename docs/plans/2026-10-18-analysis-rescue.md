# Analysis rescue: prompts (2026-10-18)

**Why:** the founder filmed a real match video, `IMG_4060.mov`: 4 minutes, 4K at 60 fps, portrait, under floodlights. The phone stood on the ground behind the stumps at the bowler's end. The analysis was poor, and setting it up was "very complicated": calibration and taps.

**Base:** `main` at 78d9d1b.

## What the video shows (coordinator's diagnosis)

1. **The batter is small in the picture.**
   - At full resolution the striker is about 290 px tall in a 3840 px frame, about 7% of the height.
   - `VisionPoseSource.detect` runs `VNDetectHumanBodyPoseRequest` on the **whole frame**. Vision scales the frame down internally, so the batter ends up only a few dozen pixels tall. Joints come back missing or low-confidence, or Vision picks a bigger person nearer the camera.
   - That nearer person is often the bowler running past the lens, or the umpire and non-striker.
   - This is the main reason body-movement results are weak. It's an engine problem, not the user's fault.
2. **The bowler blocks the batter at release.** From behind the bowler, the bowler's body covers the striker for the frames that matter most. Some balls can never be measured from this spot. We must say so honestly instead of guessing.
3. **The setup is heavy.** Before analysing, the screen asks for:
   - Recording setup, batting hand, session, camera position;
   - camera import review, bowler name, bowler type, ball type;
   - then **six precise taps** on a 250 pt video ("Near popping crease left end"…).

   That's 9 decisions plus 6 taps before anything happens.
4. **It's a match, not a nets session.** Many deliveries, players walking about, and changes of ends. Delivery finding must cope with dead time and the wrong batter.

## Plan

| Step | Owner | What | Founder decision |
|---|---|---|---|
| A | Ravi (+ Vikram) | **Find the striker, then zoom in.** Pose on a crop around the striker instead of the whole frame. | none: on-device, free |
| B | Mei | **Three-question setup** and **two-tap or automatic calibration** with "Does this look right?" | none |
| C | Mei + Ravi | **Honest camera advice**: before and after analysis, say what this camera spot can and can't measure, with a picture of better spots | none |
| D | Sam (+ Zara, Maya) | **Optional cloud AI coach**: send a few still frames per delivery to Claude for a written comment | **Yes, needed**: it costs money and uploads images of players, including juniors |

A, B and C can run in parallel: A is native/engine code, B and C are screens. At most two agents run at a time. A native rebuild and a phone reinstall are needed after A.

### A. Find the striker, then zoom in (Ravi; Vikram reviews)
> You are Ravi (read `.claude/agents/ravi.md`). Branch `feature/analysis-striker-crop` from `origin/main`. You own `ios/Packages/CRCore/Sources/CRPoseVision/**`, the pose side of `CREngines`, and `mobile/modules/cr-analysis/ios/AnalysisPipeline.swift`.
>
> Problem: `VisionPoseSource.detect` runs body pose on the full frame. In the founder's 4K behind-the-bowler match video, the striker is about 7% of the frame height, so Vision's internal downscale leaves too few pixels, and nearer people (bowler, umpire) win.
>
> Build a **two-pass "striker crop"**:
> 1. **Find people.** About twice a second, run `VNDetectHumanRectanglesRequest` (upper body off) on the frame.
> 2. **Pick the striker.** If there's a calibration, choose the person standing at the far popping crease from it. Otherwise use the camera position: behind the bowler, the person nearest the far stumps line in the upper-middle of the frame; side-on, the person at the batting crease.
>    - Track that person between detections, with smoothing.
>    - Ignore people who are much larger and moving fast across the frame (the bowler running past).
> 3. **Pose on the crop.** Run `VNDetectHumanBodyPoseRequest` with `regionOfInterest` set to the striker's box, padded about 60% (bat and stride). Map the joints back to full-frame coordinates so metrics and overlays don't change.
> 4. **Be honest.**
>    - When the striker is hidden (the bowler in front) or too small even after the crop (box under about 120 px in the source), mark those frames as "not visible", never guessed.
>    - Report per delivery: "Batter hidden at release" or "Batter too far from camera".
>
> Keep the old full-frame path behind a flag, for an A/B comparison.
>
> **Evaluate** on the founder's video, `/Users/ankushchoudhary/Downloads/IMG_4060.mov`. It's local only: **never commit it or upload it**, and write any frames you extract to `$TMPDIR/cr-ravi/` and delete them afterwards.
> - Compare the old and new paths: frames with a striker found, mean joint confidence, and deliveries with usable metrics.
> - Put the numbers in the PR. **No invented numbers**: run it.
> - Use a command-line harness (Swift test target or script) that runs the pose source on a video file; don't use the simulator.
>
> **Tests:**
> - unit tests for striker selection (synthetic boxes: the bowler running past is ignored, the far-crease person is chosen, a hidden striker gives "not visible");
> - unit tests for the coordinate mapping back from the crop.
>
> Run the four JS checks plus the CRCore Swift tests. **No device installs.** Native builds only when `/tmp/crickroutes-sim.lock` doesn't exist and `df` shows 8 GB or more free. Xcode is 27.1 now: if you build the app, use `EXPO_USE_PRECOMPILED_MODULES=0` (see the project memory note).
>
> Commit and push after each step, and open a PR. Report the before and after numbers.

### B. Three-question setup and simple calibration (Mei)
> You are Mei (read `.claude/agents/mei.md`). Branch `feature/analysis-setup-simple` from `origin/main`. You own `mobile/src/features/capture/AnalysisSetup.tsx`, `captureTiming.ts` and the analysis screens.
>
> Today the "Analyse this video" card asks 9 things plus 6 precise taps (see `docs/plans/2026-10-18-analysis-rescue.md`, diagnosis point 3). Make it:
> 1. **Three questions, with pictures:**
>    - "Where was the phone?": Side-on (best for batting), Behind the bowler, Behind the batter. Use simple drawings, not words only.
>    - "Who's batting?": a player, which also gives the batting hand.
>    - "Nets or match?"
> 2. **Everything else under "More details"** (bowler, ball type, recording setup), with remembered defaults. The camera import review stays, but collapsed when there's nothing to fix.
> 3. **Calibration.**
>    - Two taps instead of six: "Tap the bottom of the far stumps", then "Tap the bottom of the near stumps".
>    - Show a large, zoomable full-screen frame, plus a drawn pitch outline the user can drag to fit.
>    - Then ask "Does this pitch line up?" Yes / Adjust.
>    - Only ask for calibration when length or speed is wanted. Say plainly "Skip: we'll still analyse batting movement".
>    - Check with Ravi whether `ballCalibration.ts` can fit from 2 points plus the standard pitch size (22 yards, 8 ft 8 in crease). If it can't, keep 4 points (the two stump bases plus the far crease ends) and list the rest for Ravi. **Never fake a fit.**
> 4. **One big "Analyse" button**, with the existing honest progress strip.
>
> Follow `docs/UI_DIRECTION.md`, the large-text rules from 4a, and the HIG skills. Use `design:ux-copy` for the wording (plain, no jargon such as "calibration segments").
>
> **Tests:** setup with defaults takes 3 taps to Analyse; the skip path; the 2-tap fit (or 4); VoiceOver users never need to tap points; large text. Commit and push often, open a PR, and give before/after screenshots (simulator, when the coordinator gives you the lock).

### C. Honest camera advice (Mei, with Ravi's numbers)
> Part of B, or a small follow-up PR from the same branch:
> - **Before analysing**, if the camera is behind the bowler, show a card: "From here we can measure length and speed. For footwork and head position, film side-on from about 10–15 m at waist height." Include a small diagram.
> - **After analysing**, report per delivery why something is missing ("Batter hidden by the bowler", "Batter too far away"), using A's reasons. Never show an empty metric without saying why.

### D. Optional cloud AI coach: needs founder approval first
**Don't run this** until the founder says yes and Maya has reviewed it. It sends images of players off the phone, which changes the "Nothing is uploaded" promise. Juniors need parental consent, and every call costs money.
> Sam (with Zara for Firebase and Maya for review). After A works on device: for each delivery, send 3–4 **cropped still frames of the striker only** (stance, stride, contact, follow-through) plus the structured metrics to a Firebase Cloud Function. The function calls Claude to write 2–3 coaching sentences.
> - The existing validator rejects any number that's not in the facts.
> - Opt-in per player, off by default, and never for juniors without the parent toggle.
> - Frames are deleted on the server after the reply.
> - Show the cost per session in the PR.

## Order
1. Run A (Ravi) and B (Mei) together.
2. C follows on Mei's branch once A reports its reasons.
3. After A merges: a native Release rebuild, the founder's phone reinstall, and a rerun on `IMG_4060.mov` to compare.
4. D only after the founder's yes.

## Follow-up E: show why a measurement is missing (Mei), after #70 and #71 merged
> You are Mei (read `.claude/agents/mei.md`). Branch `feature/analysis-missing-reasons` from `origin/main` (10f54e7 or later). This is part C's "after analysing" half.
>
> Contract 1.4 (#71) adds two things:
> - `deliveries[].movementGap`: `BATTER_HIDDEN`, `BATTER_TOO_FAR` or `BATTER_NOT_FOUND`;
> - a `BATTER_NOT_VISIBLE` warning that names those balls.
>
> The types are in `packages/core/src/analysis/contract.generated.ts`. Show them:
> - **On each delivery** in the session view and review sheet, where a body metric would be, show a plain reason instead of a blank:
>   - "Batter hidden by the bowler";
>   - "Batter too far from the camera";
>   - "Couldn't find the batter".
>
>   Each comes with a one-line tip. For example, too far: "Film side-on from about 10–15 m."
> - **At session level**, a summary: "Body movement measured on 10 of 12 balls · 2 hidden by the bowler".
> - **Not colour alone**, with VoiceOver labels, and working at large text.
> - Older results without the field show what they show today. Never invent a reason.
>
> **Tests:** each reason's wording, the summary counts, an old result without the field, and large text.
>
> Use `design:ux-copy`. Run the four checks, commit and push often, and open a PR. No native builds or simulator.
