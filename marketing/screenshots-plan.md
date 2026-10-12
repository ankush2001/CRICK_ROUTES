# App Store screenshots plan (draft)

> **Current context — 2026-10-12:** Unpublished draft material originally written against the native client. The current product is the shared Expo app for Android and iPhone; Android standalone/emulator checks passed, iPhone testing is deferred, and store release is not established. Recheck every availability/privacy claim against [current parity](../docs/migration/parity.md) and [validation](../docs/migration/validation.md) before publication. Implemented beta analytics is not validated accuracy; Firebase is not provisioned.

**Status: draft, needs the founder's yes.** Plan only: nothing is captured yet. Owner: Lena.
Capturing needs the shared simulator (take the lock in `docs/SOCIAL.md`) or the founder's iPhone.

## Rules for every screenshot
- **Only release-verified features.** Real pitch map, ball tracking and speed have migration implementations but incomplete device/accuracy acceptance; do not use them to imply validated measurements. The bundled example analysis
  sessions use the **simulated** engine and show a pitch map, so **don't use them** in store
  screenshots: they would suggest ball tracking we don't have.
- **Example data is labelled.** Demo matches (`-demoLiveMatch`, `-demoFinishedMatch`) use made-up
  players ("Strikers" v "Titans", first names only). Put a small "Example match" note in each
  frame's caption strip. Example teams already carry the in-app "Example" tag.
- **No identifiable minors.** The only real video allowed is the founder's own net session, with
  his consent. No other people's faces in frame; crop or blur bystanders.
- **Captions** are short, plain, and make no accuracy claims. Beta stays beta.
- **Order:** the first three screenshots show in search results, so they carry the story:
  scoring → trust → promise/video.

## Device and sizes
- App Store Connect needs a set for the **largest iPhone size** (6.9", 1320 × 2868 portrait, or
  the 6.5" set); smaller sizes can be scaled from it. **Verify the current required sizes in App
  Store Connect.**
- Our one simulator is **iPhone 17 Pro** (6.3", 1206 × 2622). Options: (a) add an iPhone 17 Pro
  Max simulator on the **same iOS 27 runtime** (no new runtime download, small disk cost); or
  (b) capture on the 17 Pro and frame up to 6.9" in a design tool. **Dev/founder to choose (a) or
  (b).** I recommend (a).
- Clean status bar before capturing:
  `xcrun simctl status_bar "iPhone 17 Pro" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3`
- Capture: `xcrun simctl io "iPhone 17 Pro" screenshot <file>.png`. Dark appearance (the
  "floodlit" look) for all, so the set is consistent:
  `xcrun simctl ui "iPhone 17 Pro" appearance dark`.

## How to launch for each shot
All the flags below are **DEBUG-only** (`App/LaunchOptions.swift` and each feature's
`*Debug.swift`), so use a Debug build (`make run-ios BUILD_DIR=$TMPDIR/cr-lena`).
Always pass **`-uiTesting`**: it runs in a throwaway sandbox, so the founder's own data on the
simulator is never touched. A fresh sandbox starts at onboarding: tap **"Continue as guest"**
(`onboarding.guest`), or add `-seedAccounts` to start signed in as the example "Sam Carter".

```
xcrun simctl launch "iPhone 17 Pro" app.crickroutes.ios -uiTesting <flags…>
```

## The set (8, in order)

| # | Screen | Caption (headline / sub) | Why | Launch flags and steps |
|---|---|---|---|---|
| 1 | **Scoring pad mid-chase** (score, required rate, Undo, big run keys) | **Score ball by ball. One thumb.** / Undo is always there. *Example match* | Scoring is the daily habit and the first thing people search for | `-uiTesting -tab matches -demoLiveMatch -openScoring`, tap "Continue as guest" |
| 2 | **Edit a past ball** sheet, with the change log behind it | **Fix any ball, even after the match.** / Every change is logged for everyone. *Example match* | Answers the loudest scoring complaint (MARKET C4) without naming anyone | `-uiTesting -tab matches -demoFinishedMatch -openScorecard`, guest, tap a ball in the ball-by-ball list → Edit; capture the sheet. Then a second take of the change log |
| 3 | **"Our promise" screen** (#13) | **No ads. Your stats, free forever.** / Your videos stay on your phone. | The promise is our clearest difference | **Only once Mei's screen ships.** Until then use the Me tab with the profile (`-uiTesting -tab me -seedMeProfile`) and put the promise in the caption only |
| 4 | **Share card preview** (innings, story size) | **Share the knock.** / Cards for WhatsApp and Instagram. Players shown by initials. *Example match* | Growth loop; looks good; shows the initials rule | `-uiTesting -tab matches -demoFinishedMatch -openScorecard`, guest, tap Share card (`scorecard.export.card`), pick Innings + Story. Existing references: `docs/screenshots/share-cards/` |
| 5 | **Scorecard with wagon wheel** | **See where every run went.** / Tap the field as you score. *Example match* | Shows depth beyond a basic scorer | `-uiTesting -tab matches -demoFinishedMatch -demoShots -openScorecard`, guest, scroll to the wagon wheel |
| 6 | **Player profile: career stats and form** | **Career stats that are yours.** / Batting, bowling, form and leaderboards. | Stats ownership (MARKET C1, C7) | `-uiTesting -tab teams -seedExampleTeams -openPlayer 1`, guest. The "Example" tag stays visible: keep it in frame |
| 7 | **On-device analysis (beta)** of the founder's own net session: header with the "On-device (beta)" tag, a confidence badge ("Medium · N balls"), head stability / balance, and "Pitch map unavailable" | **Look back at your nets (beta).** / Movement measured on your iPhone, with how sure it is. | The second half of the product, shown honestly, including what it can't do yet | **Real iPhone, not the simulator** (the simulator defaults to simulated data). Founder records a side-on net clip of **himself only**, runs it with Me › Settings › Analysis engine = On-device (beta) (the default on a phone), then captures with the side button. Founder's consent to use his own clip and likeness is needed. If no good clip: drop this shot rather than use simulated data |
| 8 | **My videos / keep videos** (Me › Settings › My videos, "On this phone" note, Save to Photos) | **Your videos stay on your phone.** / Save to Photos only when you choose. | Privacy for parents and players (MARKET C11, P3) | `-uiTesting -tab me -openMeVideos -seedVideoSession`, guest. Check the seeded session shows no simulated pitch map in the thumbnail |

**Alternates** (if one above doesn't look good):
- Backups and restore: `-uiTesting -tab me -openMeSettings`, scroll to Backups. Caption: "Never lose a match."
- Teams QR share: `-uiTesting -tab teams -seedExampleTeams -openTeam 0 -openTeamShare`. Caption: "Add the whole squad with one scan."
- Leaderboards: `-uiTesting -tab teams -seedExampleTeams -teamsSegment leaderboards`.

## Not to capture
- Example analysis sessions (`-openSession ses_nets_pace_01` etc.): simulated, with a pitch map.
- The "Upload and analyse" / "Uploading video" step (simulated; see app-store-listing.md §10).
- Live links, sync, Google sign-in (`-fakeCloud`): not available until Firebase is set up.

## After capture
- Store the PNGs outside git (or in `marketing/screenshots/` only if small and approved by Dev;
  repo size matters).
- Maya checks the set against the rules above before upload.
- Delete `$TMPDIR/cr-lena` and reinstall the latest `main` on the simulator (`make run-ios`).
