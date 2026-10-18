# Panel rerun: Sam, 27, low vision, VoiceOver user (after 4a + 4b)

AI role-play, not a real user. Settings: dark appearance, text size `accessibility-extra-extra-extra-large` (AX5). VoiceOver judged from visible labels, wrapping and target sizes (simulator VO not drivable).
Session: 17 Oct 17:33–17:41 IST, then paused (session limit), resumed 18 Oct 12:11–12:18 IST. Roughly 25 min of active use. Mac was loaded; every tap needed a 2–4 s wait before the screen updated.

**Honesty notes on method.**
- Sunlight mode had been left **on** by an earlier panelist (white background, heavy keys). I turned it off partway through task 2 (Match actions → "Sunlight mode" toggle). Results in task 1 and the first half of task 2 are in Sunlight mode.
- Twice during task 2 I temporarily dropped the text size to `accessibility-medium` to get unstuck (a sighted helper would do the same for Sam), then put AX5 back. That is a failure of the AX5 layout, counted against task 2.
- Tasks 4–7 were done after the overnight pause, in dark mode, at AX5.
- The Expo dev-tools gear floats over every screen (dev only). Once it sat exactly on a sheet's close "X" and I opened the dev menu by mistake; I've ignored it otherwise.

## Task table

| # | Task | Success | Taps | Time | Ease now | Oct | Change |
|---|------|---------|------|------|----------|-----|--------|
| 1 | Set up a first match | yes | ~14 taps, ~15 scrolls, 1 reload | ~7 min | 2 | 2 | **same**: Quick match path is shorter (two names typed, then "Start"), but text-size change still garbled Home until a reload, and the mid-word breaks are still there ("Matc/hes", "Choo/se") |
| 2 | Over with a four (+where), wide, wicket | yes, with sighted help | ~12 taps, ~10 scrolls, 2 text-size drops | ~6 min | 2 | 2 | **better** on the four (a region list, so "where did it go" got recorded) and on the score header (now readable at AX5: "OWL 6/1 (0…."), **worse/new** on the blank run keys in Sunlight mode and the next-batter picker that has no room at AX5 |
| 3 | Fix a wrong ball (0.5: 2 → 3) | **yes** | 7 taps, ~8 scrolls | ~2.5 min | 4 | 1 | **much better**: "Fix a ball" on the end-of-over card → "Innings 1, ball by ball" → "Fix ball 0.5" → "→ 3 runs." → "Save fix" → ball shows "3" and "Edited"; header became 10/1, bowler "1.0-0-10-1" |
| 4 | Find a batter's wagon wheel | no at AX5 | ~8 taps, ~8 scrolls | ~3 min | 1 | 1 | **same**: it exists only inside the scoring screen's "More" panel ("WAGON WHEEL · All batters · OWL Player 1"); at AX5 that panel gets zero height. Player profile has no wagon wheel |
| 5 | Find where to record/import nets video | yes | 1 tap, 0 scrolls | <30 s | 4 | 4 | **same**: "NEW SESSION · Record your nets" on the camera tab; title still "Analy/sis" |
| 6 | Find "what should I practise" | partial | 1 tap, ~3 scrolls | ~1 min | 2 | 2 | **same**: only "My practice progress — Link your roster player above, then link each analysis session to that player." |
| 7 | Share scorecard (stop at share sheet) | yes | 3 taps, ~4 scrolls | ~1.5 min | 4 | 4 | **slightly better**: title now "Share & / import" (no longer one word per line); PDF still a UUID file name and a silent ~6 s wait |

**Overall: 2.5 / 5 now vs 2 / 5 in October.** Fixing a ball went from impossible to genuinely good, and the region list fixes the "where did the four go" problem. But the scoring screen at AX5 still hides things I need (next-batter picker, wagon wheel, the rest of the end-of-over card), and in Sunlight mode the run keys are blank.

## The blank 0–6 run keys (precise description)

- **Seen at AX5, in Sunlight mode (light theme)** on the scoring keypad (screenshots 06, 06b).
- Top row 0/1/2/3 and the 4/6 keys render as **empty outlined boxes**. The digit is still drawn but tiny (about 3–4 pt) and pinned to the **bottom-centre edge** of each key; it's unreadable and effectively invisible.
- The other keys in the same grid render normally at full size: "Wd", "Nb", "B", "LB", the red "OUT" and "↶ UNDO".
- Taps still work. I tapped the blank top-left key and the score went from 4/0 to 5/0. Knowing the grid order, I scored 1 and 0 the same way.
- **In dark mode (Sunlight off) at the same AX5 size, the digits render correctly** and large: "0 1 2 3 / 4 6" (screenshot 11). They were also fine at `accessibility-medium`.
- So at AX5 this looks specific to Sunlight mode, which is exactly the "heavier keys" mode a low-vision user would turn on.
- Sunlight's own label reads "Black on white with heavier keys, for scoring in bright sun". I couldn't tell whether VoiceOver still reads "0 runs" etc.; the keys are tappable, so their labels probably survive.

