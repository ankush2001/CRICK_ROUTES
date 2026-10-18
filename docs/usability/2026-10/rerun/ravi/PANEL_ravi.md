# Usability panel rerun (after 4a and 4b): Ravi Uncle (54, club scorer)

> These are AI role-play results, not real users.

**Persona:** reading glasses (text size `accessibility-extra-large`), dark appearance, one thumb. Scores on paper, distrusts apps, hates hidden menus, gives up after being lost twice.

**Setup:**
- iPhone 17 Pro simulator, dev client served by Metro.
- Shared-phone data from earlier sessions was present: Mumbai v Chennai matches and a simulated nets session.
- Session ran 17:08–17:30 IST, 2026-10-17.
- The Mac's load average started around 60, so input lagged 3–10 seconds and some typed characters were dropped. Lag is not counted as an app issue.
- The text size and appearance changed live without a relaunch.

## Task table

| # | Task | Success | Taps (+ swipes) | Time | Ease now | October | Change |
|---|------|---------|-----------------|------|----------|---------|--------|
| 1 | Set up a first match | Yes | 9 (+12) | ~5 min | 3 | 2 | **Better**: "QUICK MATCH · Score now, name players later" means two names and go, not the long form. Toss words still break. |
| 2 | Score an over with a four (where it went), a wide and a wicket | Partial: wicket undone, over not finished | 14 (+6) | ~6 min | 2 | 3 | **Worse**: run-key numbers are tiny and nearly invisible. The total is now visible and the shot list is better, but I got stuck at the new batter. |
| 3 | Fix a wrong ball | Yes | 8 (+14) | ~5 min | 3 | 1 | **Much better**: "Fix ball 0.3" uses big run buttons, shows "Will change: 0 → 2 runs.", and marks the ball "Edited". The error message vanishes too quickly. |
| 4 | Find a batter's wagon wheel | No: gave up (lost twice) | 3 (+12) | ~3 min | 1 | 2 | **Worse/same**: the panel is still cramped, and tapping a team still opens "Edit team". |
| 5 | Find where to record or import nets video | Yes | 1 (+3) | <1 min | 4 | 4 | **Same**: "Record your nets", "Open camera" and "+ Import a video". |
| 6 | Find "what should I practise" | Partial | 3 (+4) | ~2 min | 3 | 1 | **Better**: advice is in a nets session from Home: "Work on getting your front foot down earlier…". It's example data, and there's no heading saying "practice". |
| 7 | Share the scorecard (stop at the share sheet) | Yes | 4 (+5) | ~2.5 min | 3 | 3 | **Same**: still inside "…", still grey with no progress message, still a code as the file name. |

**Overall: 2.5 / 5 (October: 2 / 5).** "Fixing a ball is now how I'd do it in my book, and the total stays at the top. But I can't read the numbers on the run buttons any more, and that's the one thing I press every ball."

## Think-aloud by task

