# Usability panel: Sam, 27, low vision, VoiceOver user

Settings: dark appearance, text size accessibility-extra-extra-extra-large (AX5). Session 19:20–19:45 IST (~25 min, incl. one reload after the text-size change).
VoiceOver judged from visible labels, wrapping and target sizes (simulator VO not drivable).
Note: the floating grey gear at top-left in every shot is the Expo dev-client tools button (dev-only); I ignored it, but it does sit on top of every screen title.

## Task table
| # | Task | Success | Taps | Time | Ease 1-5 |
|---|------|---------|------|------|----------|
| 1 | Set up a first match | yes | ~14 taps + ~22 scrolls | ~6 min | 2 |
| 2 | Score an over: four (+where), wide, wicket | partial (four direction not recorded) | ~12 taps + ~12 scrolls | ~4 min | 2 |
| 3 | Fix a wrong ball (2 -> 3 runs) | no (saw "Nothing changed.") | ~14 taps + ~16 scrolls | ~5 min | 1 |
| 4 | Find a batter's wagon wheel | no (gave up) | ~9 taps + ~14 scrolls | ~4 min | 1 |
| 5 | Find where to record/import nets video | yes | 1 tap + 6 scrolls | ~1 min | 4 |
| 6 | Find "what should I practise" | partial (found "My practice progress", but it needs linking first; no direct advice) | 2 taps + ~10 scrolls | ~2 min | 2 |
| 7 | Share the scorecard (stop at share sheet) | yes | 4 taps + 4 scrolls | ~1.5 min | 4 |

## Think-aloud notes
### Task 1: set up a first match
- App opened on a "Share & import" screen left by someone else. Title "Share / & / import" one word per line, gear overlay on top of it. Tapping "Home" in the tab bar did nothing (I was inside a stack); "Back" worked.
- Right after the text-size change, Home was garbled: card titles rendered as horizontal slivers, "Resume scoring" buttons showed only a play icon and a dash (screenshot 02). Reload fixed it (known bug).
- Home: "Your crick / et" — the word "cricket" breaks in the middle (03). The sun icon at the right has no visible label; I guess it's Sunlight mode.
- Home is a long column of identical "LIVE MATCH Mumbai Strikers v Chennai Kings MUM 10/1 (1.0)" cards from earlier panelists; each card is a full screen tall at AX5. I couldn't find "new match" there, so I went to Matches.
- Tab bar labels truncate after the first screen: "Mat…", "Anal…", "Te…", "M." (01); after the reload they fit again.
- Matches: title "Matc / hes" broken mid-word. Each match row shows only "10/1 (1.0" clipped at the right edge — no team names, no date, no status text. With several identical rows I can't tell matches apart (05). The row icon is a red ball, the only cue it's live = colour.
- "New match" form is inline under the list. Team chips are big and easy to hit. Selected = green outline + tiny check; the selected chip's border runs off the right edge (06). "FORMAT" label is printed twice.
- Scrolling has strong momentum: two of my taps landed on the wrong chip because the list was still moving. First-team ended up Chennai; fine.
- ~10 full-screen scrolls through rules, venue, wide/no-ball runs, "names separated by commas" fields before "Create match". All defaults were fine but I had to read past all of it.
- Match screen: title "Chennai Kings v…" truncated; I never see the second team name. Round "…" button has no visible label (07).
- Toss: "Cho / ose / to / bat", "Choo / se to / bowl" broken mid-word (08). "Choose to bat" is lime-filled and looked *already selected*, so I scrolled past it and found no Start button; went back and tapped it — it was an action button. Confusing: same styling means "selected" elsewhere.
- Openers: the sticky header (~25% of screen) plus the "Undo last event" dock (~20%) leave a ~1/3-height window to scroll player lists through (09). Workable but tiring.
- "Start innings" then opens the keypad. The keypad itself is good: big keys, each with a word ("dot", "four", "wide", "no ball", "leg byes", "wicket").
- BUT at AX5 the scoring screen shows **no score, no batters, no bowler** — only the truncated title, a sliver of "TAP A BALL TO…" and the keypad (10). I can't confirm anything I enter.

