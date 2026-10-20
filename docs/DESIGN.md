# Crick Routes — Design language v0.1

> **Current context — 2026-10-13:** The live UI is React Native in `mobile/src/`. Its look is defined in one place, `mobile/src/design/` (palettes, type, spacing, motion, `useTheme()`), and built from the shared components in `mobile/src/components/`. The direction is [UI_DIRECTION.md](UI_DIRECTION.md) ("Under lights, on the strip", approved by the founder on 2026-10-13). SwiftUI/Compose sections below describe the preserved clients and remain the reference for behaviour. See **Expo UI recovery** below for the audit, what's done and what's left.

Tokens: [`design/tokens.json`](../design/tokens.json) (source of truth for the preserved Swift and Android clients). The Expo app's Floodlit/Day/Sunlight palettes live in `mobile/src/design/palette.ts` until the founder decides whether `tokens.json` changes too (UI_DIRECTION §7.2).

## Expo UI recovery (2026-10-13)

The founder found the Expo app "very very bad" next to the SwiftUI app. Mei audited each destination against the SwiftUI screens (`ios/CrickRoutes/Features/`, CRDesign) and rebuilt the design layer, Home and live scoring first. Inputs: [UI_DIRECTION.md](UI_DIRECTION.md) (Jai) and [A11Y_AUDIT.md](A11Y_AUDIT.md) (Ivy).

### Audit (before this pass)

| Area | SwiftUI original | Expo app on 2026-10-12 |
|---|---|---|
| Tokens | Light and dark (`Color.dynamic`), Dynamic Type text styles, rounded tabular numerals | Dark values only, app locked to dark (`userInterfaceStyle: "dark"`); hard-coded sizes and `#FFB547` |
| Buttons | Primary (volt, 54 pt, one per screen), secondary (tinted capsule), chips with a visible selected state | One volt `Button` for everything (Save, Delete, Cancel, run keys, list rows); selection was a "✓ " in the title |
| Cards | `surface` + 1 px `surfaceStroke`, micro labels, one big numeral per block | Card → title → grey paragraph → buttons everywhere; no stroke, no hierarchy |
| Navigation | `TabView` with SF Symbols, order Home · Matches · Analyse · Teams · Me | Five words, no icons (`tabBarIcon: () => null`) |
| Home | Greeting, live match card with score, latest session, one primary "Start analysis", recent sessions | A counts paragraph and four volt buttons |
| Scoring | Glass score header, this over as ball chips, partnership/recent overs, fixed 4-column 78 pt keypad, red OUT, amber extras, outlined Undo, rare actions in a menu, haptics | Flex-wrap of generic buttons in a long scroll; no Wicket key; Undo below the whole scorecard; enum ids as labels (`noBall`, `runOut`) |
| Analysis / Teams / Me | Section headers, list rows, stat blocks, confidence badges | Lists of volt buttons; raw status codes; "Confidence 78%" instead of the badge |
| Empty states | `ContentUnavailableView` with one line | Plain text or nothing |
| Large text | `CRAdaptiveStack`, capped numerals, Large Content Viewer on keys | Text scaled, layouts didn't adapt |
| Bug | — | "Text strings must be rendered within a `<Text>` component": a stray `{" "}` in Teams › saved team |

### What changed