## Think-aloud

### Task 1: set up a first match
- The app opened on someone's "Share & import" page. I tapped Back. The tab bar now shows **icons only, no words** at AX5 (01). In October I had truncated words ("Mat…"). Icons with no text are worse for me; I hope VoiceOver reads names.
- Right after the text-size change, Home was garbled: card text in slivers, buttons with no text (02). I had to reload the app. That's the same as October; **the layout does not update without a reload** on first change. Later in the session, flipping between medium and AX5 on the scoring screen did update live.
- Matches: the title is still split mid-word, "Matc / hes" (03). I scrolled to find the quick setup, typed "Owls", then "Hawks". The big Start button sits at the end. Fewer fields to read past than October's ~10 screens.
- Toss: "Choo / se" still breaks mid-word (04). Tapping the first toss option moved me on.
- Openers: the sticky header plus the bottom dock still leave about a third of the screen to scroll through (05). Fiddly, and the momentum scrolling overshot twice, but I got both openers and a bowler picked, then "Start".

### Task 2: score an over (4, wide, 1, dot, wicket bowled, 2, 1)
- **Header is better.** At AX5 I can now see "OWL / 6/1 (0…." in huge type, with a "More" / "Less" toggle. October's version showed no score at all. The truncation to "(0…." hides the overs, which matters.
- **Run keys are blank** (see above). I scored by position.
- **Four → shot sheet: big improvement.** After "4", the sheet that opened was readable at full height. Its heading still wraps mid-word (07). Scrolling down gave a **list of regions as full-width cards**: "Mid-off OFF SIDE", "Cover OFF SIDE", "Point OFF SIDE", "Third man OFF SIDE", "Fine leg LEG SIDE", "Square leg LEG SIDE" (08). Each card is about 100 pt tall with no precision needed. This is the region list I asked for. I picked **Mid-off**, and the four is recorded as going to mid-off.
- Wide: "Wd" key, score 4→5. Then 1 (blind key), then dot (blind key), score 6/0.
- Wicket: "OUT" → "Wicket: how out?" full-screen sheet, the bottom button says "Record delivery" in dashed outline until a dismissal is chosen. After "Bowled" it changes to the red **"Record wicket: Bowled"**. Still my favourite pattern.
- **Next batter: stuck.** The screen said "Choose the next batter above to carry on." (09), but at AX5 there is *nothing* above. The header plus the message fill the screen, and the keypad below is greyed out. Scrolling did nothing (10). Tapping "More" changed it to "Less" but showed no picker. I opened Match actions to look for help, and that's how I found Sunlight mode and turned it off. The picker still wasn't visible. **I had to drop the text size to medium.** Then I saw a "WICKET · Next batter · NEXT BATTER" card with chips "OWL Player 2", "OWL Player 3", "OWL Player 5"… I picked Player 2 and went back to AX5. That's a blocker for me alone.
- 2 and 1: the keys are readable now (dark mode). Score 8/1, then 9/1 (1….).
- **End-of-over card (4b):** "Over 1 · 9/1 / HAW Player 1 / 1.0-0-9-1 / NEXT BOWLER" with the bowler chip cut off at the bottom edge (12). Bowler figures read as "1.0-0-9-1", which is much better than October's "0 .061 4", but a screen reader will say "one point oh dash zero dash nine dash one". Labels like "1 over, 0 maidens, 9 runs, 1 wicket" would help.
- At AX5 I could **not see "Looks right" or "Fix a ball" at all**; the card was taller than the space. I only found them (and the preselected "HAW Player 2") at medium size.

### Task 3: fix a wrong ball (ball 0.5 should be 3, not 2)
- Using the end-of-over card's **"≡ Fix a ball"** (found at medium size, then back to AX5), a sheet opened: "Innings 1, ball by ball / Tap a ball to place the shot or fix it." with an "OVER 1 · HAW PLAYER 1" card (13).
- **The ball glyphs don't scale.** "4", "+", "1", "•", "W", "2", "1" are about 12 pt while the over heading is about 40 pt. They're small targets, though they did respond. At AX5 the row also wraps, so the second-row "1" sits on its own. A text row per ball ("Ball 0.5 · 2 runs · OWL Player 2") would be easier.
- Tapping the "2" opened "Ball 0.5 · OWL Player 2" with "‹ All balls", "Fix ball 0.5 / Tap what really happened. The score updates everywhere." Then "RUNS OFF THE BAT" **big 0/1/2/3 buttons** (2 highlighted), then EXTRA ("None", "Wide", "No-ball", "Bye", "Leg bye"), then the dismissal list, then the batter and bowler lists. No number keyboard this time; October's hidden field is gone.
- Tapped "3". A long scroll to the bottom showed a plain summary, **"→ 3 runs."**, and a lime **"✓ Save fix"**, followed by "Where did it go? (optional) ›". That summary sentence is excellent for a screen reader.
- Save fix → back to the ball list: the ball now shows "3" with an orange corner mark and the word **"Edited"** in orange (14). The score became **10/1** and the bowler **1.0-0-10-1**. **It worked**, compared with October's "! Nothing changed."
- Friction: the long scroll (about 6 flicks) from runs to Save, past every dismissal type and every fielder; at AX5 "Obstructin / g the field" breaks mid-word. Closing the ball list: the sheet's X sits under the dev gear, so swiping the sheet down was easier.