### Task 2: score one over (4, wide, 1, dot, wicket bowled, 2, 1)
- Keypad is the best part of the app for me: big, labelled keys ("4 four", "Wd wide", "OUT wicket"). One tap each, no precision needed.
- After "4", a shot sheet opened but at AX5 it is squashed into the ~120 pt strip above the keypad: its heading ("LEG SIDE OFF SIDE…") is pushed off the top of the screen, and all I can see is "Asked after boundaries. Change it in More actions." (11). The region list / field / Skip button are nowhere; the strip doesn't scroll. **I couldn't say where the four went.** Pressing the next key (Wd) dismissed it.
- I could not see the score while scoring. To check, I had to scroll the 120 pt keyhole above the keypad a line at a time: "Extras 1"… "G… O M R W"…
- Wicket sheet ("Wicket: how out?") is full screen, readable, chips big. Who's out was preselected (Suresh). The confirm button reads **"Record wicket: Bowled"** — perfect out of context.
- After the wicket the keypad is replaced by "Undo last event" and the new-batter picker is somewhere in the page; I had to hunt for it (scrolled past score, batting, bowling, ball-by-ball, then back up). No prompt said "Choose the next batter" where I was looking.
- Bowling row is garbled: "Virat Kohli  0 / .061 / 4" — overs, maidens, runs, wickets wrap into one unreadable number (12). Batting "R B" columns misalign; striker marked only with "*".
- Over ended: "Next bowler" heading then "NEXT BOWLER" label again. A bowler chip is just "R" (a player named R?). Picking Arjun returned the keypad. Final 9/1 (1.0) I think; I never saw it clearly.

### Task 3: fix a wrong ball (ball 0.5 should have been 3, not 2)
- "…" (no label) opened "Match actions": Sunlight mode, shot-prompt setting, Swap strike, Retire striker hurt, Share match / PDF, Reload saved match, End innings early. No "Edit a ball" here, so I went looking in the page.
- The ball list is under "TAP A BALL TO…" (rest of the sentence cut off) in the 120 pt keyhole. I had to flick it ~12 times, one line at a time, to reach a row "2 · 2 runs ·" with a tiny ">" chevron. Tapped it.
- "Ball 0.5 · Vijay" sheet is full screen and reads well. WHERE DID IT GO? "Not placed"; STROKE chips are big ("Auto", "Drive", "Cut"…).
- The field diagram does NOT scale: region names ("Mid-wicket", "Third man", "Cover") stay ~12 pt while everything else is huge; the "LEG SIDE OFF SIDE" header below is clipped at the right (13). I did not find a text list of regions in the editor — only the drawing.
- Under it, a "Correct ball 0.5" card with a number field "Corrected bat runs: 2". The numeric keyboard covers the field and the label (14); I typed blind. No Done key on the number pad; I had to tap outside.
- Very long scroll (dismissal chips, "THIS DELIVERY" batter chips, bowler chips with "R" again) to a big lime **"Save correction"**. Tapped it; the sheet stayed open. Tapped twice more. Closed with X: a banner "! Nothing changed." (15).
- I don't know whether my 3 was saved. I gave up. The banner sits over where the score would be and stays.

### Task 5 (done before 4, by accident): record or import nets video
- I tapped the camera tab hoping for stats and landed in "Analy / sis" (mid-word break again). "NEW SESSION · Record your nets" card, then "1. Set up the phone…", "Nothing is uploaded. Review each ball and fix anything that's wrong." (reassuring), "Record with this phone", and "CAMERA LINK · Action cameras · Filmed on a DJI, Osmo or GoPro? Record with the camera, then import the clip here". Then "Sessions · No net sessions yet · Record or import a video".
- Easy: the tab has a camera icon *and* the word "Analysis", and every card is words. Only cost is scrolling (each card is 1.5 screens tall at AX5).

