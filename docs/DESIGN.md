# Crick Routes — Design language v0.1

Tokens: [`design/tokens.json`](../design/tokens.json) (source of truth for both platforms).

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
  (side-on), Pitch map (behind the bowler), Speed (**Coming soon**, disabled, D1). The goal *is*
  the camera position (`RecordingGoal.cameraPosition`); behind the batter and "not sure" stay
  available under "Already filmed from another angle?" for imported videos.
- **Setup card.** A diagram drawn with `Canvas` (turf, pitch, chalk stumps and creases, volt
  phone and dashed distance line), then the facts as Dynamic Type text (the diagram's own labels
  are fixed size, so the numbers are always repeated beside it and in its VoiceOver label).
  "Why so high?" behind the bowler. A "How to record" button and a plain "Next: calibration, coming
  with ball tracking" line: no calibration UI until Ravi's tracker lands.
- **Checklist** on the Video step: six optional ticks (tripod, 240 fps with per-iPhone notes,
  both stumps, light, ball, 3 GB free). Nothing is blocked; partial ticks show "Some balls may not
  be measurable" in warning colour. "Skip" folds it to "n of 6 ticked".
- **Live chips** in Capture Coach (`CRStatusChip`, always dark over the camera): Stumps (manual
  tick until detection), Level (Core Motion roll, green ≤2°, amber ≤5°, red beyond), fps (240 green,
  120 amber), Steady (gyro, red while moving, green after 1 s still), Storage (3 GB+ green, 1–3
  amber). One line under them gives the fix for the worst chip. **Advisory only, never blocks
  recording.** The light chip waits for thresholds from test clips.
- **Guide** (`HowToRecordGuide`): §1–8 as cards, from the setup card, the Video step and
  Me › Settings › Help. Pitch map and speed are described as coming; no accuracy promises.

`CRStatusChip` (CRDesign): good / fair / poor / unknown, each with its own symbol
(checkmark, triangle, octagon, dashed circle) so colour is never alone; VoiceOver reads
"Level, good". Use it for any live green/amber/red check.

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
claim: pitch maps are still "coming" in the app's words.

**Launch screen.** `UILaunchScreen` (in `ios/Config/CrickRoutes-Info.plist`, merged with the
generated keys): the `LaunchMark` tile (the icon at 120 pt) centred on `LaunchBackground` (the
`background` token, light and dark). Static: no text, no animation.

**Welcome pages** (`Features/Account/WelcomePager.swift`, words in `WelcomeText`):

- Made for one hand at the nets: art on top, everything you touch in a bottom sheet
  (`backgroundRaised`, `CRRadius.sheet` top corners). Skip, the strip indicator and Next share one
  row in thumb reach; the hand-off has two full-width 54 pt buttons.
- Three pages: **what it does** (the `CRStripMark` art; scoring, and net-session video with a
  **Beta** chip, "Ball tracking and pitch maps are coming"), **the promise** (three big "0"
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