- **Design layer** (`mobile/src/design/`): `palette.ts` (Floodlit, Day, Sunlight; every text colour at least 4.5:1 on every surface, unit-tested), `theme.tsx` (type scale with SF Pro Rounded tabular numerals via `ui-rounded`, spacing, radius, touch targets, motion, `useTheme()`, `ThemeOverride`, `useReducedMotion()`), `haptics.ts` + `scoringFeedback.ts`. The app follows the phone's appearance (`userInterfaceStyle: "automatic"`).
- **Components** (`mobile/src/components/`): `Button` variants (primary, secondary, quiet, destructive), `Chip`/`Choices` (selected = filled + volt outline + tick, `accessibilityState.selected`), `Toggle` (a real switch), `Disclosure`, `Field`/`NumberField` (keyboard types, label not read twice), `ErrorText` (announced on iOS), `Card` (stroke, micro label, team stripe), `SectionHeader`, `StatBlock`, `ListRow`, `Tag`, `EmptyState` ("fresh pitch" strip), `IconButton`; `Icon` (our own SVG cricket set: strip, camera-with-ball, scorebook, helmet…), `BallGlyph` (scorer's notation), `Strip` (progress and hero strip), `ConfidenceBadge`, `a11y.ts` (`announce`, spoken scores).
- **Tab bar:** icons, original order (Home · Matches · Analysis · Teams · Me), themed.
- **Home:** greeting and "Your cricket"; live match card (score, this over in glyphs, Resume scoring as the primary); **Nets ↔ middle** card only when a real (non-simulated) session is linked to a batter, with "Score your next match…" when the match half is missing; two tiles (Score a match, Record nets; the one you did last is primary); recent sessions as rows; Tools. Counts paragraph and the squad/backup cards removed.
- **Live scoring:** score header (team, innings, format, score in the 56 pt rounded numeral, CRR or the FOUR/SIX/WICKET word, chase line, batters with a volt strike marker, bowler figures, this over with empty slots, FREE HIT); partnership and recent overs; fixed keypad `0 1 2 3 / 4 6 Wd Nb / B LB OUT Undo` (78 pt, no volt on any key, capped at 1.35× text); wall keys above it for box cricket; byes/leg byes/wicket in a delivery sheet; swap strike, retire, share, reload, end innings (destructive) and **Sunlight mode** in Match actions (remembered on this phone, founder decision 2026-10-13). Moments: header flash and score roll (fades with Reduce Motion). VoiceOver hears "Four. Aces 24 for 1, 3.2 overs." after each ball. **Haptics** (founder decision): success for a four or six, warning for a wicket, never on undo or replay; toggle in Settings › Scoring (default on).
- **Teams:** list rows with initials discs and team-colour rings, stat blocks on the profile, words for roles, destructive delete. **Analysis:** status words, session `ConfidenceBadge`, themed pitch map (hollow = low confidence, volt = selected), rows for sessions and the review deck, empty state, primary "Import video for analysis". **Me:** settings in the header, rows for cloud and contacts, per-session confidence badges in practice progress, phone/one-time-code keyboards, "Keep a backup" primary only when the last backup is over 7 days old.

### Cycle 2 (2026-10-13/14): Analysis, remaining screens, "make it easy"

- **Analysis** (`features/analysis/`): the tab opens with a 3-step recording guide (`StepGuide`) and a **How to record** sheet whose numbers come from HOW_TO_RECORD.md. A session (`SessionView`) has a sticky video and **ball strip** (one tick per delivery: contact shape, ball number, volt when selected), insight cards (Focus area / Strength, badge, **Watch the N balls** = an evidence reel with Next ball), and **Pitch map · Deliveries · Skills** segments. Review is a sheet (`ReviewSheet`): what was measured with a badge each, **Looks right** as the primary, Previous/Next, "Not a delivery", and the correction tucked behind a disclosure. Export, delete, linking a player and the video tools are in **Session options**. Analysis setup shows the real pipeline stages on the strip ("Checking the video → Saving the video on this phone → Finding and measuring deliveries → Done"); no timers.
- **Pitch map:** one adjustable element for VoiceOver (swipe up/down steps through balls read in words, double-tap reviews), contact shape + colour (`ContactMarker`), volt for the selected ball. **Low confidence is hollow and dashed at full opacity**, not faded: fading broke 3:1 on the light pitch (Maya B2). This replaces `encoding.confidence.lowStyle` ("hollow + 50% opacity") for the Expo app.
- **`marker` token** in every palette (chalk under lights, ink by day and in Sunlight) for creases and marks on the pitch and turf. Contrast tests require marker and every contact colour on the pitch to be at least 3:1 in all three palettes. Floodlit `wicket` moved one step to `#FF7B7B` for this.
- **Set up your first match** (`features/onboarding/`, route `/first-match`): team names → overs, players per side and rules (chips with defaults) → optional player names, then straight to the toss. Blank names become "ACE Player 3" placeholders saved to the roster (score now, name later). Home offers it on a fresh phone; the Teams empty state links to it.
- **Remaining screens** use the components and plain copy: Settings, Share & import (one primary per area; the QR code is a focusable image), Cloud & following, Contacts, Dismissals (link clips in a sheet, balls as chips), Speed history (median with its badge), Live speed, Camera Link and camera import.
- **Components added** (backward-compatible): `Segmented`, `StepGuide`, `Sheet` (a real modal so VoiceOver focus moves into it), `ContactMarker`, `EmptyArt` (strip, stumps, camera, scorebook, teams, gauge, cloud, share: each screen gets its own drawing via `EmptyState art`), `Card focusOnMount`, `useScreenReader`, `focusOn`. Disabled controls stay at full opacity with secondary text and a dashed outline. A forced palette also sets the status bar.
- **Accessibility:** M7 (opened panels are sheets or move focus to their heading), M8 (pitch map), M9 (switches for voice callouts and camera clips), M11 (with VoiceOver on, calibration explains that it needs sight and offers Skip; no point is ever guessed) are done outside `features/matches`. Tab labels cap at 1.3×.

### Cycle 4 (2026-10-17): large text and What to practise

- **Large text (4a-text, panel #4/#8):** `wholeWords` (word-boundary wrapping) on every text; `useFontScale` / `useLargeText` (from `useWindowDimensions`, so layouts follow a text-size change live); above 1.3× the tab bar is icons only, rows put their value under the title, `Row stackWhenLarge` stacks buttons and tiles, `Segmented` stacks, stat numbers scale, `Toggle` rows toggle anywhere. `Button loading` shows a spinner and "busy" so no action is silent. Shared formatter in `design/format.ts`: "16 Oct, 7:18 pm", "1 four", "3 sixes", "Nets · 16 Oct".
- **What to practise (4c, panel #1)** — `features/practice/`: a card on Home and on each player profile with up to three focus areas. Nets items come from detected focus-area patterns in the last 3 **real** sessions (ball counts, sample size, confidence badge, Watch the N balls, drill); matches items from a way of getting out that repeats in the last 5 dismissals (only from 3 outs and 2 alike; scored records, so no badge; linked clips counted). Too little data: "Nothing to suggest yet" with one action. No profile-linking step: unlinked sessions count for the phone's own player, and the latest can be linked to a player in one tap. Every number in the card is a count from recorded facts.

### Remaining (in order)

1. **Device check** by Quinn on the founder's iPhone in light, dark, Sunlight and the largest text size, with VoiceOver: `ui-rounded`, the sticky video, the keypad at AX sizes, haptics.
2. **Matches** (Theo, `feature/wagon-wheel`): wagon wheel, signature moments, Maya's scoring should-fix items, M7 for the correction panel, and pointing "Create two teams first" at `/first-match`.
3. Markers dropping onto the pitch map when analysis finishes (moment 4); the season strip on Me; the team sheet (batting order with role icons).
4. Bold Text; grouping the six "this over" glyphs into one VoiceOver stop.
5. Founder decisions: whether `design/tokens.json` takes the new palette and the `marker` token; `expo-blur`; Reanimated; Nunito for Android numerals.

## Concept: *floodlit*

A night session under lights. Deep turf-black surfaces, chalk-white type, and a single
**volt** accent that means "this is the ball you're looking at". The pitch is the one warm
surface on screen, so the eye goes to the data.

| Principle | In practice |
|---|---|
| **The ball is the hero** | Volt marks only the selected/current delivery or the primary action. Nothing else is volt. |
| **Honesty is visible** | **No measured number without a confidence badge.** Low-confidence data is hollow and faded; every stat shows its *n*; simulated data carries a blue "Simulated" tag. |
| **Colour is never alone** | Contact result = colour **and** shape. Works in greyscale and for colour-blind users. |
| **Glass floats, content sits** | Glass (Liquid Glass on iOS 26+, material blur on 18–25) only on floating layers: player controls, filter bar, sheets, tab bar. Cards are solid. |
| **Big numbers, few of them** | One large rounded numeral per block, supported by a caption. No wall of stats. |
| **Motion explains** | Markers drop onto the pitch when analysis appears; selection springs; nothing loops. Reduce Motion → fades. |

## Pitch map

- Top-down from **behind the bowler** (TV view), batter's stumps at the top, 0–13 m shown.
- Length compressed vertically (a true-scale strip would be too tall to read on a phone); zone
  bands and labels make lengths legible.
- Off/leg sides labelled and **mirrored for left-handers** (logic stays in batter frame).
- Marker: shape + colour = contact result · fill = confidence · volt ring = selected · others dim
  to 35% when a filter or evidence reel is active.

## Analysis screen structure

```
Header (session, n balls, Simulated tag)
Video (sticky) — timecode, current ball, play/pause
Ball strip — one tick per delivery, tap to jump
[ Pitch map | Deliveries ]  + filter chips
Selected-ball card — each field with its confidence
Insights — focus areas & strengths → "Watch the N balls" (Evidence Reel)
```

One `AnalysisState` (current ball, filter, evidence set) drives video, strip, map and card, so
they can't drift apart.

## Confidence badge (`ConfidenceBadge`, CRDesign)

**Rule: no measured number without a badge.** Anything the analysis engine measured (a skill
score, a spread, an insight, a progress score, one field on a ball card, a whole session) sits
next to a `ConfidenceBadge`. Counts the scorer enters (runs, wickets, averages in Matches and
Teams) are records, not measurements, and don't get one.

| Reading | Shows | VoiceOver |
|---|---|---|
| Built from many balls | `▮▮▯ Medium · 18 balls` | "Medium confidence, based on 18 balls" |
| One measurement on one ball | `▮▮▮ High` (no count) | "High confidence" |
| Not measurable | dashed outline, `eye.slash`, **Not measurable**, never a number | "Not measurable" |
| Simulated (any of the above) | adds the blue wand; the card keeps its `CRSimulatedTag` next to the badge | adds ". Simulated" |

- **Levels are never invented by the UI.** Aggregates use `CRDomain.ConfidenceLevel`, which the
  domain derives from sample size and mean confidence (high: ≥20 balls and ≥0.8; medium: ≥10
  balls and ≥0.65; else low). A single 0–1 value uses the token thresholds in
  `design/tokens.json` → `encoding.confidence` (high ≥ 0.8, low < 0.6), mirrored as
  `CRConfidence`. Whatever engine fills the contract, the badge only needs a level (or a 0–1
  value) and a sample size.
- **Colour is never alone:** the bars (1–3) and the word carry the level; low is also tinted
  warning; not measurable is dashed.
- **Tap for "What does this mean?"** A 44 pt target opens a short sheet: what the level means,
  how many balls, what "not measurable" means, and "Simulated" first when it is. Inside another
  button or link (Home's latest-session card) pass `explains: false`.
- **"How accurate is this?" (Cycle 2 #1).** For on-device results, the sheet of the Head, Balance,
  Footwork and Length badges (ball card), the matching skill cards and the length strip's median adds
  a card with the measured accuracy from `contract/config/accuracy.v1.json`: "Head stability agreed
  with a person on 5 of 7 labelled balls (one founder clip; small sample)", the 95 % range, and
  whether the labels are still a first pass. A metric with no labelled data says "Not checked yet".
  Simulated results never show an accuracy number. Words in `CRDomain.AccuracyCardText`; the card is
  `ConfidenceBadge.accuracy(_:)`, identifier `confidenceBadge.accuracy`.
- **Large text:** the text wraps inside the chip; the sheet opens full height at accessibility sizes.
- **Words live in `ConfidenceBadgeText`** so they're unit-tested; app glue (from skills, insights,
  progress points, sessions, single measurements) is in `Features/Shared/ConfidenceBadge+Domain.swift`.
- UI tests find badges by identifier `confidenceBadge.<high|medium|low|notMeasurable>`.
- `CRConfidencePill` is deprecated; don't use it.

## Share cards (Cycle 1 #14)

Images of a match, one innings or a player's best knock, shared from the scorecard's Export menu
("Share card (image)") and a player profile ("Share best knock"). Code: `Features/Matches/ScorecardShare*`.

- **One theme: floodlit dark, always.** The card ignores the phone's appearance so it looks the same
  to everyone in the chat and keeps its contrast on WhatsApp's light and dark backgrounds. Colours are
  `CRColor` resolved in dark mode; no volt (nothing on a card is "selected"). The preview sheet
  around it follows light and dark mode as usual.
- **Sizes:** square 1080 × 1080 (WhatsApp, feed posts) and story 1080 × 1920 (Instagram Stories).
  Laid out at 360 pt wide and rendered at 3x with `ImageRenderer`; stories keep about 55 pt clear at
  the top and bottom for Instagram's own controls.
- **Fixed sizes in the image, Dynamic Type around it.** Card fonts are fixed points; the preview's
  controls wrap at large text and list "What's on the card" as text (also read by VoiceOver).
- **Content:** names only, and **players appear by initials** ("AM"): the app records no age and no
  parent consent yet, so nobody can be shown to be 18 or over (DECISIONS #7, #9). No venue, no scorer
  names, no contact details, no link. Edited matches carry an amber **Edited** mark; example and demo
  matches a blue **Example data** mark. Footer: "Scored with Crick Routes", plain text.
- Runs and wickets are scored records, so they take no confidence badge.

## How to record (BALL_TRACKING.md §8)

Content: [HOW_TO_RECORD.md](HOW_TO_RECORD.md). Code: `Features/HowToRecord/`, wired into `Features/NewAnalysis/`.

- **Goal picker first.** The setup step opens with "What do you want to measure?": Batting technique
  (side-on), Pitch map (behind the bowler), Speed (**beta** since 2026-10-06: behind the bowler,
  240 fps). The goal *is* the camera position (`RecordingGoal.cameraPosition`); Pitch map and Speed
  share the view behind the bowler, so the flow remembers which was picked. Speed's setup card adds
  a one-paragraph note (`RecordingGoal.setupNote`: 240 fps, the ball in view to the bounce, the
  taps, beta and no radar check yet). Behind the batter and "not sure" stay available under
  "Already filmed from another angle?" for imported videos.
- **Setup card.** A diagram drawn with `Canvas` (turf, pitch, chalk stumps and creases, volt
  phone and dashed distance line), then the facts as Dynamic Type text (the diagram's own labels
  are fixed size, so the numbers are always repeated beside it and in its VoiceOver label).
  "Why so high?" behind the bowler. A "How to record" button and, behind the bowler, a plain line
  saying the calibration step comes after recording (`CameraSetup.calibrationNext`).
- **Checklist** on the Video step: six optional ticks (tripod, 240 fps with per-iPhone notes,
  both stumps, light, ball, 3 GB free). Nothing is blocked; partial ticks show "Some balls may not
  be measurable" in warning colour. "Skip" folds it to "n of 6 ticked".
- **Live chips** in Capture Coach (`CRStatusChip`, always dark over the camera): Stumps (manual
  tick until detection), Level (Core Motion roll, green ≤2°, amber ≤5°, red beyond), fps (240 green,
  120 amber), Steady (gyro, red while moving, green after 1 s still), Storage (3 GB+ green, 1–3
  amber). One line under them gives the fix for the worst chip. **Advisory only, never blocks
  recording.** The light chip waits for thresholds from test clips.
- **Guide** (`HowToRecordGuide`): §1–8 as cards, from the setup card, the Video step and
  Me › Settings › Help. Pitch map (length) and speed are described as beta, line as coming; a
  "Speed (beta)" card gives the speed setup; no accuracy promises.

`CRStatusChip` (CRDesign): good / fair / poor / unknown, each with its own symbol
(checkmark, triangle, octagon, dashed circle) so colour is never alone; VoiceOver reads
"Level, good". Use it for any live green/amber/red check.

## Calibration: tap to calibrate (Cycle 2 #1)

Code: `Features/Calibration/`; maths in `CREngines/PitchTapSequence.swift` (uses the engine's own
`PitchCalibration`). Screenshots: [`docs/screenshots/pitch-map-length/`](screenshots/pitch-map-length/).

- **When:** Pitch map goal (camera behind the bowler) only, after the video is recorded or picked:
  the Check step's button becomes "Next: calibrate the pitch", which opens the screen full screen.
  "Use these taps and analyse" or "Skip calibration" both start the analysis; "Back" returns.
- **Frame:** a still from the video at 1 s (or half the clip if shorter), with a slider to pick
  another moment where both ends are clear. Upright, up to 2048 px for the magnifier.
- **Six taps, engine order, near end first** (where the stumps are biggest): 1 near middle stump
  base, 2–3 near popping-crease left and right ends, 4 far middle stump base, 5–6 far crease ends.
  A little pitch diagram highlights the next point (hidden at accessibility sizes; the text says it).
- **Precision:** a 4× magnifier with a crosshair follows the finger, above it (below near the top).
  Until all six are in, a touch always places the next point; afterwards dragging moves the nearest
  one. Numbered buttons pick a point and arrow buttons move it one video pixel (repeat on hold).
  Undo and Start again are in the toolbar.
- **Live outline:** from 4 taps a ground-plane homography draws the pitch (creases, stump lines,
  edges) and a dashed target where the next point should land; with all 6, the fitted camera
  draws it (green when the taps fit). A bad tap visibly bends the outline.
- **Check:** the engine's fit with its 8 px limit, so taps that pass here pass in the analysis.
  Swapped crease ends ("Swap points 2 and 3" button) and ends tapped the wrong way round are named
  first; otherwise the fit is re-run without each tap and the one the other five disagree with is
  named ("Point 5 (far crease, left end) doesn't line up…"), and selected for the arrows. A near-end
  slip the fit absorbs is a soft hint ("may be a little off"), never a block. After two failed
  checks the screen says skipping is fine. **It never blocks:** Skip is always there.
- **Skip** sends no calibration, so the engine reports `NO_CALIBRATION` and length says
  "Camera not calibrated" with its fix.
- **Accessibility:** the panel text is Dynamic Type and scrolls; at accessibility sizes the frame
  takes 42 % of the height. **The taps need sight** (finding stumps in a picture has no non-visual
  equivalent): the frame's VoiceOver label says so and points to Skip, and a "Can't see the
  stumps?" note says to ask someone to tap, or skip. The arrow and number buttons let Switch and
  Voice Control users adjust points without dragging.

## Analyse this video: three questions (Expo, analysis rescue B and C, 2026-10-18)

Code: `mobile/src/features/capture/AnalysisSetup.tsx`, `analysisSetupModel.ts`, `PhoneSpotPicker.tsx`,
`CameraAdvice.tsx`, `PitchMarker.tsx`. Founder: "very complicated in analyze thing or tap".

- **Three questions, in this order:** "Where was the phone?" (three drawn tiles: Side-on, *best for
  batting*; Behind the bowler; Behind the batter. The pitch from above with the phone marked),
  "Who's batting?" (saved players as chips, at most 6, plus "Not in the list"; a player's saved
  hand answers the hand, otherwise "Which hand do they bat with?" appears), "Nets or match?".
- **Remembered:** the answers (never names) are kept on this phone in `analysis-setup.json`. First
  video: 3 taps to Analyse (where, nets or match, Analyse). Next videos: 1 tap. "Where" and "Nets or
  match" are never pre-filled the first time: a wrong camera spot silently spoils the analysis.
- **More details** (closed, with a one-line summary under it): side of the pitch (side-on only),
  bowler name, bowler (pace, spin, bowling machine), ball, how it was filmed, the file facts. The
  camera check (`CameraImportReview`) stays mounted and hidden; it opens by itself only when there's
  something to fix (recording speed unknown, wide or unknown lens), otherwise "Change camera
  details" is in More details.
- **Behind the bowler** shows the camera advice card (C): "From here we can measure length and
  speed. For footwork and head position, film side-on from about 10–15 m at waist height.", with a
  drawing of today's spot and the better one. After analysis, see "Why body movement is missing".
- **Length and speed** appears only behind the bowler with a lens that allows geometry. "Mark the
  pitch" or "Skip: we'll still analyse batting movement." VoiceOver users are never asked to tap;
  the card says length and speed will show as not measured.
- **Mark the pitch** is full screen and pinch-zooms (to 6×). Six taps, stump bases first: far
  stumps bottom, near stumps bottom, far crease left and right ends, near crease left and right
  ends. "Back 1 second / Forward 1 second" before the first tap to find a clear frame. After six,
  the fitted pitch (edges, creases, stumps) is drawn back on the frame: "Does this pitch line up?"
  Yes / "Adjust a dot" (tap a dot, then where it goes). A failed fit says why in plain words and is
  never sent. "I can't see this" explains that length and speed need both creases and skips.
- **Why six points, not two:** two stump bases can't fit a camera (four equations for seven
  unknowns, and both sit on one line). Four points fit exactly, with nothing left to catch a bad tap:
  3 px of error moved length by a median 0.9 m (tripod) to 1.9 m (ground level). Six: 0.13–0.64 m.
  Tests in `analysisSetupModel.test.ts`.
- **Large text:** the spot tiles stack with the drawing beside the words; button rows stack.

## Why body movement is missing (Expo, analysis rescue E, 2026-10-19)

Code: `mobile/src/features/analysis/analysisWords.ts` (`movementGapWords`, `movementSummary`),
`MovementGapNote.tsx`, wired into `ReviewSheet` and `SessionView`. Data: contract 1.4
`deliveries[].movementGap` from the striker crop (#71).

| Code | On screen | Tip |
|---|---|---|
| `BATTER_HIDDEN` | Batter hidden by the bowler | Film side-on so no one stands between the phone and the batter. |
| `BATTER_TOO_FAR` | Batter too far from the camera | Film side-on from about 10–15 m. |
| `BATTER_NOT_FOUND` | Couldn't find the batter | Keep the batter's whole body in the picture at the crease. |

- **Review sheet:** under the contact (and length), a bordered note with the camera icon, "Body
  movement not measured", the reason as a headline and the tip. VoiceOver reads it as one element:
  "Body movement not measured. Batter too far from the camera. Film side-on from about 10–15 m."
- **Ball rows, ball strip and the current-ball line:** the reason is added to the ball's words
  ("Ball 2 · Leave · No contact · Batter hidden by the bowler"), so it is in text, never colour.
- **Session card:** "Body movement measured on 10 of 12 balls · 2 hidden by the bowler", then
  "Watch the 2 balls without body movement" (an evidence reel). Balls marked "Not a delivery" are
  left out. A ball with neither measurements nor a reason counts as "not measured", never given a
  reason. This count replaces the engine's long `BATTER_NOT_VISIBLE` warning text, which says the
  same ball by ball; other warnings still show.
- **Older results** (no `movementGap` on any ball): nothing new shows, not even the count.
- **Large text:** the note wraps in whole words with no line limit; the reel button is full width.
- Tests: `analysisWords.test.ts`, `__tests__/movementGap.screen-test.tsx`.

## Length strip (Cycle 2 #1)

`Features/Analysis/LengthStripView.swift`, model `CRDomain/LengthStrip.swift`. Replaces "Pitch map
unavailable" for real (not simulated) results with length but no line, and for behind-the-bowler
on-device results whose ball pass couldn't run.

- The pitch from the batter's stumps (top) to 13 m, with the contract's length zones for the
  session's bowlers (spin only when all are spinners), each band labelled with its count.
- **Each ball is a bar across the whole pitch at its length; never a point.** Line isn't measured,
  so nothing may suggest a lateral position; a caption says so. Ball numbers sit in a gutter,
  nudged apart when close. Selected ball volt; confidence under 0.6 dashed.
- Header: **Beta** chip; **median length with its badge and sample size** (domain level from n and
  mean confidence, so 4 balls is "Low"); "Length measured for 4 of 15 balls".
- Zone counts as chips (with n), then each measured ball with metres, zone and its own badge
  (confidence capped at 0.75, so at most **Medium**, until the validation day, D5:
  `BallThresholds.unvalidatedLengthCap`, mirrored by `LengthStrip.confidenceCap`).
- **Not measurable** grouped by reason ("Ball 3: Bounce not found"), each with a "Next time" fix
  from HOW_TO_RECORD.md §9. When the ball pass didn't run at all, one "Not measurable" block with
  the reason (Camera not calibrated, Stumps not visible, Frame rate too low, Ball not found).
- Per-ball reasons come from the engine's warnings, which name balls in their text ("Balls 2, 4
  and 5: …"); see the contract request in the PR.
- One-line honesty note: length accuracy isn't checked yet (needs a validation day); "How accurate
  is this?" is mentioned as text only.
- The ball card's Length field and the Deliveries list show the length too ("Good length · 6.2 m");
  Line stays "Not measurable".

## Speed summary and the ball card's speed (ball speed beta, 2026-10-06)

`Features/Analysis/SpeedSummaryView.swift`, model `CRDomain/SpeedSummary.swift`, engine
`CREngines/BallSpeed.swift` (docs/SPEED.md). A card under the length strip for real (not simulated)
results with a speed or a behind-the-bowler ball pass. Simulated demo speeds have no range and are
never shown as speeds.

- **Never a bare number.** Every speed reads **"≈ 112 km/h · 104–120"**: the estimate, then its
  95 % range, whole km/h. VoiceOver: "About 112 kilometres per hour, likely between 104 and 120".
- Header: "Ball speed" + **Beta** chip; "Speed measured for 3 of 15 balls. Each speed is a likely
  range (95 %)."
- **Median** with its sample size and a badge (domain level from n and mean confidence), shown with
  a *typical* range (the median of each ball's half-width: the balls share the calibration error,
  so the median's range does not shrink with more balls). The badge's "What does this mean?" sheet
  carries "How accurate is this?": **"Not checked against a radar gun yet"**, how the range is made,
  and the ship bar (30 radar balls, 9 in 10 within 5 km/h).
- **Fastest** (a button that selects the ball) with its own range and badge.
- Each measured ball as a 44 pt row ("Ball 2 · ≈ 96 km/h · 88–105") with its badge. Confidence is
  capped at 0.75 (`BallThresholds.unvalidatedSpeedCap`, mirrored by `SpeedSummary.confidenceCap`),
  so at most **Medium** until the radar session.
- **Speed not measurable** grouped by reason ("Ball 3: No bounce seen"), each with a "Next time"
  fix (HOW_TO_RECORD.md §9). When the ball pass didn't run, one block with the reason.
- Footer: "Not checked against a radar gun yet. Each speed is an estimate with its likely range…".
- **Ball card:** a "Speed" field, "≈ 112 km/h · 104–120 · Beta", with the ball's badge (and the same
  accuracy card); "Not measurable" when the ball has none. At accessibility text sizes the field
  wraps instead of truncating.
- Identifiers: `speedSummary.<median|fastest|measured|validation|beta>`, `speedSummary.reason.<reason>`,
  `deliveryCard.speed`, `setupCard.goalNote`.

## Live mode (beta, docs/LIVE_SPEED.md)

`Features/LiveMode/`: Speed or Pitch map goal › Video › **Live mode (beta)**. Owner: Vision Lab
(Ravi) with Tara (capture UX).

- **Calibrate first**: "Calibrate" freezes the camera picture and opens the same six-tap screen
  (Calibration, above). Then "Don't move the phone", or "Raise the phone if you can: it's about
  1.4 m up" under 1.8 m. Recording without the taps works; it says live speed needs them.
- **The card** (`LiveBallCard`): "Ball 4", then the speed in `SpeedCopy`'s words
  ("≈ 112 km/h · 104–120") in volt at 40 pt, the Beta chip and the ball's badge (Medium at most),
  the length ("Good length · 6.4 m"); with no speed, "Speed not measurable" and a one-line fix in
  warning colour ("Bounce not seen: raise the phone"). Solid black at 86 % behind white, heavy
  type: readable in sun. VoiceOver reads the whole ball (`LiveBallText.accessibility`).
- **Running list** under it: median and fastest (with ranges and n), then the previous three
  balls; at accessibility text sizes only the median and fastest.
- **Orientation**: the app stays portrait; on a tripod in landscape the overlay turns with the
  phone (`OrientedOverlay`, as the Camera app's controls), the preview stays level.
- **Chips**: Calibrated / Not calibrated / Phone moved; heat ("Phone warm", "Phone hot") with one
  line saying what it changed. A haptic per ball (success, or warning with no speed). Voice off by
  default (speaker button): "Ball 4, about 112", silenced by the silent switch; VoiceOver users get
  an announcement instead.
- **Phone moved**: "Phone moved: recalibrate. Live results are paused; recording carries on."
- **After stop**: the analysis runs at once (no calibration step); the pipeline step shows
  "Live vs full analysis" (`LiveReconciliationCard`): how many live balls were confirmed, and each
  updated one with the full analysis's value, which is the one kept.
- Identifiers: `source.liveMode`, `setup.ballType`, `liveHUD.<card|median|fastest>`,
  `liveMode.<calibration|heat|guidance|voice|calibrate|record>`, `pipeline.liveReconciliation`.

## Our promise (#13)

`Features/Me/OurPromiseScreen.swift`, words from `marketing/promise.md` (Lena, Maya). Plain text on
one solid card, neutral icons, no volt, no marketing flourish. In Me › Settings › Help and as an
optional row at the end of onboarding ("This is me" step). A unit test keeps the four core points
and bans overclaims ("accurate", "unlimited", "100%", "upload"). Re-check each line whenever the
app changes what it collects or sends.

## Honest wording in the analysis flow

Nothing is uploaded: the video step keeps the file in the app. The button is **Analyse**, the
first pipeline row is **Saving video on this phone**, the header **Analysing on this phone**, and
with the simulated engine the running header already carries `CRSimulatedTag` and says the
deliveries will be example data.

## Camera Link (phase 1: import)

- **Video step:** a third card, **Import from camera**, opens a sheet with two routes: *Files:
  cable or card reader* (the Files picker; we copy, never move, with a progress bar and a
  free-space check) and *Photos*. "Choose from library" also recognises camera files.
- **One question, once:** a silent 30 fps DJI file opens "Was this filmed in slow motion?" with
  *Slow motion 8×*, *Slow motion 4×*, *Normal speed* and *Not sure* (normal, not remembered). The
  answer is remembered per camera and saved with the session; it can't be swiped away.
- **Check screen:** a *Camera* row ("DJI camera · Slow motion 8× → 240 fps", how we know it,
  **Change**) and, for action cameras, a *Field of view* row with a menu (Standard (Dewarp) /
  Wide / Not sure) and a plain warning when it's Wide or unknown.
- **Import card (Home):** "New Osmo Nano clip — analyse?" with the date and file name,
  **Analyse** and a ✕. Only with **Me › Settings › Cameras › Look for new camera clips** on; that
  toggle is the only place we ask for Photos access. Denied: the toggle stays off and says how to
  import by hand. Analyse goes to the session setup (pitch map preselected), then the check.
- Brand names describe compatibility only; SF Symbols, no camera makers' logos or photos.

## Junior privacy and labels (cycle 4e, panel #10)

- **Junior (under 18):** a whole-row toggle in the player editor, captioned "Shares, PDFs and
  follow links show initials only." The profile shows a neutral *Junior · initials on shares* tag
  and the player row says *Junior*. The flag lives on this phone only (`mobile_junior_players`):
  not in backups, sync or the match itself. A deleted player keeps the flag, because their past
  scorecards still name them.
- **What "initials" means:** `initialsOf` in `mobile/src/data/privacy.ts`: the first letter of
  up to three words, accents stripped, digits and emoji dropped ("Seán O'Brien" → "S O"). Follow
  links use the same letters without spaces ("SO"); names in other scripts fall back to Latin
  letters or "X" there, because the Firestore rules accept only A–Z.
- **Every share on the Share screen** (QR code, share code for a match, team or handover, the
  exported file, CSV, PDF) shows juniors by initials. `shareScorecard` privatises every PDF itself;
  other match exports call `shareableMatch(match)` once, right before building output. If the
  junior list can't be read, nothing is shared (fail closed). Portable backups keep full names:
  they restore your own data.
- **Practice clips:** opening a junior's session asks first ("Open a junior's practice clip?")
  unless the current profile is that junior's. Once per visit.
- **Speed spells:** a junior's spell isn't offered for sharing before #9 (DECISIONS 2026-10-06,
  no shareable junior speeds); the card says "Sharing is off for juniors' speeds."
- **Follow links:** next to *Share a live link*, one plain paragraph says who can follow (anyone
  who has the link, including people it's forwarded to, no sign-in, 6 days or until turned off) and what they see (score, team names,
  date, venue, every player by initials). It's the `followAudience` string; a test ties it to
  `syncProtocol.lineup()`. Change both together.
- **Header icons get a word:** `IconButton` takes `text` (one word: *Import*, *More*, *Reload*,
  *Settings*) and `hint`. The word stays through every standard size (xxxLarge included) and
  gives way to a round icon only at the accessibility sizes (`accessibilityTextAt`). The spoken
  label starts with the visible word (WCAG 2.5.3: "More session options"); a test checks every
  IconButton.
- **Not colour alone:** team rows show the short name in the ring; player rows name the team's
  short name next to the ring colour; the live badge says *LIVE MATCH*.
- **Photos scan:** the Camera Link card says what it reads (name, date and length of new videos,
  up to 200 at a time, on the phone) before the toggle asks for access.

## Brand mark and opening

Founder's picks, 2026-10-03: icon **2 · The Strip** and opening **C · Thumb-first** (following light
or dark mode, with B's strip page indicator). Concepts and the reasoning: [`design/brainstorm/`](../design/brainstorm/README.md).
Screenshots: [`docs/screenshots/opening/`](screenshots/opening/).

**App icon.** The 22 yards from above on a mown, floodlit ground; the ball's route is a dotted volt
line and the bounce is drawn as a selected pitch-map marker. Volt marks only the ball. One
1024 universal image plus the iOS 18+ dark (the mark on clear) and tinted (greyscale) appearances
in `AppIcon.appiconset`, all rendered by `design/app-icon/render.sh` (never edited by hand; the
normal icon stays opaque RGB). `design/app-icon/small-sizes.jpg` checks it at 180 to 40 px: the
creases go below 58 px, the pitch-with-a-ball shape carries it. It's a brand mark, not a feature
claim: the app calls the pitch map "Pitch map (length) · Beta", with line and speed "coming".

**Launch screen.** `UILaunchScreen` (in `ios/Config/CrickRoutes-Info.plist`, merged with the
generated keys): the `LaunchMark` tile (the icon at 120 pt) centred on `LaunchBackground` (the
`background` token, light and dark). Static: no text, no animation.

**Welcome pages** (`Features/Account/WelcomePager.swift`, words in `WelcomeText`):

- Made for one hand at the nets: art on top, everything you touch in a bottom sheet
  (`backgroundRaised`, `CRRadius.sheet` top corners). Skip, the strip indicator and Next share one
  row in thumb reach; the hand-off has two full-width 54 pt buttons.
- Three pages: **what it does** (the `CRStripMark` art; scoring, and net-session video with a
  **Beta** chip, and "Pitch map (length)" with a **Beta** chip: needs a quick calibration, accuracy
  not checked yet, line and speed coming), **the promise** (three big "0"
  lines; the sheet repeats the approved promise points from `OurPromise` and links to the full
  Our promise screen), and the **hand-off** (create a profile, continue as a guest, accounts already
  on this phone, cloud sign-in). Skip goes to the hand-off, so the choice is never skipped for you.
- First launch only (`WelcomeGate`, a flag in the app's settings): once someone leaves the first
  two pages, later onboarding (after signing out) opens on the hand-off.
- Follows light and dark mode through the tokens. The art is decorative and hidden from
  VoiceOver: every fact is also in the sheet's text. At accessibility text sizes the art steps
  aside, the sheet scrolls, and the controls stack (Next above Skip). Reduce Motion: pages fade
  instead of sliding. Swipe left and right also pages.
- Honesty: the copy test bans "accurate", "precise", "upload", "simulated", "%" and any number
  but the promise's "0". When length (ball tracking) lands, keep "coming" until the
  tap-calibration screen exists.

`CRStripMark` and `CRStripProgress` (CRDesign, `StripMark.swift`): the brand mark drawn from the
tokens, and a page indicator in which the ball travels down a little strip, one stop per page
(VoiceOver: "Page, 2 of 3"). Use the indicator in place of page dots in any multi-page flow.

## Platform notes

- **iOS:** SwiftUI, SF Pro Rounded numerals, native `TabView`, `.glassEffect` gated to iOS 26.
- **Android:** Compose + Material 3 components themed with these tokens; M3 bottom sheets and
  navigation bar instead of iOS glass; dynamic colour **off** (brand colours carry meaning).