### 1. Set up a match (better)
- The Matches tab heading still wraps as "Matche / s" (01).
- The bottom tabs now show **icons only, no words**. In October they were truncated ("Anal…"); now there's no text at all. "Which picture is Teams?"
- I had to scroll past all the old matches to reach **"QUICK MATCH · Score now, name players later"**, with "Team 1 name: e.g. Aces" and "Team 2 name: e.g. Bees" (02). That's what I want, but it's hidden under the list on a shared phone with many old matches.
- I typed "Sunday XI" and "Railway CC". The lag dropped letters, so I got "Sunday X" and "Railway" (not the app's fault).
- Placeholder players ("SX Player 1", "RAI Player 1") let me start without typing 22 names. Good.
- The toss screen still breaks words: **"Choo / se to / bat"** and **"Choos / e to / bowl"** (03). "Advanced corrections" is still there.
- New: the scoring screen is **bright white while the rest of the app is dark**. The jump hurt my eyes.

### 2. Score an over (partial, worse)
- **The total now stays at the top: "SX 0/0 (0.0) · SX Player…".** That's a big improvement on October.
- **The run keys have lost their numbers.** At my text size, 0, 1, 2, 3, 4 and 6 are tiny specks at the bottom edge of each key (04). Only "Wd", "Nb", "B", "LB", "OUT" and "UNDO" are readable. I tapped by position, guessing the order 0-1-2-3 / 4-6. In October these said "4 four" in big letters. **This is the worst new problem.**
- I scored a 1, then a four.
- **"Where did it go?"** is now a list: "Straight · STRAIGHT", "Mid-off · OFF SIDE", "Cover · OFF SIDE"… with **"Skip"** and "Map" visible (05). Much better than the cut-off map. I said Cover, and later the panel showed "Cover — 4 100%". The title still sits under the clock ("Where" overlaps 5:15).
- Wide: one tap on "Wd". Fine.
- OUT → Bowled → record: the score went to **"SX 6/1 (0.4)"**.
- Then the screen said **"Choose the next batter above to carry on."** But "above" was squeezed to a sliver, and every key went pale and unusable (06). I couldn't find the batter list, so I pressed **UNDO**. The yellow "undone" banner then pushed things around (07). My wicket was gone, and I never finished the over. **Lost once here.**

### 3. Fix a wrong ball (much better)
- I still had to scroll the inner panel (about 10 swipes) to reach "Ball by ball". I didn't know I could tap the score header.
- Tapping ball 0.3 opened **"Ball 0.3 · SX Player 2 · ‹ All balls · Fix ball 0.3 — Tap what really happened. The score updates everywhere. RUNS OFF THE BAT [0][1][2][3][4][5][6][7]"** (08). Big buttons I can read. 👍
- I tapped 2. At the bottom: **"Will change: 0 → 2 runs."** and a green **"✓ Save fix"**. Plain English.
- I pressed Save, and it didn't close. Twice. A brown box flashed (09): **"! That mix of runs, extras and wicket can't happen on one ball (for example…"**, then the sheet jumped back to the top and the message was gone. I only found the cause by scrolling: **"Wide"** was still selected under extras. "Why didn't it tell me where?"
- I set extras to None. The summary now read **"Will change: 0 → 2 runs; wide → no extra."**, which is perfect. Save fix → "Innings 1, ball by ball" with the ball marked **"2 Edited"**, and the total went to **SX 7/0 (0.4)**. I can see it took. Big improvement on October's "Nothing changed."
- Minor: the over header is cut off on the right: "OVER 1 · RAI PLAYER 1 7…".

### 4. Batter's wagon wheel (gave up)
- Inside the scoring panel I scrolled past "1–3 runs · Four · Six", "Off 100% · Leg 0%" and "Cover — 4 100%", but the panel is only about 70pt tall at my text size and kept overshooting to "not out / SX Player 2 6". I never saw the wheel or a batter chip. **Lost once.**
- Tapping the Teams tab icon from the scoring screen **did nothing**. I had to press back first.
- Teams → Mumbai Strikers opened **"Edit team"** with "Team name", "TEAM COLOUR" and "Save team" (10), the same as October. There's no player page or stats. **Lost twice, so I gave up.**

### 5. Nets video (same)
- The camera tab icon opens "Analysis · NEW SESSION · Record your nets · 1. Set up the phone…", with "Open camera" and "+ Import a video" further down. One tap.
- The same jargon is still there: "240 fps and live speed aren't connected to this camera yet, so for ball speed record in the Camera app's Slo-mo and import it."

### 6. "What should I practise" (better)
- Home now has a big live score card ("SX 7/0 (0.4)", THIS OVER 1 [4] 2 •, "Resume scoring") and a "Record nets · Analyse your batting" card.
- Below that, **section headings are cut in half** (11): "Recent" and "T…" show only their top half.
- I opened "Nets · 20 Sep · 84 balls · Example data · SIMULATED". Scrolling down, I found: **"…contact was estimated as late or missed on 7 (44%), compared with 22% on other balls. Work on getting your front foot down earlier and letting the ball come under your…"** (12). That's practice advice. But it's buried in a simulated session, and there's no heading called "What to practise". I only found it by luck.
- Further down Home, the **live-match cards draw half-letters**: "LIVE", the team names, the score "10/…" and the "Resume" button text are all sliced (13). I couldn't read which match was which.

### 7. Share the scorecard (same)
- Matches → match → **"…"** → "Match actions": "Retire striker hurt", **"Share match / PDF"**, "Reload saved match", "End innings early". It's still hidden behind "…". The labels are bigger now.
- My tap on the Matches list opened the Mumbai v Chennai match, not mine. The cards are tall at my text size, and it's easy to land on the wrong one.
- On "Share & import" I tapped "Share scorecard (PDF)". All the buttons went **grey and dashed for about 10 seconds with no "Preparing…" message** (14).
- The share sheet's file name was still a code: **"800C5085-2280-4F9F-ADC8-97278… PDF Document · 26 KB"** (15).

## Confusing on-screen text (quotes)
- "Choo / se to / bat", "Choos / e to / bowl", "Matche / s": broken words
- "Choose the next batter above to carry on." (nothing visible above)
- "That mix of runs, extras and wicket can't happen on one ball (for example…" (flashes, then disappears)
- "Advanced corrections"
- "240 fps and live speed aren't connected to this camera yet…"
- "Share scorecard (CSV)"
- File name "800C5085-2280-4F9F-ADC8-97278…"
- Run keys "0 1 2 3 4 6": unreadable specks

## Top 3 frustrations now
1. **Run-key numbers are unreadable at large text** (new). The most-pressed buttons in the app show tiny digits at the bottom edge. Only extras, OUT and UNDO are legible.
2. **The scoring panel is still a cramped porthole.** The new-batter picker, ball list and wagon wheel live in a strip about 70pt tall. "Choose the next batter above" points at something I can't see, and the keypad locks until I find it. I couldn't reach the batter wagon wheel.
3. **Hidden doors are still there.** Tapping a team opens "Edit team" with no player stats. Share is behind "…". The tabs have no words. "What to practise" is buried inside a simulated nets session with no heading.

## What got better
- **Fixing a ball** (October's worst task): big run buttons, "Will change: 0 → 2 runs; wide → no extra.", "Save fix", an "Edited" tag, and a total that updates.
- **The total is always visible** at the top of scoring ("SX 7/0 (0.4)").
- **Quick match** ("Score now, name players later") with placeholder players.
- **The shot sheet** is now a readable region list with a visible "Skip".
- **Home shows the live score and THIS OVER** with "Resume scoring".
- **Practice advice exists** in plain words ("Work on getting your front foot down earlier…").
- "Match actions" labels are large and clear.

## New friction since October
- Run-key digits shrank to specks (04). Likely from the large-text changes in 4a.
- Home live-match cards and section headings render as sliced half-text (11, 13).
- Tab bar shows icons only, with no labels.
- Tab bar taps are ignored while on the scoring screen.
- The scoring and toss screens are light while the app is in dark mode.
- The "Save fix" validation message flashes and scrolls away. The real cause ("Wide" still selected) is off-screen.
- The next-batter prompt disables the keypad and points to a collapsed area (06).

## Screenshots
- `01-matches-heading-still-wraps-no-tab-labels.png`
- `02-quick-match-below-match-list.png`
- `03-toss-words-still-broken-light-screen.png`
- `04-run-keys-numbers-tiny.png`
- `05-shot-sheet-region-list-title-under-clock.png`
- `06-next-batter-above-but-panel-zero-height.png`
- `07-undone-banner-pushes-keypad-under-tabbar.png`
- `08-fix-ball-big-run-buttons.png`
- `09-save-fix-error-flashes-then-vanishes.png`
- `10-team-tap-still-opens-edit-team.png`
- `11-home-section-headings-clipped.png`
- `12-practice-advice-inside-simulated-session.png`
- `13-home-live-cards-text-sliced.png`
- `14-pdf-greyed-no-progress.png`
- `15-share-sheet-still-uuid-filename.png`