### Task 4: find a batter's wagon wheel (Karthik, who hit the four)
- Teams tab: "Team / s" (mid-word). Unlabeled share icon next to the title.
- Team rows: tapping "Chennai Kings" opened **Edit team**, not the team. The name field shows only "Chennai" (single-line field clipped) (16). Cancel didn't close; X did.
- Below teams is a flat player list. Team avatars are circles whose initial letter is cut in half (17). The *only* thing telling me which team a player is on is the ring colour (orange vs blue) — colour only.
- Karthik's profile: stats labels are huge but the numbers ("250.0", "10.00", "1/10") stay small (18) — the opposite of what I need. "BEST MATCHES" headers collide. No wagon wheel anywhere on the profile; "Dismissals & practice clips" goes to "Dismi / ssals" with an unlabeled refresh icon.
- Tried Matches → my match: the screen still shows the old "! Nothing changed." banner, and the "<" back button and tab re-tap do nothing; edge swipe does nothing (19). I was stuck on the scoring screen and gave up on the wagon wheel.

### Task 6: find "what should I practise"
- No tab or card with that wording. Me tab: "Use this phone your way", then "Cloud sync, collabora / tion & follow" (mid-word break; unlabeled share-style icon on the row), then **"My practice progress — Link your roster player above, then link each analysis session to…"**. That is the closest thing, but it's a setup instruction, not advice. "Simulated examples are excluded." then "Your data / Backups & restore".
- Home bottom has "Tools · Bowling speed & spells · Beta" (icon is a small gauge, row has text so OK).
- I'd expect "What to practise" on the player profile or after an analysis. Partial.

### Task 7: share the scorecard
- From the match: "…" (unlabeled) → "Share match / PDF" → a "Share & import" page (title "Share / & / import", one word per line). Reassuring copy: "Shares names and match details only: no contact details, videos or sign-in details." Then a QR code, "Share code", "Export as a file", "Share scorecard (CSV)", and lime **"Share scorecard (PDF)"**. Every button is a full sentence: great when read aloud.
- Tapping PDF: all buttons went grey with dashed borders for ~4 s with no "Preparing…" text (a spinner would be read as nothing). Then the iOS share sheet: file name is a UUID "95219ABE-2803-…" (20) — a screen reader would read out a string of hex. Should be "Chennai Kings v Mumbai Strikers scorecard.pdf".
- Stopped at the share sheet and dismissed it.

