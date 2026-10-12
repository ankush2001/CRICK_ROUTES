# Brainstorm: app icon and opening screen

> **Current context — 2026-10-12:** The original design decision and rendered alternatives below are preserved. Current app styling is React Native (`mobile/src/design/tokens.ts`) using shared design inputs; original Swift rendering utilities remain reference tools.

**Status: decided 2026-10-03, and built.** The founder picked icon **2 · The Strip** and opening
**C · Thumb-first** (following light or dark mode, with B's strip page indicator), and approved the
promise wording. The build is described in docs/DESIGN.md › Brand mark and opening; the icon is
rendered by `design/app-icon/render.sh`. This folder is kept as the record of the options.
Owner: Mei (Design Studio). Written 2026-10-02. The name is **Crick Routes** (DECISIONS.md, 2026-10-02).

Everything is drawn in code from the CRDesign tokens (`design/tokens.json`): no stock art, no
paid image tools, no logos or real people. To re-render: `bash design/brainstorm/render.sh`
(macOS with Xcode tools, python3 with Pillow; about 1 minute; build files go to
`$TMPDIR/cr-design` and are deleted afterwards).

| Folder | What |
|---|---|
| `icon-generators/IconMarks.swift` | The four marks, drawn on a 1024 grid, in three appearances (default, dark, tinted) |
| `icon-generators/main.swift` | Writes the 1024 masters and the preview sheets |
| `screen-generators/main.swift` | The opening-screen mockups (SwiftUI, rendered with `ImageRenderer` at 3x) |
| `icons/` | `*-preview.jpg` = sheets; `icons-lineup.jpg` = all four side by side (the 1024 PNG masters were removed after the pick; `render.sh` makes them again) |
| `opening/` | `*-overview.jpg` = the four screens of one concept side by side (the full-size PNGs were removed after the pick; `render.sh` makes them again) |

![All four icons](icons/icons-lineup.jpg)

---

## App icon: four concepts

Shared rules: dark "floodlit" ground (`background`, `turf`), chalk lines (`textPrimary`), and
**volt (`accent`) only on the ball**, the same thing it marks in the app. No words, except the
monogram in concept 4. Each preview sheet shows the icon at 180, 120, 87, 58 and 40 px on light
and dark wallpapers, in a home-screen row with its label, and the iOS 18+ dark and tinted
appearances. 58 px is 29 pt at 2x (Settings and Spotlight), the size the brief asked to stay readable at.

### 1 · Wagon Wheel: "Your shots as routes from the crease; the volt one clears the rope."

![Wagon Wheel](icons/icon-1-wagon-wheel-preview.jpg)

- **Idea:** the wagon wheel every scorer knows, seen from above: field, pitch, shots fanning out
  from the batter. One shot is volt and lands past the rope. The "routes" in the name, taken literally.
- **Brand tie:** routes; the scoring shot map; the floodlit palette.
- **Pros:** the most literal reading of the name; obviously cricket to cricketers and not clip art;
  works in all three appearances.
- **Cons:** at 40 px the chalk lines blur into "a clock" or "a compass"; non-cricket people won't
  read it; the busiest of the four.

### 2 · The Strip: "The 22 yards from above, with the ball pitching where the app shows it."

![The Strip](icons/icon-2-the-strip-preview.jpg)

- **Idea:** the pitch top-down in broadcast perspective, creases and stumps at each end, mowing
  stripes on the turf. The ball's route is a dotted volt line, and the bounce is drawn exactly as
  a selected ball on the app's pitch map (volt marker plus volt ring).
- **Brand tie:** "the 22-yard strip from above" and "nets to middle"; the pitch map is the app's
  signature screen; the warm pitch is "the one warm surface on screen" from DESIGN.md.
- **Pros:** the most distinctive on a home screen (warm tan on dark green; most sports apps are
  one flat colour); reads at 40 px as "pitch with a ball on it"; the marker language ties the
  icon to the product.
- **Cons:** the most detail of the four (creases vanish below 58 px, which is fine because the shape
  carries it); shows the pitch-map look while on-device ball tracking is still "coming" (it's a
  brand mark, not a feature claim, but Maya should agree); the tinted variant is flatter than the others.

### 3 · Stumps Under Lights: "Three stumps in silhouette against the floodlights."

![Stumps Under Lights](icons/icon-3-stumps-under-lights-preview.jpg)

- **Idea:** a volt disc (floodlight, or the ball) with three stumps and bails cut out of it, standing
  on a chalk crease. The stumps are true cut-outs, so they work in the dark and tinted variants too.
- **Brand tie:** the floodlit theme; "stumps as a monogram" (three strokes, like ||| ).
- **Pros:** the boldest and clearest at every size, including 40 px and tinted; calm, premium,
  one idea; iconic enough for a launch screen, a watermark and a favicon.
- **Cons:** stumps are the most common cricket symbol, so it's less ownable than 1 or 2; nothing
  says "routes" or "analysis"; a lot of volt (fine for the brand, but it's the loudest icon).

### 4 · CR Route: "A C and an R whose leg runs on as the ball's route."

![CR Route](icons/icon-4-cr-route-preview.jpg)

- **Idea:** a geometric chalk monogram; the R's leg turns into a dotted volt route that ends in the ball.
- **Brand tie:** the "CR" mark; routes; reads like a kit badge.
- **Pros:** the most "brand" of the four and the easiest to reuse (stamp on share cards, merch, a
  social avatar); very clean at small sizes.
- **Cons:** says nothing about cricket until you know the name; letters in an icon age quickly and
  depend on the name staying "Crick Routes"; the route dots are lost below 58 px.

---

## Opening screen: three concepts

Each concept shows (a) the launch screen, (b) welcome 1: what the app does, (c) welcome 2: the
promise, and (d) the hand-off into the existing onboarding (create a profile or continue as a
guest, as `OnboardingFlow` does today). The marks are interchangeable: each concept uses a
different one only to show it in place.

**Honesty in the copy:** on-device analysis carries a **Beta** chip, ball tracking and pitch maps
are written as **"coming"**, and the pitch-map picture in B carries the blue **Example** tag. The
promise lines are Lena's draft in `marketing/promise.md` (points 1 to 3 plus the footer), which
still needs the founder's yes before it ships.

**The launch screen is one static picture:** iOS shows a background colour and one centred image
(`UILaunchScreen`) while the app loads, with no text and no animation. In all three concepts that's
the icon tile on `background`. Welcome 1 starts with the tile in the same place, so the hand-over
looks seamless; any motion (routes drawing in, the ball moving) happens in SwiftUI after launch and
falls back to fades with Reduce Motion.

### A · Floodlit: always dark, like a night session and the share cards

![Concept A](opening/opening-a-floodlit-overview.jpg)

- **Idea:** big rounded headline, one card per idea, the primary button at the bottom, a faint
  volt floodlight glow at the top. Always dark, like the share cards.
- **Pros:** the strongest brand moment; matches the share cards people will already have seen on
  WhatsApp; the most room for honest detail (each line of the promise has a sentence under it).
- **Cons:** ignores the phone's light mode, which goes against "support light and dark mode" (share
  cards are an image, the onboarding isn't); text-heavy at large Dynamic Type sizes (it scrolls);
  the hand-off screen is mostly empty (today's "Already on this phone" accounts and the Google
  sign-in row would fill it).

### B · Nets to Middle: follows light or dark mode (light shown); the pitch map is the picture

![Concept B](opening/opening-b-nets-to-middle-overview.jpg)

- **Idea:** a top illustration card (the strip with net walls and example pitch-map markers, then
  "your video stays on this phone"), text under it, and a page indicator that is a little 22-yard
  strip with the ball travelling down it. The hand-off shows the first profile fields straight away.
- **Pros:** follows the system appearance; the most readable outdoors in daylight; teaches the
  pitch-map marker language before the user ever opens an analysis; pairs naturally with icon 2.
- **Cons:** the illustration shows the pitch map, which on-device analysis can't fill yet (it's
  tagged Example, but some will still read it as a promise); the most new drawing code to build and test
  in both appearances; the promise is shortened to three lines.

### C · Thumb-first: art up top, everything you touch in the bottom half

![Concept C](opening/opening-c-thumb-first-overview.jpg)

- **Idea:** made for "one hand free at the nets". Every control sits in a bottom sheet within thumb
  reach: Skip, the page dots and Next on one row; on the hand-off, two 56 pt buttons. The top half
  is art: the routes on welcome 1, and on welcome 2 the promise as three big numerals ("0 ads, 0
  paywalls on your own stats, 0 videos uploaded unless you share them") in the "big numbers, few of them" style.
- **Pros:** the fastest (Skip or Next without moving your grip); the least text; the bottom sheet
  grows upward at large text while the art shrinks, so it holds up at accessibility sizes; the
  same pattern can host the "How to record" card later.
- **Cons:** the "0" lines are punchy and need Maya's honesty check (each one is backed by
  `marketing/promise.md`); less room to explain each promise; dark-only as drawn (easy to fix, see below).

---

## Recommendation (Mei)

- **Icon: 2 · The Strip.** It is the one that belongs to Crick Routes rather than to cricket in
  general: it's the app's own pitch-map language, it stands out on a home screen, and it still
  reads at 40 px. Runner-up: **3 · Stumps Under Lights** if the founder wants the boldest and simplest
  mark (it wins at tiny sizes and in tinted mode).
- **Opening: C · Thumb-first, following the phone's light or dark mode** (as B does), with the chosen
  icon on the launch screen and, if the icon is The Strip, B's "ball travels down the strip"
  page indicator in place of dots. It is the fastest for a player at the nets and the most robust at
  large text; A's longer promise sentences can sit behind a "Read our promise" link that opens
  the full Me › Our promise screen being built on `feature/how-to-record`.

## What the build step involves (after the founder picks)

One PR on `feature/opening-screen` (Mei), after `feature/how-to-record` merges, because both touch onboarding.

1. **AppIcon** (`ios/CrickRoutes/Assets.xcassets/AppIcon.appiconset`): one 1024 universal image
   plus the iOS 18+ **dark** and **tinted** appearances, all rendered by `icon-generators`
   (the dark one with a transparent background, the tinted one greyscale). Update `Contents.json`
   with the `appearances` entries. Xcode builds the smaller sizes. Masters must stay opaque RGB.
2. **Launch screen:** replace `INFOPLIST_KEY_UILaunchScreen_Generation = YES` with a
   `UILaunchScreen` dictionary (`UIColorName` = a new `LaunchBackground` colour asset with light
   and dark values, `UIImageName` = a `LaunchMark` image set), not a storyboard. This is in
   `ios/tools/gen_pbxproj.py` / the generated project, which is a **shared file**: Dev or the integrator applies it.
3. **Welcome views:** `Features/Account/Onboarding/WelcomePager.swift` (new) in front of the current
   welcome step in `OnboardingFlow`, for `.firstLaunch` only. Skip keeps today's behaviour (continue
   as guest). Copy goes in a small `WelcomeText` type so it can be unit-tested, like `ConfidenceBadgeText`.
   Reduce Motion: fades only. Large text: the sheet scrolls and the art hides at accessibility sizes.
4. **Tests:** unit tests for `WelcomeText` (beta and "coming" wording present, no accuracy numbers,
   promise lines match the approved copy); a UI test for first launch → Next → Next → "Continue as a
   guest" and for Skip, using new identifiers `welcome.next`, `welcome.skip` (and keeping
   `onboarding.createProfile` / `onboarding.guest`); a check that the AppIcon set has all three appearances.
5. **Docs:** a "Brand mark and opening" section in `docs/DESIGN.md`; then delete or archive this folder's PNGs.

## Decisions needed

- **Founder:** pick an icon (1 to 4) and an opening concept (A, B or C), or a mix.
- **Maya:** honesty review of the icon (if 2, which shows the pitch-map look) and of C's "0" lines.
- **Founder:** final yes on the promise copy (`marketing/promise.md`), which the welcome screens reuse.
