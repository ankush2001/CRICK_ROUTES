# UI direction: "Under lights, on the strip"

Written **2026-10-13** by Jai (Design Studio). **Status: proposal.** Mei applies it in
`mobile/src/design` and `mobile/src/components` on `feature/expo-ui-recovery`. The founder
picks the open items in [section 7](#7-decisions-for-the-founder). This document doesn't change
any app code, and it doesn't replace [DESIGN.md](DESIGN.md): the honesty rules, the confidence
badge, the pitch-map encoding and the share-card rules there still apply. It says how the Expo app
should look and feel so that it's at least as good as the SwiftUI app, and more cricket than any
scoring app.

Inputs: [DESIGN.md](DESIGN.md) (floodlit v0.1), [MARKET.md](MARKET.md) (personas P1–P6, competitor
matrix, gaps G1–G5), [IDEAS.md](IDEAS.md) (#10 confidence badge, #11 outdoor scoring mode), the SwiftUI
screens (`ios/CrickRoutes/Features/`, `ios/Packages/CRDesign/`), screenshots in
[`docs/screenshots/`](screenshots/), and the current Expo screens (`mobile/src/app`,
`mobile/src/features`).

---

## 0. Why the Expo app looks worse today

The founder is right. The tokens moved across but the design language didn't. Each point below is
in the current source:

| # | What's wrong | Where | Effect |
|---|---|---|---|
| 1 | **Every action is a filled volt button.** Save, Delete, Cancel, run keys, list rows and "Open Me" all share one style. | `components/ui.tsx` `Button` | Volt stops meaning "the ball you're looking at" and the screen turns into a wall of lime. Delete looks like Save, which is unsafe. |
| 2 | **No tab icons.** | `app/_layout.tsx` `tabBarIcon: () => null` | The tab bar reads as five words and looks unfinished. |
| 3 | **Dark only.** `tokens.ts` keeps only the `dark` values. | `design/tokens.ts` | No day mode for the nets in sunlight, and light-mode users get a night app. |
| 4 | **One layout for everything:** Card → title → grey paragraph → buttons. No big numbers, no micro labels, no section headers. | every feature screen | Nothing tells the eye where to go. The SwiftUI app had one big rounded numeral per block. |
| 5 | **The scoring pad is a flex-wrap of generic buttons** ("Dot", "1", "Wide", "Retire striker hurt" in one row). | `features/matches/MatchScreen.tsx` | The SwiftUI 4-column 78 pt keypad (red OUT, amber extras, outlined Undo) was the app's best screen, and it's gone. |
| 6 | **Selection is a "✓ " text prefix** on a volt button. | `Button`, `Choices` | Chips and segments have no selected state you can see at a glance. |
| 7 | **No surfaces hierarchy:** no hairline stroke, no raised layer, no floating layer. | `styles.card` | Cards melt into the background in dark mode. |
| 8 | **No motion, no haptics.** Nothing responds to a boundary or a wicket. | whole app | Scoring feels like filling in a form. |
| 9 | **Hard-coded sizes and colours** (`fontSize: 28`, `#FFB547`). | `styles` | No type scale to follow, so screens drift apart. |

Most of this is fixed by section 2 (tokens and five component styles) before any creative work.
The concept in section 1 is what makes it more than a port.

---

## 1. Concept

### What the competition looks like

Scoring apps (CricHeroes, CricClubs, Stumps, Play-Cricket Scorer) look like generic sports or
admin apps: white lists, a red or blue brand bar, banner ads, tables of numbers, Material defaults.
Ball-tracking apps (FullTrack AI, Matcha) look like broadcast graphics: neon trajectories on video,
dark HUDs, speed in huge digits. **None of them uses the shapes of the game itself as the
interface**: the 22 yards, the scorer's notation, the rope, the stumps. That's the opening.

### Candidate A: Floodlit, finished

Keep v0.1 as is (turf-black, chalk, one volt accent) and only execute it properly in React Native.

- For: the founder already approved it; lowest risk; the app icon and opening fit.
- Against: dark night palette only reads as "cricket" because of the colours. It's correct
  but not distinctive, and on its own it doesn't fix the day-time nets problem.

### Candidate B: The Scorer's Ledger

A paper scorebook. Cream paper, ink type, ruled lines, and the traditional scorer's notation as
the visual language (dot for a dot ball, W, + for a wide, a circle for a no-ball, triangles for
byes and leg byes). Light first.

- For: completely unlike any app on the market. Club scorers (P5) and older players know the
  notation. Excellent in sunlight.
- Against: risks feeling old-fashioned to Arjun (P1, 24) and Kabir (P3, 13). Paper doesn't suit
  video analysis or dark mode, and analysis is the main product.

### Candidate C: Matchday Kit

Team colours everywhere, condensed scoreboard numerals, jersey-number avatars, an LED-scoreboard
look for the score.

- For: loud, social, good for share cards.
- Against: looks like fantasy and broadcast apps (Dream11-style). Team colours would fight volt's
  single meaning and the contact-result colours. Junior safety gets harder (jersey numbers and
  names on show).

### Recommended: "Under lights, on the strip" (A + the best of B)

> **The app is a net session under floodlights, and the 22-yard strip is its one recurring
> shape.** Volt marks only the ball you're looking at. The ball's route down the strip shows
> progress. The scorer's notation records every ball.

Three rules make it concrete:

1. **Floodlit and Day.** Two equal modes that follow the phone: *Floodlit* (dark, v0.1 colours)
   and *Day* (cream "whites", ink type). Plus a *Sunlight* option on the scoring screen only
   (section 5). The colours keep their meanings in all three.
2. **The strip is the shape.** Every progress, timeline or sequence is drawn as a pitch strip
   with a ball travelling down it: the onboarding page indicator (already `CRStripProgress`), the
   analysis pipeline, the ball strip under the video, an over in progress, a season timeline on Me,
   pull-to-refresh, empty states. One shape, used everywhere, becomes the brand. Nobody else can
   use it without looking like us.
3. **The scorer's notation is the iconography for balls.** Every delivery, in scoring, scorecards,
   "this over", recent overs and share cards, is a small glyph drawn from the real scorebook
   tradition (section 2.6). It's cricket-literate, colour-blind safe by construction (shape first),
   and no scoring app does it.

**Why this one**

- **The founder already likes it.** It keeps the approved palette, icon (*2 · The Strip*) and
  opening (*C · Thumb-first*), so Mei rebuilds rather than restarts.
- **It's unique where it counts.** Competitors own colours and layouts. Nobody owns the strip or
  the ledger glyphs, and both come straight from the game.
- **It carries our strength (G1).** The strip joins the nets and the middle visually: the same
  strip shows a net session's balls and a match's balls, so "technique video ↔ match record" looks
  like one thing, not two features.
- **It fixes daytime use.** Day mode and Sunlight exist for players and scorers outdoors (P1, P5,
  idea #11).
- **It's cheap.** One SVG strip component, one glyph component and two palettes. No custom font is
  required, no new paid asset, no illustration budget.

---

## 2. Visual identity

### 2.1 Colour tokens

All values are solid hex (no alpha for text, so contrast is predictable on any surface). Ratios are
WCAG 2.x contrast, computed on 2026-10-13, against each background. **Every text colour is at least
4.5:1 on every background it can sit on**, including the raised `surfaceHigh`.

**Backgrounds**

| Token | Floodlit (dark) | Day (light) | Use |
|---|---|---|---|
| `background` | `#06100C` | `#F4F2EA` | Screen |
| `backgroundRaised` | `#0C1914` | `#FFFFFF` | Bottom sheets, tab bar, grouped sections |
| `surface` | `#12211B` | `#FFFFFF` | Cards, keys |
| `surfaceHigh` | `#1A2C24` | `#EAE6D8` | Pressed state, nested blocks, selected rows |
| `stroke` | `#FFFFFF14` | `#0B181414` | 1 px hairline round every card and key (decorative, no contrast need) |
| `strokeStrong` | `#7F8C85` | `#737B75` | Outlined buttons, chips, empty glyph slots: at least 3:1 on every background (dark 4.2–5.5, light 3.5–4.4) |

**Text and meaning** (ratios: on `background` / `surface` / `surfaceHigh`)

| Token | Floodlit | Ratio | Day | Ratio | Meaning |
|---|---|---|---|---|---|
| `textPrimary` | `#F2EFE6` | 16.8 / 14.5 / 12.8 | `#0B1812` | 16.2 / 18.2 / 14.6 | Chalk / ink |
| `textSecondary` | `#AEB6AE` | 9.3 / 8.0 / 7.1 | `#46524B` | 7.3 / 8.2 / 6.5 | Supporting text |
| `textTertiary` | `#8C978F` | 6.4 / 5.5 / 4.9 | `#5B665F` | 5.3 / 6.0 / 4.8 | Micro labels, captions |
| `accent` (volt) | `#C8FF2E` | 16.4 / 14.1 / 12.4 | `#3F6B00` | 5.7 / 6.3 / 5.1 | **The ball you're looking at, the one primary action.** Never decorative. |
| `onAccent` | `#0A1406` | 16.0 on volt | `#FFFFFF` | 6.3 on accent | Text on volt |
| `wicket` | `#FF6B6B` | 7.0 / 6.0 / 5.3 | `#B8282A` | 5.6 / 6.2 / 5.0 | Wicket, beaten, destructive |
| `onWicket` | `#1A0606` | 7.1 | `#FFFFFF` | 6.2 | Text on the OUT key |
| `boundary` | `#3DDC97` | 10.9 / 9.4 / 8.3 | `#0B6E47` | 5.6 / 6.3 / 5.0 | Four, six, middled |
| `warning` | `#FFB547` | 11.0 / 9.5 / 8.4 | `#7A4A00` | 6.7 / 7.5 / 6.0 | Extras, edges, low confidence, Edited |
| `simulated` | `#7FD1FF` | 11.5 / 9.9 / 8.7 | `#0A5F8E` | 6.2 / 6.9 / 5.5 | Simulated / Example data only |
| `pads` | `#B79CFF` | 8.5 / 7.3 / 6.4 | `#5E40B5` | 6.5 / 7.3 / 5.8 | Pads (contact result) |
| `noContact` | `#8FA3B0` | 7.4 / 6.4 / 5.6 | `#55646E` | 5.5 / 6.1 / 4.9 | No contact (light darkened from `#5F6F7A`, which was 4.2 on `surfaceHigh`) |

Changes from v0.1 `design/tokens.json`: `textSecondary`/`textTertiary` become solid colours (they
were alpha); light `accent` darkens from `#4B7A00` to `#3F6B00` so volt text passes on
`surfaceHigh`; `wicket` (was `contact.beaten`) brightens slightly in dark (`#FF5D5D` → `#FF6B6B`)
for 5.3:1 on raised surfaces and darkens in light (`#C62D2D` → `#B8282A`); `boundary` is a new
name for `contact.middled` (light `#0E7A4F` → `#0B6E47`); `warning`/`simulated`/`pads` light values
darken a step. **This is a shared-file change** (`design/tokens.json` feeds the preserved Swift
and Android clients too), so Mei or Dev should apply it, with the old values kept in a comment
until the board agrees.

**Ground** (for pitch maps, wagon wheels, the strip and illustrations)

| Token | Floodlit | Day | Note |
|---|---|---|---|
| `turf` | `#0E2419` | `#D5E6D6` | Chalk on turf 14.2:1; ink on turf 14.0:1 |
| `turfStripe` | `#11291D` | `#CCDFCD` | Mown stripes, 1 band per 2 m |
| `pitch` | `#5E4E31` | `#DCC693` | Chalk on pitch 7.0:1 (dark); ink `#3D2F14` on pitch 7.8:1 (light) |
| `chalk` | `#F2EFE6` | `#FFFFFF` | Creases, stumps, rope |
| `pitchLabel` | `#F2EFE6` at 75% | `#3D2F14` | Zone labels: use the solid `pitchLabel` light value, chalk at 75% only on dark pitch |

Volt on the dark pitch is 6.8:1. **Light-mode markers on the pitch:** `accent` on `pitch` is only
3.8:1. That's enough for a marker (non-text needs 3:1) but give the selected marker a 2 px
`textPrimary` outline and never put volt *text* on the light pitch.

**Sunlight palette** (scoring screen only, section 5): background `#FFFFFF`, text `#000000`
(21:1), secondary `#33403A` (10.9:1), accent `#2F5200` (9.0:1), wicket `#A3001B` (8.2:1), keys
with a 2 px black stroke, no tints below 10% luminance difference.

### 2.2 Type scale

**Fonts: the system fonts, nothing to license.** iOS: SF Pro for text and **SF Pro Rounded** for
numbers (`fontFamily: "ui-rounded"` in React Native on iOS; check it on the first device build,
and fall back to the default system font if it doesn't resolve). Android: Roboto (the system font) with
tabular figures. All numerals use `fontVariant: ["tabular-nums"]` so scores don't jitter as they
change.

Optional (founder decision, section 7): load **Nunito** (SIL Open Font License 1.1, free, Google
Fonts) on Android for numerals only, so the rounded scoreboard look matches iOS. Needs `expo-font`,
which is a dependency decision for Dev.

| Token | Size / line height | Weight | Font | Use |
|---|---|---|---|---|
| `score` | 56 / 60 | Bold | Rounded, tabular | The live score only |
| `display` | 44 / 48 | Bold | Rounded, tabular | One hero number per block |
| `largeTitle` | 34 / 41 | Bold | Text | Screen titles |
| `title` | 28 / 34 | Bold | Text | Section hero ("Your batting") |
| `title2` | 22 / 28 | Semibold | Text | Section headers, card titles |
| `headline` | 17 / 22 | Semibold | Text | Row titles, buttons |
| `body` | 17 / 24 | Regular | Text | Paragraphs |
| `callout` | 15 / 21 | Regular | Text | Supporting text |
| `number` | 20 / 24 | Semibold | Rounded, tabular | Stats in rows (CRR, partnership) |
| `key` | 30 / 34 | Bold | Rounded, tabular | Scoring keys |
| `caption` | 13 / 18 | Medium | Text | Dates, sample sizes |
| `micro` | 12 / 16 | Semibold, +0.6 tracking, UPPERCASE | Text | Labels ("PARTNERSHIP", "BETA") |

Nothing under 12 pt. Scale with Dynamic Type (`allowFontScaling` stays on). Keys, the live score
and chip glyphs cap with `maxFontSizeMultiplier` (keys 1.35, score 1.2) and offer a long-press
large view instead, as the SwiftUI keypad did.

### 2.3 Spacing, radius, elevation

- **Spacing** (4 pt grid): `xxs 4 · xs 8 · s 12 · m 16 · l 24 · xl 32 · xxl 48 · xxxl 64`. Screen
  side padding `m` (16); between cards `s` (12); between sections `l` (24).
- **Radius**: `chip 10 · control 14 · key 18 · card 22 · sheet 32 · pill 999`. Use continuous
  corners where the platform supports them (`borderCurve: "continuous"` on iOS).
- **Touch targets**: minimum 48 × 48 pt everywhere, **78 pt tall** for scoring keys, 56 pt for the
  one primary button.
- **Elevation**: no drop shadows on content in Floodlit (they vanish on black). Content cards are
  solid `surface` + 1 px `stroke`. **Floating layers** (tab bar, score header while scrolling, video
  controls, bottom sheets) use `backgroundRaised` at 92% with a blur (`expo-blur` if Dev agrees;
  otherwise solid `backgroundRaised`) and a top hairline. Day mode may add a soft shadow
  (`0 2 8 rgba(11,24,18,0.08)`) on cards.

### 2.4 Components Mei needs first (replaces the one `Button`)

| Component | Look | Rule |
|---|---|---|
| `PrimaryButton` | Volt fill, `onAccent` text, 56 pt, radius `control`, icon left | **One per screen**, in thumb reach |
| `SecondaryButton` | `surface` fill, `strokeStrong` 1 px, `textPrimary` | Everything else that's an action |
| `TextButton` | No fill, `accent` text (Floodlit) / `textPrimary` underlined (Day) | Low-emphasis links ("All sessions") |
| `DestructiveButton` | `surface` fill, `wicket` text and icon; always confirms | Delete, End innings |
| `Chip` / `Segment` | `surface` + `strokeStrong`; selected = `surfaceHigh` fill, 2 px volt (`accent`) stroke and a check glyph; `accessibilityState.selected` | Filters, formats, choices. No "✓ " prefix in the title |
| `Card` | `surface`, `stroke`, radius `card`, padding `m` | Optional `micro` label above a `title2` |
| `StatBlock` | `micro` label + `display` or `number` numeral + `caption` | "One big number per block" |
| `ListRow` | 56 pt min, leading icon or glyph, title + caption, trailing value or chevron | Matches, sessions, players |
| `SectionHeader` | `title2` + optional trailing `caption` | Above groups of cards |
| `Strip` | See 2.5 | Progress, timelines, empty states |
| `BallGlyph` | See 2.6 | Every delivery |
| `ConfidenceBadge`, `SimulatedTag`, `BetaChip`, `StatusChip` | As DESIGN.md | Port them exactly |

### 2.5 The strip (signature shape)

A vertical or horizontal pitch: a `pitch`-coloured trapezoid (top 70% of the bottom width in
perspective, or a plain rectangle when horizontal), chalk crease lines near each end and three
chalk stump dots at the far end. The ball is a volt circle with a 2 px volt ring at 40% opacity.
Completed stops are small chalk dots; the route is a dotted volt line behind the ball.

- **Progress** (determinate only): the ball moves to the stop for the current step.
  `accessibilityRole="progressbar"` with `accessibilityValue={{ min, max, now }}` and words
  ("Step 2 of 4, Finding deliveries").
- **Timelines**: the same strip laid horizontally, one tick per ball or per session.
- Sizes: `mini` (16 × 120, inline), `bar` (full width × 24), `hero` (empty states, 160 × 240).
- Built with `react-native-svg` (already a dependency). No images.

### 2.6 Iconography

**Two sets, both drawn by us in SVG** (so no licence questions and identical on iOS and Android):

1. **UI icons**: a 24 pt grid, 2 pt stroke, round caps and joins, `currentColor`. Tabs: *Home*
   (the strip from above), *Analysis* (a camera with a ball in the lens), *Matches* (a scorebook),
   *Teams* (two caps), *Me* (a helmet). Plus bat, ball (seam line), stumps, wagon wheel, pad,
   share, backup (a shield), camera, play, undo. About 20 icons. Active tab: filled variant +
   `accent`; inactive: outline + `textSecondary`. Never volt-filled except the active tab.
   An alternative is SF Symbols via `expo-symbols` on iOS with Material Symbols (Apache 2.0) on
   Android, but the two platforms then look different and none of them is a cricket shape.
2. **Ball glyphs: the scorer's notation.** One `BallGlyph` (28 pt in "this over", 20 pt in lists,
   32 pt on share cards). Shape carries the meaning; colour only reinforces it.

| Ball | Glyph | Colour | VoiceOver |
|---|---|---|---|
| Dot | Filled dot (•) | `textSecondary` | "Dot ball" |
| 1, 2, 3 | The numeral | `textPrimary` | "1 run" |
| Four | 4 in a rounded square, 2 pt stroke | `boundary` | "Four" |
| Six | 6 in a circle, 2.5 pt stroke, filled tint | `boundary` | "Six" |
| Wicket | W on a filled disc | `wicket` fill, `onWicket` text | "Wicket, bowled" (with kind) |
| Wide | + (runs as a small superscript if over 1) | `warning` | "Wide, 1" |
| No-ball | Runs inside a circle outline | `warning` | "No-ball, 2" |
| Bye | Runs inside a triangle (Δ) | `warning` | "1 bye" |
| Leg bye | Runs inside an inverted triangle (∇) | `warning` | "1 leg bye" |
| Wall/roof (box cricket) | Runs inside a square bracket | `textPrimary` | "Wall, 2" |
| Edited | Any glyph + 6 pt amber corner notch | `warning` | adds ", edited" |

The wide/no-ball/bye/leg-bye shapes follow traditional scorebook practice, so a club scorer reads
them instantly. Show a one-time "Key" sheet from the "this over" row for everyone else.

### 2.7 Data visualisation

Shared rules: draw on `turf`/`pitch` from the ground tokens; chalk for structure; **shape + colour**
for categories (DESIGN.md `encoding.shape`); **fill = confidence** (hollow and 50% at low);
**volt = selected only**; everything else dims to 35% while a filter or evidence reel is active;
every chart has a text equivalent (a list) for VoiceOver and large text.

- **Pitch map**: as DESIGN.md (behind the bowler, batter's stumps at top, compressed length with
  labelled zone bands, mirrored for left-handers). Add mown `turfStripe` bands on the outfield
  either side. Markers 7 pt radius, with a 44 pt hit area. Length strip when line isn't measured:
  bars across the full pitch width, never points.
- **Wagon wheel**: top-down oval ground in `turf` with mown stripes, a dashed chalk 30-yard
  circle, a solid chalk rope, the strip in the centre. Each scoring shot is a chalk line from the
  striker's end: 1–3 runs thin (1.5 pt) ending in a small dot; **four** a `boundary` line (2 pt) to
  the rope ending in a square cap; **six** a `boundary` line (3 pt) that crosses the rope and ends
  in a ring outside it; dismissal (caught) a `wicket` cross at the catch point. Sector labels
  ("cover", "midwicket") in `micro` only at the rim, mirrored for left-handers. Counts per sector
  in the list view below.
- **Session trends (Me)**: dots on a strip-shaped horizontal track, one per session, filled by
  confidence, with a light range band when the domain gives one. No lines connecting low-confidence
  points. Sample size under each dot.
- **Run charts (Manhattan / worm)**: bars in `textSecondary`, wicket overs topped with a W glyph,
  the current over volt. Worm lines 2 pt, one per team, team colour as a 4 pt stripe in the legend
  only.
- **Team colour** is an identity stripe (4 pt, left edge of a card or row, as on share cards), never
  a fill and never volt.

---

## 3. Signature moments

Cheap, short, and explaining something. All use **React Native's built-in `Animated` API** with
`useNativeDriver: true` (transform and opacity only), because `react-native-reanimated` is not in
`mobile/package.json` today. If Dev adds Reanimated later, the same specs map one to one
(`withTiming`, `withSpring`). SVG stroke animations (the rope, the empty state) run on one path
with `Animated.createAnimatedComponent(Path)` and the JS driver; that's fine for a single short
animation.

**Reduced motion everywhere:** read `AccessibilityInfo.isReduceMotionEnabled()` once and listen to
`reduceMotionChanged`; expose it from one `useReducedMotion()` hook in `mobile/src/design`. With it
on, every moment below becomes a **150 ms opacity cross-fade** and the information stays on screen
as text. Nothing loops. Nothing blocks input: the next ball can always be tapped mid-animation.

**Haptics:** `expo-haptics` is not a dependency yet (Dev decision). Until then, no vibration;
React Native's `Vibration` is too crude for this.

| # | Moment | What happens | Motion spec | Reduced motion |
|---|---|---|---|---|
| 1 | **Boundary: "over the rope"** | The score digits roll up to the new total. A chalk arc (the rope) sweeps once round the score header's border. On a six a small ball glyph arcs over the arc. A `FOUR`/`SIX` word in `boundary` replaces the run rate for 1.2 s. Haptic: light impact (when available). | Digit roll: `translateY` 12 → 0 + `opacity` 0 → 1, 220 ms, `Easing.out(Easing.cubic)`. Rope: stroke-dashoffset full → 0, 480 ms, `Easing.out(Easing.cubic)`, then opacity 1 → 0, 200 ms. Six ball: `translateX`/`translateY` along a quadratic arc, 520 ms, `Easing.inOut(Easing.quad)`. | Digits cross-fade 150 ms; FOUR/SIX word shows for 1.2 s; no arc. |
| 2 | **Wicket: "stumps rattled"** | Three chalk stumps beside the score: the two bails pop up and tilt. The header takes a 10% `wicket` tint that fades. The W glyph lands in "this over". Then the "How out?" sheet opens (as now). Haptic: warning notification. | Bails: `translateY` 0 → −6 → 0 and `rotate` 0 → ±18°, `Animated.spring` (`stiffness 260`, `damping 14`), ~300 ms. Tint: opacity 0 → 0.10 → 0, 700 ms, `Easing.out(Easing.quad)`. Sheet opens after 250 ms, not after the whole animation. | Tint cross-fade 150 ms; "WICKET" word stays until the next ball; sheet opens at once. |
| 3 | **Over complete: "into the book"** | The six glyphs of "this over" slide left and shrink into a new over chip at the front of "Recent overs" (runs/wickets). The bowler row updates. | Each glyph: `translateX` to the chip, `scale` 1 → 0.6, `opacity` 1 → 0, 320 ms, `Easing.inOut(Easing.quad)`, staggered 30 ms. The chip: `scale` 0.8 → 1, spring (`stiffness 220`, `damping 18`). | Row cross-fades to empty, chip fades in, 150 ms. "Over 7: 9 runs" announced to VoiceOver. |
| 4 | **Analysis finished: "markers land"** | The pipeline strip's ball reaches the far stumps. The pitch map appears and markers drop onto it in delivery order. The confidence badge arrives last, so honesty has the last word. | Strip ball: `translateY` to the last stop, 300 ms, `Easing.out(Easing.cubic)`. Markers: `translateY` −12 → 0 + `opacity`, spring (`stiffness 180`, `damping 14`), staggered 40 ms, **total capped at 600 ms** (stagger shrinks for big sessions). Badge: opacity 0 → 1, 200 ms, after the markers. | Everything fades in together, 150 ms. VoiceOver: "Analysis ready, 15 deliveries, Medium confidence". |
| 5 | **Empty states: "fresh pitch"** | A hero strip, freshly rolled, with the dotted route drawing itself once from bowler to stumps; one sentence; one button. Different line per screen ("No matches yet. Toss up?", "No net sessions yet. Set up the phone behind the bowler or side-on."). **Never a fake example score or a ghosted preview with made-up numbers.** | Route: stroke-dashoffset, 600 ms, `Easing.out(Easing.cubic)`, once, on first appearance only. | Static strip with the full route. |
| 6 | **Milestone: "raise the bat"** | When a batter reaches 50 or 100 in a scored match, their row in the header gets a volt underline that grows left to right, and the caption reads "50 · 38 balls". It's a record the scorer entered, so no badge. | Underline `scaleX` 0 → 1 (transform origin left), 400 ms, `Easing.out(Easing.cubic)`; stays until the next ball. | Underline appears at once. |

Implementation cost: one `useReducedMotion` hook, one `Strip`, one `BallGlyph`, and four
`Animated.Value`s in the score header. Each moment is roughly half a day for Mei or Theo.

---

## 4. Per-screen notes

The order in each list is the visual hierarchy, top to bottom. "Primary" is the single volt
button. Everything the thumb needs sits in the **bottom 40%** of the screen.

### Home: "Tonight's session"

1. Greeting (`callout`, `textSecondary`) and `largeTitle` **"Your cricket"**.
2. **Live match card**, when a match is unfinished: team badges, `display` score, overs, the last six
   ball glyphs, and **Resume scoring** as the primary button. This beats everything else.
3. **Nets ↔ middle card (our signature, G1)**, only when both halves have real data: on the left
   the latest net session's focus ("Head falls to the off side · Medium · 15 balls", with its badge),
   on the right the matching match fact ("Out caught behind 3 of your last 5 innings", a record, no
   badge), joined by a short strip. One button: "Watch the 6 balls". With only one half, show that
   half and one line saying what would complete it ("Score your next match to link it to this
   session"). Never fill the other half with example data.
4. **Latest session card** with a mini pitch map and badge (as the SwiftUI app).
5. Two big tiles side by side, in thumb reach: **Score a match** (scorebook icon) and **Record nets**
   (camera icon). One of them is primary only when there's no live match: whichever the user did
   last.
6. Recent: matches and sessions together on one horizontal strip timeline (newest on the right),
   then "All matches" and "All sessions" text buttons.

Remove the counts paragraph ("3 teams · 12 players · …"), the separate "Your squad" and "Backups"
cards (they belong in Teams and Me) and the "Bowling speed & spells" button (it belongs in
Analysis).

**Special:** the nets ↔ middle card. No other app can show it.

### Live scoring

1. **Score header** (floating, `backgroundRaised` + blur): team stripe, `score` numeral
   "124/3", overs "(15.2)", CRR or required rate on the right; chase line under it when chasing.
2. Batters (striker marked with a small volt ball, the only volt on screen) and bowler, `number`
   type.
3. **This over** as ball glyphs (2.6), six slots shown as empty chalk circles so you see how far
   into the over you are; then Partnership and Recent overs chips (the SwiftUI `MatchPulse`).
4. **Keypad**, bottom 55% of the screen, 4 columns, 78 pt keys, radius `key`:
   `0 1 2 3` / `4 6 Wd Nb` / `B LB OUT Undo`. Run keys `surface`; 4 and 6 with a `boundary` stroke;
   extras `warning` tint 10% with `warning` text; **OUT** solid `wicket`; **Undo** outlined. No volt
   on any key. Box-cricket wall keys sit above as a fifth row, as in SwiftUI.
5. Overflow menu (top right): swap strike, retire, end innings (destructive, confirm), Sunlight mode,
   share. Rare actions never sit on the pad.

**Primary:** the keypad. **Special:** moments 1–3 and 6; a tap anywhere on the score header opens
the ball-by-ball list with edit, so "fix any ball" (MARKET #2) is one tap away. Keep the
SwiftUI rule that the ball is recorded first and the shot-placement sheet comes after, so the pad
never waits.

### Analysis

1. Header: session name, date, `n balls`, `SimulatedTag`/`BetaChip`, the session `ConfidenceBadge`.
2. **Video** (sticky), with floating glass controls and the timecode.
3. **Ball strip** under the video: the horizontal strip with one tick per delivery coloured and
   shaped by contact result; the current ball is the volt ball. Tap or scrub to jump.
4. Segmented control: **Pitch map · Deliveries · Skills**, then filter chips.
5. **Ball card** for the selected delivery: each field with its badge, "Not measurable" where
   nothing was measured.
6. Insights: focus areas and strengths, each with **"Watch the N balls"** (evidence reel), and a
   **"In your matches"** line when a dismissal pattern lines up (G1), linking to Dismissals.
7. Export, delete and "Live bowling speed camera" go to the overflow menu, not volt buttons in the
   page.

**Primary:** with no session open, **New session** (opens the goal picker: Technique, Pitch map,
Speed beta). With a session open, "Watch the N balls" on the top insight. **Special:** moment 4 and
the pipeline strip while analysing ("Saving video on this phone → Finding deliveries → Measuring →
Done").

### Teams

1. `largeTitle` "Teams", then each team as a card with a 4 pt team-colour stripe, short name,
   player count, last result.
2. Inside a team: a **team sheet**, players listed as a batting order (1–11) with an initials disc
   (team colour ring, initials in `textPrimary`), role icon (bat, ball, gloves) and one career
   number (runs or wickets; records, so no badge).
3. Player profile: career `StatBlock`s, best knock (with "Share best knock"), dismissals breakdown,
   and a **"From the nets"** section linking their analysed sessions (G1).
4. Run leaders as a ranked list with glyph-style rank numerals.

**Primary:** **Add player** inside a team; **New team** on the list when there are none. Edit and
Delete move into the player/team screen's overflow (Delete destructive, confirm). **Special:** the
team sheet. It looks like the one pinned in the pavilion, not a contacts list. Juniors: initials by
default (see guardrails).

### Me

1. Profile header: name (or initials), "Local profile" / "Signed in" status chip. No photo by
   default.
2. **Season strip**: a horizontal strip with every match innings (glyph: runs) and every net
   session (camera tick) in date order. Tap one to open it. Real items only; empty state is moment 5.
3. **My practice progress**: trends per skill (2.7), each with its badge and sample size.
4. Career numbers (records): innings, runs, average, strike rate, best, as a row of `StatBlock`s.
5. **Your data**: backup status ("Last backup: today, on this phone") with **Back up now**,
   export/import, cloud sign-in, contacts and invitations, settings.
6. **Our promise** row, then Delete account and data (destructive, confirm, at the bottom).

**Primary:** **Back up now**, only when the last backup is older than 7 days or never; otherwise
there's no volt button here at all. **Special:** the season strip, nets and matches on one line,
which is the whole product in one picture.

---

## 5. Guardrails

**One-handed use at the nets**
- Every frequent action in the bottom 40% (keypad, primary button, tab bar). Destructive and rare
  actions at the top or in menus, never next to a frequent key.
- 48 pt minimum target; 78 pt scoring keys with 8 pt gaps; no swipe-only actions (every swipe has a
  button too).
- No long-press required for anything essential.

**Outdoor sunlight**
- Day mode follows the phone; **Sunlight mode** (scoring only, toggle in the overflow, remembered
  per device) switches to the Sunlight palette (2.1): pure white, black text, 2 pt key strokes,
  heavier weights (keys Heavy, labels Bold), no tints or blur.
- Status chips over the camera stay solid black at 86% with white heavy text (as DESIGN.md live
  mode).
- Never rely on volt on white for meaning: in Day and Sunlight it's the darker `accent`.

**Large text**
- All text scales. Rows wrap rather than truncate; `StatBlock`s stack vertically at accessibility
  sizes; charts step aside and their lists carry the data.
- Keys, score and glyphs cap (2.2) and offer a large view on long press.
- Test at the largest accessibility size in both modes before each PR (Ivy's checklist).

**VoiceOver (and TalkBack)**
- Every glyph, chart, key and badge has a spoken label (2.6 table, DESIGN.md badge wording).
- Score header is one element: "Riverside 124 for 3, 15.2 overs, need 41 from 28 balls".
- Moments announce their result (`AccessibilityInfo.announceForAccessibility`): "Four. 128 for 3",
  "Wicket, caught", "Over 16, 9 runs".
- Decorative art (empty-state strip, onboarding art) is hidden; its facts are in text.
- Focus order follows the visual hierarchy in section 4.

**Junior safety** (DECISIONS #7, #9)
- Players appear by **initials** on shared cards and in any view that could be shown to others; no
  photos, ages, schools or venues on screen by default.
- Celebrations are about the ball, never about a named child (no "Kabir smashed it!" copy).
- No leaderboards that rank juniors publicly; run leaders stay inside the user's own teams.

**No fake data**
- Empty states never show example scores, ghosted charts or placeholder players.
- Example and simulated content always carries `SimulatedTag` / "Example data" (blue), in every
  mode, on every card and share image.
- No measured number without its `ConfidenceBadge`; scored records (runs, wickets) never get one.
- Animations never imply precision: markers land where the data says; no animated counters for
  measured values (only for scored runs).
- No celebration for a measured value: no "fastest ball!" burst, no speed confetti. Speeds stay
  beta, ranged and unranked (DECISIONS 2026-10-06, honest-speed rules). Celebrations are for scored
  events only (boundaries, wickets, milestones).

---

## 6. Hand-off order for Mei

1. Tokens (2.1–2.3) in `mobile/src/design`, both modes, with `useColorScheme` and a
   `useReducedMotion` hook.
2. The components in 2.4, then swap every screen's `Button` for the right variant (fixes problems
   0.1, 0.6, 0.9).
3. Tab icons (2.6.1) and the floating tab bar (0.2).
4. Scoring keypad and score header (section 4) with `BallGlyph`.
5. `Strip`, empty states and the pipeline (moment 4, 5).
6. Home nets ↔ middle card, then the remaining moments.

**Mockup.** A static sketch of the recommended direction (Home in Floodlit, live scoring in
Floodlit just after a four, live scoring in Sunlight mode after a wicket, and the glyph key with
the pipeline strip). Every number in it is labelled example data. Source:
[`mockup.html`](screenshots/ui-direction/mockup.html) (plain HTML, open in any browser).

![UI direction mockup](screenshots/ui-direction/overview.png)

It's a sketch for direction, not a pixel spec: the tokens and rules in this document win where
they differ.

---

## 7. Decisions for the founder

1. **Direction:** approve "Under lights, on the strip" (recommended), or choose A (floodlit only)
   or B (scorer's ledger).
2. **Token changes** to the shared `design/tokens.json` (2.1). They also affect the preserved
   SwiftUI and Android clients. Approve, or keep them Expo-only in `mobile/src/design`.
3. **Dependencies** (Dev to confirm, no cost): `expo-haptics` (moments feel right), `expo-blur`
   (floating layers), optionally `react-native-reanimated` (smoother, not required) and `expo-font`
   + Nunito (OFL) for Android numerals.
4. **Custom icons vs SF Symbols:** draw our own ~20 cricket icons (recommended, consistent on both
   platforms) or use SF Symbols + Material Symbols (faster, generic).
5. **Sunlight mode** on the scoring screen in this cycle (it delivers idea #11), or later.
6. **Ball glyphs:** use traditional scorebook notation (recommended) or plain numbers with
   colours. Worth five minutes with one club scorer (P5) before shipping.
