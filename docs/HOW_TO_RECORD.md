# How to record: in-app capture guide (content)

> **Current context — 2026-10-12:** The capture guidance remains relevant. Platform-specific screen names and Swift symbols below document the original implementation; current capture/setup/live screens are under `mobile/src/features/capture/`. Hardware capability and calibration checks remain required; see [analytics validation](migration/analytics-validation.md).

Owner: Vision Lab (Kenji) for the content; Design Studio (Mei, Theo) for the screens. State as of
**2026-10-02**. This is the text and diagrams for an in-app **"How to record"** guide. The
reasoning behind each rule is in [BALL_TRACKING.md](BALL_TRACKING.md) and [SPEED.md](SPEED.md).

The pitch map's **length** and **ball speed** (from behind the bowler, since 2026-10-06) are in
the app as **beta** (they need the tap calibration and aren't validated yet; speed always shows
as a likely range); **line is not in the app yet**, nor is side-on speed. Until they are validated, the guide
should say these features are "coming soon" or "beta" and never promise accuracy we haven't
measured. Lines marked **[to test]** are our best advice but not yet checked at the nets; keep
them in the app, and update them after the validation day.

Sections 1–9 are written for players: plain English, short steps, one idea per line. Section 10
holds the notes for Mei and Theo.

---

## 1. Choose what you want to measure

> **What do you want from this session?**
>
> - **Where my balls pitch** (pitch map, line and length): film from **behind the bowler**.
> - **How fast the ball is** (ball speed, beta): film from **behind the bowler**, as for the pitch
>   map, in Slo-mo at 240 fps. (Side-on speed is coming.)
> - **My batting** (footwork, head, balance): film **side-on**.
>
> One phone films one view. If you can only do one, choose the one for what matters most today.

| You want | Best place for the phone | Also works |
|---|---|---|
| Pitch map (length) | Behind the bowler, up high | Side-on |
| Line (off stump, leg stump…) | Behind the bowler, up high | — |
| Ball speed (beta) | Behind the bowler, up high (in the app now) | Side-on, far back (coming: designed, not built) |
| How high it bounced | Side-on | — |
| Swing and turn (coming later) | Behind the bowler, up high | — |
| Batting technique | Side-on | — |

---

## 2. Setup A: behind the bowler (pitch map, line and length)

```
                       BATTER'S END
                      |  |  |   <- stumps (must be in view)
                      ========  <- popping crease (must be in view)
                         .
                         .      20 m of pitch
                         .
                      ========  <- bowling crease
                      |  |  |   <- bowler's stumps
                         ^
                         |  3-4 m
                         |
                      [PHONE]   on a tall tripod or light stand,
                                in line with the middle stump,
                                2-2.5 m high if you can (at least 1.3 m)
```

**Steps**

1. Put the tripod **3–4 metres behind the bowler's stumps**, in line with the **middle stump**.
2. Raise the phone as high as you safely can: **2–2.5 metres is best**, 1.3 metres at the least.
   Higher is more accurate.
3. Turn the phone so **both sets of stumps** and **both creases** are in the picture. Tilt it
   down until there is very little sky.
4. Make sure the bowler's run-up goes **past** the tripod, not through it. If it doesn't fit,
   move the tripod a little to the side and tell the app ("phone is off-centre").
5. Weigh the tripod down (a bag on its hook) so wind and footsteps can't shake it.

**Side view of the height**

```
   PHONE  2-2.5 m
     |\
     | \  looks down the pitch
     |  \______________________________  pitch
   tripod   bowler's stumps            batter's stumps
     <-3-4 m->
```

**Safety:** a straight drive can come back at the phone. In the nets the back net protects it;
in a match, decide if you're happy to take the risk, or film side-on instead.

---

### 2b. Ball speed (beta): the same setup, plus three things

Speed uses the behind-the-bowler setup above and the same calibration taps. On top of that:

1. **Slo-mo at 240 fps.** Recording in Crick Routes does it for you; in the Camera app choose
   Slo-mo 1080p at 240 fps. Below 120 fps speed says "not measurable".