### Task 4: wagon wheel
- I remembered seeing "WAGON WHEEL · ✓ All batters · OWL Player 1" while the text was at medium size, inside the scoring screen's "More" panel. At AX5, tapping "More" turns it to "Less" but shows nothing, because the panel has zero room. **Not reachable at AX5.**
- Teams tab: the title is now "Team / s" in giant type (15), and the share icon next to it still has no visible label. Team rows now have a chevron. Avatar initials are still cut in half (the "R" ring shows only the top of the letter), and team identity is still ring colour only.
- Player "R" profile: "ECONOMY —", "BEST MATCHES — 5" (the headers still collide with the dev gear), "Dismissals & practice clips" (now wraps cleanly), "Edit player". **No wagon wheel on the profile.** "Dismissals" opens "Dismi / ssals" with an unlabeled refresh icon. Gave up.

### Task 5: nets video
- Camera-icon tab: "Your batting, ball by ball / Analy / sis / NEW SESSION / Record your nets". Found in one tap. Same as October.

### Task 6: what should I practise
- Me tab: "Cloud sync, collabora / tion & follow" (mid-word break, share-style icon on the row), then "My practice progress — Link your roster player above, then link each analysis session to that player." That's a setup instruction, not advice. Same as October.

### Task 7: share the scorecard
- Match "…" (still no visible label) → Match actions → "↥ Share match / PDF" → "Share & / import" (title wraps by word now, better) → "MATCH · Owls v Hawks" → "Share code", "Export as a file", "Share scorecard (CSV)", lime "Share scorecard (PDF)".
- Tapping PDF: every button greys out to a dashed outline for about 6 s with **no "Preparing…" text** (17). Then the iOS share sheet showed **"435DE07F-608A-41E5-9096-44CC78… PDF Document · 24 KB"** (16), a hex string that VoiceOver would read out. It should be "Owls v Hawks scorecard.pdf". I stopped there and swiped the sheet away.

## Top 3 frustrations now
1. **At AX5 the scoring screen has no room for what comes after the keypad.** The next-batter picker ("Choose the next batter above to carry on." with nothing above), the end-of-over card's "Looks right" / "Fix a ball" / bowler chips, and the wagon wheel inside "More" are all cut off or zero-height. I needed a sighted person to shrink the text twice. (09, 10, 12)
2. **Blank run keys in Sunlight mode.** 0–6 render as empty boxes with a ~3 pt digit at the bottom edge, in the mode built for people who struggle to see. (06)
3. **Things that still don't scale or still break words.** Ball-list glyphs (~12 pt), avatar initials cut in half, titles split mid-word ("Matc/hes", "Team/s", "Analy/sis", "Dismi/ssals", "collabora/tion", "Choo/se", "Obstructin/g"), the score truncated to "(0….", the first text-size change needing an app reload, and the UUID PDF name.

## What got better
- **Fixing a ball works and tells me so.** The "Fix a ball" entry point, big run buttons, the "→ 3 runs." summary, "Save fix", the "Edited" marker, and the score updating everywhere. (Task 3: 1 → 4)
- **Region list for the shot**: full-width named cards ("Cover · OFF SIDE"), no drawing to hit. "Where did the four go" is finally answerable without precise tapping.
- **Score visible while scoring** at AX5 (big "OWL 6/1 (0…"), plus a header that expands and collapses.
- **Bowler figures** read "1.0-0-10-1" instead of the garbled "0 .061 4".
- "Share & / import" and "Dismissals & practice clips" no longer break one word per line.

## New friction from 4a / 4b
- The end-of-over card (4b) is taller than the AX5 space, so "Looks right" and "Fix a ball" are off-screen. The card text itself is good.
- The ball list (4b) uses glyph-only balls that don't scale with Dynamic Type; each needs a spoken label like "Ball 0.4, wicket, bowled".
- At AX5 in Sunlight mode, the 0–6 keys render blank (possibly from the 4a large-text keypad work; I can't tell).
- The tab bar shows icons only at AX5 (no words). VoiceOver labels are needed; I can't verify them here.

## Unlabeled or icon-only controls still seen
"…" (match actions), the share icon by the "Teams" title, the refresh icon on Dismissals, the share-style icon on the Me sync row, and the tab bar (icons only at AX5).
