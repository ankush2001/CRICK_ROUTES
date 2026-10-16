# Usability panel: Dev, 31, outdoor scorer

Settings: light appearance, text size `large`, Sunlight mode on, taps at 0.1 s, aimed near button edges (gloves).
Session 19:43-19:53 IST, then resumed 11:52-11:54 after a session-limit break, 2026-10-16. Data: existing Chennai Kings v Mumbai Strikers match from earlier panelists. No end-of-over check card or tap-the-header ball list in this build.

## Task table
| # | Task | Success | Taps | Mis-hits | Time | Ease 1-5 |
|---|---|---|---|---|---|---|
| 1 | Set up a first match | Yes (with a detour) | 9 + 3 scrolls | 1 (back button under the Expo gear, harness) | ~2 min | 3 |
| 2 | One over: four (Cover), wide, wicket | Yes | ~19 + 3 for Sunlight | 3 (2 on the Sunlight switch, 1 dead gap between keys) | ~2.5 min incl. deliberate mistakes | 4 |
| 3 | Fix a wrong ball (Cover -> Point) | Yes | 3 + 5 swipes | 0 | ~1.5 min | 4 |
| 4 | Find a batter's wagon wheel | Yes | 1 + 3 swipes | 0 | ~1 min | 4 |
| 5 | Find record or import nets video | Yes | 1 + 1 swipe | 0 | ~30 s | 5 |
| 6 | Find "what should I practise" | Partial (only in the example session) | 5 + 6 swipes | 1 (text link) | ~3 min, lost once | 2 |
| 7 | Share the scorecard (stop at share sheet) | Yes | 3 | 0 | ~40 s | 4 |

## Notes per task