2. **The ball in view from the bowler's hand to where it lands.** Speed is worked out from the
   flight between the hand and the bounce, so a ball that doesn't bounce in view (a full toss,
   a yorker into the pads) has no speed.
3. **Raise the phone (2–2.5 m) and tap carefully at both ends.** The likely range of each speed
   comes mostly from the calibration; a higher phone and careful taps make it narrower.

What you see: each ball as **"≈ 112 km/h · 104–120 · Beta"** (the estimate and its likely 95 %
range), the median and the fastest with how many balls they're from, and every ball with no
speed and why. Speeds aren't checked against a radar gun yet.

---

## 3. Setup B: side-on (batting, bounce height; speed coming)

```
   BOWLER'S END                                       BATTER'S END
   |  |  |  ======    . . . . . 20 m . . . . .    ======  |  |  |
                                  ^
                                  |
                                  |  16-18 m from the middle of the pitch
                                  |  (main 1x camera)
                                  |
                              [PHONE]  landscape, chest height (1.2-1.5 m),
                                       pointing at the middle of the pitch
```

**Steps**

1. Stand **level with the middle of the pitch**, square on (at a right angle to it).
2. Go back about **16–18 metres** so that **both sets of stumps** fit in the picture, with a
   little space beyond each. **[to test]** On some phones the 0.5× camera may let you stand
   closer.
3. Hold the phone **landscape** (sideways) on the tripod, at about chest height.
4. Keep the phone straight: the creases should look like vertical lines, the pitch flat across
   the picture.
