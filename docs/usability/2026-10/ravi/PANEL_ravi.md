# Usability panel: Ravi Uncle (54, club scorer)

Persona: reading glasses (text size `accessibility-extra-large`), one thumb, scores on paper every Sunday, distrusts apps, hates hidden menus, gives up after being lost twice.
Setup: iPhone 17 Pro simulator, dark appearance, fresh app with no matches (sample teams Mumbai Strikers and Chennai Kings already present). Session 14:56–15:13 IST, 2026-10-16.

> Harness note: when the session started, the Mac's load average was about 150–400 and the simulator was still finishing boot. Input lagged by several seconds and two taps queued up, so a Home press fired late. I relaunched the app with the dev-client URL. That cost about 5 minutes; it is not counted in the task times below.

## Task table

| # | Task | Success | Taps (+ swipes) | Time | Ease 1–5 |
|---|------|---------|-----------------|------|----------|
| 1 | Set up a first match from nothing | Yes | 11 (+12) | ~4 min | 2 |
| 2 | Score an over with a four (where it went), a wide and a wicket | Yes | 14 (+10) | ~3 min | 3 |
| 3 | Fix a wrong ball (changed Kabir's 2 to a 3) | Partial: unsure it saved | 9 (+25) | ~6 min | 1 |
| 4 | Find a batter's wagon wheel | Partial: innings wheel only | 4 (+15) | ~3 min (in parts) | 2 |
| 5 | Find where to record or import nets video | Yes | 1 (+3) | <1 min | 4 |
| 6 | Find "what should I practise" | No: gave up (lost twice) | 4 (+8) | ~2 min | 1 |
| 7 | Share the scorecard (stop at the share sheet) | Yes | 3 (+3) | ~1.5 min | 3 |

**Overall: 2 / 5.** "The scoring buttons are lovely. Everything around them is hide-and-seek."

## Think-aloud notes by task

### 1. Set up a match
- On Home, the big "Score a match" card is clear. Tapping it took me to the Matches list, not a new match. "Where is the start button?" I scrolled to find team cards.
- Matches heading wraps as "Matche / s" (01). The tab bar truncates to "Anal…", "Te…", "M." at this text size.
- The form is long: First team, Second team, "FORMAT", "FORMAT" again, overs and so on. **About 6 swipes to reach "Create match".** Second Team still offers the team I already picked as First team.
- The toss screen breaks words in the middle of buttons: "Choo / se to / bat" and "Choo / se to / bowl" (02). There is no "Start" button; I didn't know tapping "Choose to bat" was the step that moves on. "Is that a selection or a go button?"
- Picking openers was fine (big chips), but there is a player called just **"R"** in Mumbai's squad. Who is R?
- "Start innings" was big and clear once enabled. The floating dev gear sits on top of the back button on every screen. That's dev chrome, but a real user would hit the same corner.

### 2. Score an over
- The keypad is excellent: big, clear and labelled ("0 dot", "4 four", "Wd wide", "OUT wicket", "UNDO"). One thumb reaches it all.
- **I cannot see the score.** The top panel is a tiny scrolling window about 100pt tall at my text size. After three balls I had to scroll it to find "6/1 · 0.4 ov". On paper the total is always in front of me (03).
- After a four, the "where did it go" sheet opens with its title under the notch and cut off. I could only see "Fine leg" and the field, with no Skip/Done visible (04). I tapped Fine leg and it closed. Nothing confirmed the placement.
- Wide: no on-screen feedback at all. I had to scroll the small window to check it counted.
- Wicket sheet: clear. "Record wicket: Bowled" says exactly what will happen. 👍
- New-batter picker: I had to scroll down past the scorecard to find it, then back up.
- End of over: the "Over complete — Next bowler" card is clear. I picked Suresh in one tap.
- Pleasant surprise: the "THIS OVER" row (1, 4, +, •, W) looks like my scorebook.

### 3. Fix a wrong ball
- I didn't know where to start. I looked for "Edit" and saw "Advanced corrections"; "Advanced" scares me off.
- Scrolled the tiny panel more than 10 times past the whole scorecard and wagon wheel to reach "Tap a ball to place the shot or correct it". **Lost once here.**
- Tapping "Kabir, 2 runs · Karthik bowling" opened "Ball 0.5 · Kabir", which starts with shot placement. "Correct ball" is three screens down.
- Confusing copy: **"Edits replay the match. Invalid changes leave the saved score intact."** "What is replay? What is invalid?"
- "Corrected bat runs" is a typing box, not the big run buttons I already know. The number pad covered the box, so I couldn't see what I typed (05). It has no Done key.
- The form keeps going: extras type, Boundary toggle, "CORRECTED DISMISSAL", "STRIKER FOR THIS DELIVERY", "BOWLER FOR THIS DELIVERY". The bowler list includes my own batters (Virat, Arjun…). "Save correction" is at the very bottom.
- My first tap on Save only closed the number pad. My next tap gave **"! Nothing changed."** in a yellow banner (06), and the field still said 3. Did it save the first time or not? I can't tell. The banner then stayed on the scoring screen for over 5 minutes and pushed the score window even smaller.
- Verdict: partial. I could not confirm the fix took.

### 4. Find a batter's wagon wheel
- I had already seen a WAGON WHEEL on the live scorecard during task 2, with my four drawn to fine leg. It had a legend ("1–3 runs", "Four") and an "All batters" chip, so a per-batter filter exists.
- I couldn't reach the batter chips: the score window is so cramped that small scrolls barely move it (08).
- I tried Teams → Mumbai Strikers. **Tapping the team opens "Edit team"** with the players as on/off chips (09). I was afraid tapping "Virat Kohli" would drop him from the team, so I cancelled. There was no player page and no stats.
- Partial: I saw the innings wheel but couldn't get to one batter's.

### 5. Find nets video
- The Analysis tab opens on "Record your nets" with numbered steps and big "Open camera" and "+ Import a video" buttons. Found in one tap.
- "Nothing is uploaded." is reassuring for someone who distrusts apps.
- Long explanation text: "240 fps and live speed aren't connected to this camera yet…" is jargon.

### 6. "What should I practise"
- Looked through Analysis (Record, Speed history, Import an analysis file); nothing about practice advice.
- Looked in Me: "Use this phone your way… Local profiles work offline. Cloud sign-in is separate." I don't understand this. Further down, "My practice progress" talks about linking each analysis session to a player, and "Simulated examples are excluded." (10). That's not advice.
- **Lost a second time, so I gave up.** I'd guess it appears only after a nets video is analysed, but nothing on screen says so.

### 7. Share the scorecard
- No share button on the scoring screen. It's hidden in the **"…"** menu ("Match actions"), under Sunlight mode and "Ask where the ball went", far down: "Share match / PDF". I hate hidden menus.
- "Share & import" screen: QR code, "Share code", "Export as a file", "Share scorecard (CSV)" (what's CSV?), then a big green "Share scorecard (PDF)".
- After tapping, all buttons went grey and dashed for about 6 seconds with no spinner or "Preparing…". I almost tapped again.
- The share sheet opened, but the file is called **"5A2CD893-63A7-4CE1-88D3-0AD30…"** (07). On WhatsApp the club would see a code, not "Mumbai v Chennai scorecard".

## Confusing on-screen text (quotes)
- "Edits replay the match. Invalid changes leave the saved score intact."
- "! Nothing changed." (after pressing Save on a changed value)
- "Advanced corrections"
- "Corrected additional extras"
- "Local profiles work offline. Cloud sign-in is separate."
- "Simulated examples are excluded."
- "Share scorecard (CSV)"
- "240 fps and live speed aren't connected to this camera yet"
- Player named "R"
- Broken words: "Choo / se to / bat", "Matche / s"

## Top 3 frustrations
1. **The score is hidden in a tiny scrolling window while scoring.** At large text it's about 100pt tall. Total, batters, ball list, wagon wheel, new-batter picker and fix list all live inside it, so I scroll constantly and still can't see the total at a glance. Fixing a ball meant more than 10 scrolls inside it.
2. **Fixing a ball is a long, technical form with an unclear result.** Placement comes first and "Correct ball" is three screens down. Runs are typed instead of using the run buttons, the number pad hides the field, Save is at the bottom, and the result was "Nothing changed." with no clear "Saved: ball 0.5 is now 3 runs".
3. **Important things sit behind hidden or surprising doors.** Share is inside "…". Tapping a team opens an edit form with removable player chips instead of player stats. "What should I practise" isn't findable at all. "Score a match" on Home leads to a list, and the toss button silently starts the next step.

## One thing I loved
The scoring keypad and the over row. Big, labelled buttons ("4 four", "Wd wide", "OUT wicket", "UNDO") that one thumb reaches at large text, the plain-English "Record wicket: Bowled" confirmation, and a "THIS OVER" row that reads like my paper scorebook. The "Over complete — Next bowler" card was also exactly right.

## Overall score: 2 / 5
Ball-by-ball entry is good enough that I'd try it for one over on Sunday. But I'd keep my paper book until I can see the total without scrolling and fix a ball with the same buttons I scored it with.

## Screenshots
- `01-matches-heading-wrap.png`: "Matche/s" heading wrap and truncated tab labels
- `02-toss-words-broken.png`: "Choo/se to/bat" buttons, no Start button
- `03-scoring-no-total-visible.png`: scoring screen without the total visible
- `04-shot-sheet-cut-off-under-notch.png`: the shot sheet's title cut off under the notch
- `05-correct-ball-keypad-hides-field.png`: number pad covers "Corrected bat runs"
- `06-correction-nothing-changed.png`: "Nothing changed." banner after saving
- `07-share-sheet-uuid-filename.png`: share sheet with a code as the file name
- `08-cramped-panel-batter-filter-unreachable.png`: cramped panel, batter filter out of reach
- `09-team-tap-opens-edit-sheet.png`: tapping a team opens "Edit team" with toggle chips
- `10-me-practice-progress-no-advice.png`: Me › practice progress, no advice