### Task 1: set up a match from nothing (done, ~2 min)
- Home was scrolled down; "Score a match" (Ball by ball, one thumb) did not open a new-match form. It dropped me straight into an old unfinished Chennai v Mumbai match (Matches tab remembers the scoring screen). Dev: "I wanted a new match, not someone else's."
- Back -> Matches list shows **four identical "Mumbai Strikers v Chennai Kings 10/1 (1.0) Unfinished"** rows from earlier panelists. On a shared club phone that's confusing; no way to tell them apart.
- No "Quick match" button at the top of Matches. The "New match" form is under the list: teams, "FORMAT / FORMAT" (duplicated label), overs, players, rules (venue, balls per over, max overs per bowler, wide/no-ball penalty), player names. Defaults were fine so I only scrolled and hit **Create match**.
- Toss: Chennai preselected; "Choose to bat" -> Openers. The header card still said "Ready to play. Toss first, then pick the openers." after the toss (stale).
- Glove note: selecting the striker chip makes it widen (check mark), so the chips in the row **reflow**. My non-striker tap landed because it fired before the reflow; a slower thumb would have hit the wrong name.
- Opening bowler row has a chip labelled just **"R"** (earlier panelist's data); it sits right next to "Virat Kohli". My edge tap on Virat was ~13 pt from R.
- Mis-hits: 1 (top-left back button sits under the Expo dev tools gear; harness, not the app). Taps: 9 + 3 scrolls.

### Sunlight mode switch-on (part of task 2 prep)
- Found under "..." -> **Match actions** -> "Sunlight mode: Black on white with heavier keys, for scoring in bright sun". Good copy, easy to find.
- **2 mis-hits on the switch.** A gloved tap on the left edge of the switch did nothing, and a tap on the "Sunlight mode" label did nothing. Only a tap on the right half of the switch worked. Dev: "Make the whole row the button." (`00-sunlight-toggle-missed.png`)
- While off, the switch track is dark grey with the knob on the left, which in bright light looks almost "on". Hard to read the state.

### Task 2: one over with a four (and where), a wide and a wicket (done, ~2.5 min incl. mistakes)
Over as scored: 4 (Cover) . Wd . 0 . W (Bowled, Karthik) . 1 . 0 . 2 = **8/1 (1.0)**, all correct in the card.
- **4**: "Where did it go?" sheet opened straight away: big oval with Straight/Mid-on/Mid-off/Cover/Point/Third man/Fine leg/Square leg/Mid-wicket, plus shot chips (Auto, Drive, Cut, Pull, Hook...) and Skip/List. One imprecise tap on the Cover wedge recorded it. Fast. **But no confirmation of which region I hit**: the sheet just closes. With gloves I don't know if I hit Cover or Point.
- The sheet's top edge sits under the status bar ("Where did it go?" header crowds the clock and Dynamic Island).
- **Mis-hit:** a glove tap in the gap between "0" and "1" did nothing at all (dead zone, no feedback). Safe, but I didn't know if it counted.
- **Wrong key on purpose:** hit "1" for a dot -> UNDO -> bar "Undone: 1 run to Karthik  Redo". Clear.
- Then I hit **Nb** when I meant **Wd** (the keys are side by side) -> UNDO -> "Undone: No-ball". Then Wd.
- Then "2" instead of dot -> UNDO -> Redo -> UNDO -> dot. (Redo cycle 2.)
- **OUT** -> "Wicket: how out?" sheet. After choosing **Bowled**, a "BATTER OUT" row (Karthik/Suresh) is inserted and **the Record button jumps down ~60 pt**. A fast second tap where "Record delivery" was would land on the "Runs off bat" field instead. Bowled can only be the striker, so the batter row isn't needed there.
- Next batter chips appear in place of the keypad. One tap.
- Over complete -> "Next bowler" chips. **No bowler preselected**, and the "R" chip is still first, right next to Arjun (my edge tap landed ~13 pt from it).
- No end-of-over check card in this build (ball list / "Looks right" not present).
- Taps: 4 runs keys + 1 region + 3 wrong keys + 5 undo/redo + Wd + OUT + Bowled + Record + Vijay + 3 keys = ~19. Mis-hits: 1 (dead gap) + 2 on the Sunlight switch.

### Task 3: fix a wrong ball (done, ~1.5 min)
Dev's fix: the four actually went through **Point**, not Cover.
- The ball list ("Ball by ball") is at the very bottom of the page. The page scrolls only in the strip **above the keypad (~330 pt)**, so it took **4 swipes** to get there. In the sun with gloves that's a lot of swiping in a small window.
- List is newest first. Rows are big and easy to hit: "1 · 0.1 · Karthik / Four · Virat Kohli bowling · Cover, boundary". The wide and the dot after it are both labelled "1 · 0.2", which made me look twice.
- Edge tap on the row opened "Ball 0.1 · Karthik" with the field and the stroke chips. One imprecise tap on Point -> header changed to **"Point, boundary"** straight away. Clear, and saved without a Save button.
- Nice copy: "Where it went never changes the score, so the ball is not marked as edited."
- Correcting runs further down uses **text fields** ("Corrected bat runs", "Corrected additional extras"). Typing numbers with gloves on would be painful; run chips like the keypad would be better.
- Stroke stayed "Drive" after I moved the ball to Point (Auto would probably have said Cut). Minor.
- After the Undo -> Redo of the four in task 2, the ball still had **Cover** saved, so Redo didn't lose the shot placement.
- Taps: 3 + 5 swipes. Mis-hits: 0.

### Task 4: find a batter's wagon wheel (done, ~1 min)
- I'd already seen a wheel while scrolling for task 3, so I went back to it: inside the live scorecard, under the batting table, **"WAGON WHEEL"** with chips **All batters / Karthik**. One tap on Karthik.
- Shows lines (1-3 runs / Four / Six legend), "Tap a line to see the ball", and **Runs by region: Point 4, 100%. Off 100% · Leg 0%**. It updated to Point after my fix in task 3.
- Only batters with a placed shot get a chip (Suresh and Vijay have none, which makes sense but could confuse: "where's Suresh?").
- The wheel is taller than the strip above the keypad, so you never see the whole wheel at once while the keypad is up. 3 swipes to reach it.
- Chip reflow again: selecting Karthik widens his chip and shrinks "All batters".
- Taps: 1 + 3 swipes. Mis-hits: 0.

### Task 5: where to record or import nets video (done, ~30 s)
- Analysis tab. It opened half-way down (on "Sessions: No net sessions yet. Record or import a video **above**..."), so I had to swipe up once to find the buttons. Saying "above" helped.
- Then it's obvious: "Record with this phone" -> big green **Open camera**, and **Import a video** right under it, plus Camera Link for DJI/Osmo/GoPro.
- **Sunlight mode is only on the scoring screen.** Analysis is back to the cream background, grey body text and light borders. If I'm outdoors, I'm outdoors on every tab.
- Taps: 1 + 1 swipe. Mis-hits: 0. Didn't record (no camera in the simulator).

### Task 6: find "what should I practise" (partial, ~3 min, lost once)
- No obvious "practise" entry anywhere. I tried **Me** first (it's "me"): only "My practice progress: Link your roster player above, then link each analysis session to that player." That's progress tracking, not advice, and it needs set-up first. Then **Home**: Score a match / Record nets / Recent sessions (empty) / Bowling speed. Nothing.
- Then **Analysis -> "Try the example session"**. **Mis-hit:** the link is plain green text with a small hit area. My gloved tap just below the text did nothing.
- The example session has it: **FOCUS AREA "Timing in the off-stump channel"** with the numbers, "Work on getting your front foot down earlier...", a big **Watch the 7 balls** button and a text link **"Drill: Off-stump gate"**. A second focus area, "Leaving outside off", is below it. Good content, and honest labelling ("SIMULATED", "Example data... not your batting").
- But with no nets session of my own, the answer is "record nets first". Nothing on Home or Me says so. The drill is a small text link again, not a button.
- Taps: 5 + 6 swipes. Mis-hits: 1. Lost once (Me, Home).

### Task 7: share the scorecard, stopping at the share sheet (done, ~40 s)
- From scoring: "..." -> Match actions -> **Share match / PDF** -> a Share screen with Share code / Export as a file / Share scorecard (CSV) / **Share scorecard (PDF)** (green, primary) / Hand over scoring. Edge tap on PDF -> all buttons go dashed for ~4 s while it builds -> iOS share sheet.
- **The file is called "42C3FE8A-EC70-488C-84AB-615....pdf"**, a raw ID. If I send that to the club WhatsApp group nobody knows what it is. It should be "Chennai Kings v Mumbai Strikers 16 Oct.pdf". (`03-share-sheet-uuid-filename.png`)
- No spinner or "Making PDF..." text during the wait. The buttons just turn dashed and I wondered if my glove tap had registered.
- In Match actions, the red **End innings early** button sits right under "Reload saved match", with the same height and only ~12 pt between them. With gloves that's one mis-hit away from ending the innings (I didn't test whether it asks first).
- The Share screen also drops out of Sunlight mode (cream background).
- Taps: 3. Mis-hits: 0. Stopped at the share sheet and closed it.

## Undo / Redo observations
- I did **three Undo + Redo cycles** and three wrong keys fixed with Undo: "1" for a dot, **Nb** instead of **Wd**, and "2" instead of a dot. I also undid and redid the **four**, which had a shot placement.
- **The Redo bar is clear.** After UNDO, a bar appears right above the keypad: "Undone: Four to Karthik / Undone: No-ball / Undone: 2 runs to Karthik", with an underlined **Redo**. It names exactly what was removed, which matters when you undo blind in the sun. (`02-undo-bar-redo.png`)
- **Nothing was lost.** Redo restored the four *with* its Cover placement (the ball list and wagon wheel still had Cover afterwards). Score, balls and partnership all came back correctly each time.
- Redo bar timing: it stays up while you think (still there after ~7 s), then clears on the next scoring key. Good: a fast scorer doesn't have to dismiss it.
- Redo is only underlined text (~60x30 pt) at the far right of the bar. My edge taps landed, but it's the smallest target in the scoring flow. Make the whole right half of the bar the Redo button.
- In wicket mode the keypad is replaced by a wide **"Undo last event"** button. Easy to hit, but the UNDO key moves, so muscle memory breaks right after a wicket.
- No haptic or flash on UNDO. With gloves I rely on the bar appearing to know it worked.

## Sunlight-mode readability (bright sun, light appearance)
- Keypad in Sunlight mode is very readable: pure white, **3 pt black borders**, heavy digits, colour only where it means something (green 4/6, brown extras, solid red OUT). Score header and ball glyphs are high contrast. (`01-sunlight-keypad.png`)
- The keys are big (~95x85 pt) and mostly forgive edge taps. The only dead zone is the ~10 pt gutter between keys, which swallows the tap silently.
- Weak spots: secondary text ("Other runs (5, 7...), extras with runs, run outs", "not out", the BATTING labels) is mid-grey and thin. The brown "byes/leg byes" labels are lower contrast than the black ones.
- The setting is **only on the scoring screen**. The Wicket sheet, the ball editor, Analysis, Home and the Share screen are all back to the cream/grey theme.
- The switch itself is hard to read in sun when it's off (dark grey track) and only the right half responds. (`00-sunlight-toggle-missed.png`)

## Top 3 frustrations
1. **Small or moving targets in the moments that matter**: the Sunlight switch only works on its right half; chip rows reflow when you select one (striker, wagon wheel); the "Record wicket" button jumps ~60 pt after choosing Bowled; "Try the example session" and "Drill: ..." are small text links; and End innings early sits right under Reload.
2. **Scrolling through a ~330 pt window above the keypad** to reach the ball list or the wagon wheel (4-5 swipes), and Sunlight mode switching off on every other screen.
3. **"What should I practise" is buried**: nothing on Home or Me points to it, and it only exists inside a nets session. A shared club phone also opens into someone else's old match, with four identical "Unfinished" matches in the list.

Also noted: the shared PDF is named with a UUID; there's no preselected next bowler; a single-letter "R" player chip from earlier data sits next to real names.

## One thing he loved
**The Undo bar.** "Undone: No-ball" with Redo right there, naming exactly what came off, and Redo putting the four back *with* where it went. "I can score fast and fix it without stopping. That's the whole job outdoors."

## Overall score
**3.7 / 5.** Scoring itself (keypad, Sunlight keys, Undo/Redo, the "where did it go" field) is a 4.5 for a gloved scorer in the sun. It's pulled down by small or moving targets around the edges, Sunlight mode stopping at the scoring screen, and finding practise advice.