5. **Can't get that far back?** Film the batter side-on from closer. Batting analysis still
   works. (Side-on ball speed isn't in the app yet: [SPEED.md](SPEED.md) §14 has the plan.)

**In the nets** **[to test]**: put the lens right up against the side netting (or through a gap
in the mesh). Mesh a little way in front of the lens blurs and can hide the ball.

---

## 4. Phone and camera settings

**Recording in the Crick Routes app:** it sets **240 frames per second** for you. Just check the
"240 fps" chip is green.

**Recording in the iPhone Camera app instead:**
1. Open **Settings → Camera → Record Slo-mo** and choose **1080p HD at 240 fps**.
2. In the Camera app, swipe to **SLO-MO**.
3. Don't use 4K at 120 fps for ball tracking: 240 fps times the ball more finely.

**Which iPhones?** Every iPhone that runs the app (iPhone XS / XR and later) records 1080p at
240 fps. Pro models from **iPhone 12 Pro** have a **LiDAR** sensor that makes calibration
quicker. Other models use the tap-to-calibrate step instead, and work just as well on a steady
tripod **[to test]**.

| Phone | 240 fps for ball tracking | Quick AR calibration (LiDAR) |
|---|---|---|
| iPhone XS, XR, 11, SE (2nd gen and later) | ✅ 1080p | ❌ use tap calibration |
| iPhone 12–17 (non-Pro), iPhone Air | ✅ 1080p | ❌ use tap calibration |
| iPhone 12 Pro – 17 Pro (and Pro Max) | ✅ 1080p | ✅ |

**Bringing in a video you already shot:**
- Use the **original** file from Photos or Files.
- **Don't** send it through WhatsApp or other messaging apps first: they shrink the video and
  can drop frames, and then speed can't be measured.

**Space and battery:** 240 fps video uses about **0.5 GB a minute**. Free up a few GB, charge the
phone, and stop recording between overs if you can.

### 4a. Filming with a DJI Osmo Nano (Camera Link phase 1)

The Nano can't be controlled by any app (DJI publishes no API for it), so it records on its own
and you bring the clip in with **Analyse › Import from camera** (cable or card reader) or from
Photos after DJI Mimo. Set it up once:

- **Slow Motion · 1080p · 8×** (240 fps). The Nano saves slow motion slowed down, as a 30 fps
  file. Crick Routes asks once "Was this filmed in slow motion?" and remembers your answer for
  the camera; the check screen shows "Slow motion 8× → 240 fps" with **Change** if it's wrong.
- **Field of view: Standard (Dewarp).** The Wide view bends the pitch near the edges; with it the
  calibration may be less accurate and **length is shown as not measurable** until we have a
  checked lens profile for the Nano. **[to test: T5, is Dewarp allowed at 240?]**
- **Stabilisation (EIS) off**: it warps the picture between frames.
- **Mount it 2–2.5 m high, behind the bowler's stumps**, on a net post or light stand, both sets
  of stumps in view (the magnetic clip or a clamp). Higher halves the length error
  ([BALL_TRACKING.md](BALL_TRACKING.md) §4.1). Don't move it between clips.
- **Heat:** the Nano is rated to **45 °C** and DJI says it gets warm at high frame rates. In
  strong sun keep it shaded, stop between overs, and expect it may stop on a very hot day
  **[to test: T7]**. It isn't heat-proof; the gain is that your phone stays in the shade.
- Space: about 0.9 GB a minute at the top bitrate (calc). "Keep only the deliveries" is coming
  ([CAMERA_LINK.md](CAMERA_LINK.md) §20).

---

## 5. Light

- **Daylight is best.** Have the sun **behind or beside** the phone, never in the picture.
- **Avoid low sun shining straight down the pitch** into the lens: the ball disappears in the glare.
- **Floodlights at night work** (our first test clip was filmed under lights). Keep the lights
  themselves out of the picture.
- **Indoor nets are often too dark** for 240 fps. If the picture looks grainy or dark, the app
  will warn you; turn on more lights, or accept that some balls won't be measured.
- If the picture **flickers or pulses** under the lights, results may be "not measurable".
  **[to test]**

---

## 6. The ball **[to test]**

- **At night:** a **white** or **pink** ball shows up best.
- **In daylight:** any ball works; a **newer** ball is easier to see than an old, scuffed one.
- **Tennis ball or other soft ball:** fine, but tell the app which ball you're using. It is
  lighter and slows down more in the air, which changes the speed calculation.

---

## 7. Calibrate, then don't touch the phone

Calibration tells the app exactly where the pitch is, so it can turn the picture into metres. It's
needed for the pitch map (filmed from behind the bowler). Set up, keep the phone still, record;
**after** you record (or pick the video), the app asks for the calibration:

**On any iPhone (built, Cycle 2 #1):**
1. The app shows a still from your video. If someone is in front of the stumps, slide to another moment.
2. Tap the **bottom of the middle stump** at the near end (the bowler's end, nearest the phone),
   then the **left and right ends of the popping crease** there.
3. Do the same at the far end (the batter's end).
4. Hold your finger down to see a magnifier; drag a point, or use the arrow buttons, to fix it.
   An outline of the pitch shows whether the taps fit; the app says which point looks wrong.
5. **Use these taps and analyse**, or **Skip calibration** (length then says "not measurable").

This step needs sight: if you can't see the stumps, ask someone to tap them, or skip it.

**On an iPhone Pro (LiDAR), later:** point the phone at the pitch until it's outlined (not built yet).

**Then:**
- **Don't move the phone while it records.** One calibration covers the whole video; if the phone
  gets knocked, lengths after that are wrong. (A "the phone moved" check is a follow-up.)
- Calibrate each video; it takes about 20 seconds.

---

## 8. Pre-recording checklist

Before each session, tick these off:

- [ ] I chose my goal: pitch map, speed or batting.
- [ ] The phone is on a **tripod or stand**, weighed down, not hand-held.
- [ ] Behind the bowler: **3–4 m back, in line with middle stump, 2–2.5 m high** if possible.
      Side-on: **level with the middle of the pitch, 16–18 m away, landscape**.
- [ ] I can see **both sets of stumps** and **both creases**.
- [ ] The phone is **level** (the app's level chip is green).
- [ ] The **240 fps** chip is green.
- [ ] The **light** chip is green (no sun or floodlight in the picture).
- [ ] I told the app the **ball type** (leather or tennis) and the **bowler type** (pace or spin).
- [ ] I **calibrated**, and I won't touch the phone now.
- [ ] There's at least **3 GB free** and the battery is charged.
- [ ] Anyone else who will appear in the video **is happy to be filmed**.

---

## 9. When a ball says "not measurable"

The app only shows a number when it has really measured it. Otherwise it says **"not measurable"**
and tells you why. Most reasons are easy to fix next time:

| What the app says | What it means | Next time |
|---|---|---|
| **No bounce seen** | The ball's landing was hidden (by the batter, a full toss, or out of the picture) | Make sure the whole pitch is in view; raise the phone |
| **Ball not found** | The ball was too small, too faint or blocked | More light; a white or pink ball at night; check the lens is clean and not behind mesh |
| **Camera not calibrated** | The app doesn't know where the pitch is | Calibrate before recording |
| **The phone moved** | The view changed after calibration | Weigh down the tripod; calibrate again |
| **Frame rate too low** | The video is below 120 fps (often after sending it by WhatsApp) | Record at 240 fps; import the original file |
| **Stumps not visible** | One set of stumps was out of view | Re-frame so both ends are in |
| **Too dark** | The picture was grainy or dark | More light, or record in daylight |
| **Hand-held** | The phone was moving | Use a tripod |
| **Line not measurable from side-on** | Side-on can't see left-right across the pitch | Film from behind the bowler for line |
| **Speed: no bounce seen** | Speed needs the bounce to know how far the ball went | Whole pitch in view; raise the phone. Full balls often have none |
| **Speed: too few frames of the ball** | The ball was seen for too short a time before it landed | Record at 240 fps with the bowler's hand in the picture |
| **Speed: flight couldn't be fitted** | The ball's path didn't look like a bowled ball's | Tripod, weighed down; good light |
| **Speed: range too wide to show** | The likely range was more than ±15 km/h, usually from the calibration | Raise the phone (2–2.5 m); tap the stumps and creases carefully at both ends |

Some balls will always be "not measurable" (for example a yorker hidden by the batter's pads).
That's the app being honest, not broken.

---

## 10. Notes for Mei and Theo (not user-facing)

**Screens, in order**
1. **Goal picker** (§1): three cards. Picking one sets the camera position in the contract
   (`input.cameraPosition`: `BEHIND_BOWLER` or `SIDE_ON_OFF` / `SIDE_ON_LEG`).
2. **Setup card** (§2 or §3): the diagram drawn properly, the distances, a "Got it" button. A
   "Why so high?" link opens one line: "Higher phones see the bounce better, so line and length
   are more accurate."
3. **Checklist** (§8): ticks are optional; never block recording. Unticked items lower the
   expectation shown ("Some balls may not be measurable").
4. **Calibration** (§7): built as a step after recording (`Features/Calibration/`, DESIGN.md
   "Calibration"); AR on LiDAR phones is later.
5. **Camera view with live chips**, each green / amber / red with a one-line fix:
   | Chip | Green | Amber | Red | Source |
   |---|---|---|---|---|
   | Stumps | Both ends tapped or detected | One end only | None | Calibration taps; auto-detection later |
   | Level | Roll within ±2° | ±2–5° | Beyond ±5° | Core Motion gravity |
   | Frame rate | 240 fps | 120 fps | Below 120 | Active `AVCaptureDevice` format |
   | Light | Short exposure, low ISO | Grainy | Too dark | Camera exposure duration and ISO (thresholds to set from test clips) |
   | Steady | Still | — | Moving | Gyro |
   | Storage | 3 GB+ free | 1–3 GB | Under 1 GB | File system |
   The level and light thresholds are proposals; Ravi and Kenji will tune them from test clips.
6. **After recording:** a per-ball list, "measured" or "not measurable" with the §9 reason and fix.

**Inputs the engine needs from these screens:** camera position, ball type (`LEATHER`, `TENNIS`,
`OTHER`; proposed contract field), bowler type (`PACE`, `SPIN`, `MACHINE`, already in the
contract), and the calibration (method and points).

**Honesty:** until each feature passes validation ([BALL_TRACKING.md](BALL_TRACKING.md) §7), the
guide labels it "beta" and the results screen shows ranges and confidence, never a bare number.
Copy and wording go to Maya for review.

**To confirm on a device before the screens ship** (Ravi, Kenji): 240 fps on the 0.5× camera
per model; camera intrinsics delivery at 240 fps; whether messaging apps or the photo picker
transcode slow-motion clips; floodlight flicker at 240 fps; side-on through net mesh.