## Accessibility findings
| Screen | Type | Finding |
|---|---|---|
| Home (after text-size change) | clipping | Cards render as slivers; buttons show icon + dash, no text until reload (02) |
| Home | clipping | "Your crick/et" mid-word break (03) |
| Home | label | Sun icon button, no visible label |
| Tab bar | clipping | Labels truncated "Mat…", "Anal…", "Te…", "M." on first load (01) |
| Matches | clipping | Title "Matc/hes"; match rows show only clipped "10/1 (1.0" — no team names (04, 05) |
| Matches | label | Share icon (square + arrow) next to title, no visible label |
| Matches | colour | Live vs finished conveyed by red ball icon only |
| New match | clipping | Selected chip outline overflows card's right edge (06); "FORMAT" duplicated |
| Match header | clipping | Title truncated "Chennai Kings v…" on every match screen (07) |
| Match header | label | "…" button, no visible label (07) |
| Toss | clipping | "Cho/ose to/bat", "Choo/se to/bowl" (08) |
| Toss | colour/state | Action button styled identically to a selected chip |
| Setup / scoring | layout | Sticky header + dock leave ~1/3 of screen to scroll (09) |
| Scoring | clipping | Score, batters, bowler not visible at all with keypad open (10) |
| Scoring | clipping | Shot sheet after a four is crushed above the keypad; heading off-screen, no region list or Skip visible (11) |
| Scoring | clipping | Bowler figures "0 .061 4" — O/M/R/W columns wrap into nonsense (12) |
| Scoring | label | Striker shown only by "*" next to runs |
| Scoring | flow | After a wicket, new-batter picker appears mid-page with no pointer; keypad replaced by Undo |
| Next bowler | label | Heading duplicated ("Next bowler" / "NEXT BOWLER"); a chip named just "R" |
| Wicket sheet | good | Full-screen, big chips, "Record wicket: Bowled" button reads well aloud |
| Ball editor | clipping | Field region labels don't scale with text size; "LEG SIDE OFF SIDE" clipped (13) |
| Ball editor | target/flow | Region choice only on the drawing in the editor (no list seen); runs field hidden by number pad, no Done (14) |
| Ball editor | feedback | "Save correction" gave no confirmation; closing showed "Nothing changed." (15) |
| Ball list | label | "TAP A BALL TO…" instruction truncated; row chevron ">" is ~10 pt |
| Match actions | good | Every action has a word + icon ("Swap strike", "End innings early"); destructive one is red *and* worded |
| Analysis | clipping | "Analy/sis" title broken mid-word |
| Teams | clipping/label | "Team/s"; share icon unlabeled; team-row tap opens Edit with name clipped to "Chennai" (16) |
| Teams | colour | Player's team shown only by avatar ring colour (orange/blue); initials clipped in half (17) |
| Player profile | text scaling | Stat values don't scale (small) while labels are huge (18) |
| Dismissals | clipping/label | "Dismi/ssals"; refresh icon unlabeled |
| Match screen | navigation | Stale "Nothing changed." banner; back "<" and tab re-tap don't leave the match (19) |
| Me | clipping | "collabora/tion" mid-word |
| Share & import | clipping | "Share/&/import" title one word per line |
| Share & import | feedback | PDF export: buttons dim to dashed outlines for ~4 s, no text status |
| Share sheet | label | PDF filename is a UUID ("95219ABE-2803-…") (20) |
| Share & import | good | Privacy line and every button is a full, self-explaining sentence |
| Global | label | Expo dev gear overlaps every title (dev-only; ignore for release) |
| Scoring keypad | good | Every key has a word label; keys are ~90 pt square, easy targets |


## Top 3 frustrations
1. **I can't see the score while scoring.** At AX5 the sticky header + keypad leave a ~120 pt keyhole; score, batters, bowler and the shot sheet all get crushed into it or vanish (10, 11). The shot-direction sheet after a four was unusable, so "where did it go" was never recorded.
2. **Fixing a ball silently failed.** The ball list is a 12-flick crawl through that keyhole; the editor's field drawing doesn't scale, the number pad hides the field, "Save correction" gives no feedback, and closing says "! Nothing changed." (13–15). Then the stale banner stayed and Back / tab didn't leave the match (19).
3. **Words break mid-word everywhere and key numbers don't scale.** "Matc/hes", "Team/s", "Analy/sis", "Cho/ose to/bat", "Dismi/ssals", "collabora/tion"; titles truncate ("Chennai Kings v…"); match rows show only "10/1 (1.0"; bowler figures turn into "0 .061 4"; profile stat values stay small while labels are huge (04, 05, 08, 12, 18).

Also: icon-only buttons with no visible text — "…" (match actions), share icon (Matches, Teams), sun (Home), refresh (Dismissals), share-style icon (Me sync row). Colour-only cues — live match = red ball; player's team = avatar ring colour.

## One thing Sam loved
The **scoring keypad and the action sheets**: every key has a big glyph *and* a word ("4 four", "Wd wide", "OUT wicket", "UNDO"), keys are ~90 pt squares, and confirm buttons read as full sentences ("Record wicket: Bowled", "Share scorecard (PDF)", "End innings early" in red *and* words). If the rest of the app talked like that, I'd use it every week.

## Overall
- Tasks: 2 full successes (5, 7), 3 partial (1 slow, 2 no shot direction, 6), 2 failures (3 fix a ball, 4 wagon wheel).
- **Overall ease: 2 / 5.** Labelling of controls is mostly good; layout at the largest text size is the blocker (clipping, the scoring keyhole, non-scaling numbers and field labels).
- Would Sam score a real match with it at AX5? "Only if someone else reads me the score. I couldn't check what I'd entered."
