# Usability panel: Aanya, 14, junior batter (persona 2)

Settings: dark appearance, text size `large`. Shared club phone with an earlier panelist's data (Mumbai Strikers v Chennai Kings, one unfinished match). Session was cut off once by a session limit (between tasks 3 and 4); the coordinator restarted Metro and I picked up where I'd stopped.

## Task table

| # | Task | Success | Taps | Time | Ease 1–5 | Notes |
|---|------|---------|------|------|----------|-------|
| 1 | Set up a first match | Yes (barely) | ~12 + 4 scrolls | ~3 min | 2 | Long form; a mis-tap opened the keyboard; chips reflowed under my thumb |
| 2 | Score an over with a four (cover), a wide and a wicket | Yes | 11 | ~1.5 min | 4 | One tap per ball; "Where did it go?" right after the four was fun |
| 3 | Fix a wrong ball (the last-ball 2 should have been 3) | Yes, but I thought it had failed | ~10 + ~8 scrolls | ~3 min (after the restart) | 2 | Fix is hidden below the shot field; keypad covers the input; Save gives no feedback, then "Nothing changed." |
| 4 | Find a batter's wagon wheel | Yes (2nd place I looked) | 5 + ~4 scrolls | ~1.5 min | 3 | Not on the player profile, where I looked first; it's inside the match scorecard (WAGON WHEEL, All batters / Kabir) |
| 5 | Find nets video | Yes | 1 tap + 2 scrolls | ~30 s | 5 | Analysis tab: "Record your nets", "Open camera", "+ Import a video", Camera link. Didn't record (no camera on the simulator) |
| 6 | Find "what should I practise" | No (skipped) | 5 + 3 scrolls | ~1.5 min | 1 | "Try the example session" didn't respond (2 taps); Me → "My practice progress" needs profile linking first; no "what to practise" anywhere |
| 7 | Share the scorecard (stop at share sheet) | No | 6 (2 attempts × menu + Share) | ~1 min | 2 | Found "Share match / PDF" in the ⋯ menu quickly, but tapping it just closed the sheet; no share sheet appeared, twice |

## Think-aloud notes

### Before task 1
- The app opened inside the earlier panelist's live match. Its layout was broken: a huge empty header, an "All batters" chip cut off and no score showing (`02-score-a-match-opens-live-broken-layout.png`). It looked like the earlier text-size change hadn't re-laid the screen out. Once the app reloaded, it was fine. **For the coordinator:** a Dynamic Type change mid-session probably leaves stale layouts until a reload.

### Task 1: set up a match
- Home: "Your cricket", with a big LIVE MATCH card, "Score a match: Ball by ball, one thumb" and "Record nets: Analyse your batting". *"Ooh, Record nets, that's my thing. But first, the match."*
- On the first try, tapping "Score a match" opened the earlier panelist's live match instead of a new one (before the reload). After the reload it went to Matches with a "New match" form.
- "Saved on this phone · optional cloud sync" at the top. *"OK, so it's not posting my stuff anywhere. Good."*
- The form is very long: TEAMS, FORMAT, then FORMAT again (the heading repeats), Overs, Players, then RULES: Venue, Balls per over, "Maximum overs per bowler (blank = unlimited)", "Wide penalty runs", "No-ball penalty runs", then PLAYERS: "First-team names, separated by commas (optional)". *"Why is there a maths test before I can play? I just want to press start."* (`03-new-match-long-form.png`)
- A mis-tap: I was aiming for "Create match", but the page was still scrolling and I hit "Second-team names". The keyboard covered the button, and Return didn't close it. I had to tap blank space.
- After "Create match": "Ready to play · Toss first, then pick the openers." The toss chips and "Choose to bat" were clear. *"Finally, progress."*
- Openers: the chips reflow when you pick the striker (that name disappears from the non-striker row). My next tap landed on the wrong chip and nothing got picked. A player called just **"R"** looks like a mistake.
- "Advanced corrections" shows even before the first ball. *"Corrections of what? I haven't done anything yet."*
- Over 6 taps without progress at the form stage. Real Aanya would probably have quit here. She kept going only because "Create match" finally appeared.

### Task 2: score an over
- 1 → 4 → the sheet "Where did it go? Kabir FOUR", with shot chips (Auto, Drive, Cut, Pull, Hook…) and a field with labels. I tapped **Cover**. *"That's so cool, it's like a real wagon wheel."* "Asked after boundaries. Change it in More actions." is clear.
- The wide was one tap ("Wd wide"). The dot was one tap.
- OUT → "Wicket: how out?" Bowled. Batter out was already set to Kabir (correct). The red "Record wicket: Bowled" button was clear. "Obstructing the field" and "Additional extras (beyond penalty)" are grown-up words, but I could ignore them.
- "Next batter" chips → Dev. 1 → 2 → "OVER COMPLETE · Next bowler" and "RECENT OVERS 9/1 ov 1". Satisfying.
- The keypad takes up the bottom half, so the score card scrolls away under the header ("THIS OVER" gets cut off at the top).

### Task 3: fix a wrong ball (in progress)
- Scrolled the small top area. Passed a **WAGON WHEEL** with chips "All batters / Kabir" and the green cover line. *"Oh, there's my four!"*
- "Ball by ball · TAP A BALL TO PLACE THE SHOT OR CORRECT IT". The list shows `1 · 0.6 · Arjun · 2 runs · Karthik bowling`. Easy to find.
- Tapping a ball opens the shot sheet first ("Where did it go? Not placed"). The actual fix, "Correct ball 0.6", is below the whole field, so you have to scroll.
- "Edits replay the match. Invalid changes leave the saved score intact." *"What does that even mean? Is it going to break the match?"* (`04-correct-ball-jargon.png`)
- Tapping "Corrected bat runs" brings up the number pad, and it **covers the field I'm typing in** (`05-keyboard-hides-field.png`). I typed blind: backspace, then 3.
- (Session cut off here. When I got back, the edit was gone because it was never saved.)
- Home now shows **two "LIVE MATCH" cards, both "Mumbai Strikers v Chennai Kings"** (10/1 and 9/1). *"Which one's mine?"* Only the score tells them apart.
- Getting back to Ball by ball took ~8 swipes in the small strip above the keypad. The list sits under the wagon wheel, runs by region and bowling, and I overshot it once.
- At the bottom of the correction sheet, "STRIKER FOR THIS DELIVERY" and "BOWLER FOR THIS DELIVERY" both list **every player from both teams** (Arjun and Kabir show up as possible bowlers). Confusing.
- **"Save correction" gave no feedback.** The sheet stayed open and nothing changed, so I tapped it again. When I closed the sheet, a yellow banner said **"! Nothing changed."** *"Ugh, it didn't work?!"* But it had worked: the ball now shows "3" with a small edited corner mark, and Karthik's runs went from 9 to 10. The first tap saved; the second tap is what triggered "Nothing changed". (`06-saved-but-says-nothing-changed.png`) A real 14-year-old would think the fix failed and give up.

### Task 4: find a batter's wagon wheel
- I went to **Teams** first, since that's where players are. Teams → Players → Kabir shows "PLAYER PROFILE": runs 8, strike rate 160.0, "1 fours · 0 sixes" (should be "1 four"), and buttons for "Dismissals & practice clips" and "Edit player". **No wagon wheel on the player's own page.** *"Where's his shots picture?"*
- I tried "Dismissals & practice clips" (dead end for this task, but useful for task 6): "How Kabir got out in scored matches, next to net clips you choose. Links stay on this phone; they're not in backups or cloud sync." The card shows the **raw timestamp "2026-10-16T09:48:10.578Z"** and "1 dismissals" (`07-dismissals-raw-timestamp.png`). *"What's that code?"*
- Matches tab → it reopened the live match, still showing the yellow **"! Nothing changed."** banner from task 3 (it stays above the keypad). I scrolled up to the scorecard: WAGON WHEEL with chips "All batters" and "Kabir". Tapping Kabir shows his line to cover. A "Tap a line to see the ball" hint, a legend (1–3 runs / Four / Six) and "RUNS BY REGION: Cover 4 100%, Off 100% · Leg 0%" are nice.
- Arjun didn't get a chip, because his runs weren't placed. That makes sense, but a kid might think her shots were lost.

### Task 5: nets video
- Analysis tab, subtitle "Your batting, ball by ball". *"YES, this is the one."* "Record your nets" in 3 steps: set up the phone, record a few balls, "3. Analyse on this phone: Nothing is uploaded." **Love that.**
- "Record with this phone": "Records silent video. 240 fps and live speed aren't connected to this camera yet, so for ball speed record in the Camera app's Slo-mo and import it." *"I don't know what 240 fps is but OK."* Too techy, but the big "Open camera" button is clear.
- "+ Import a video" is right below. Action cameras (DJI/GoPro) and a "Look for new camera clips" toggle ("Checks Photos…"). Sessions: "No net sessions yet", plus "Try the example session". Tools: Live bowling speed (Beta), Speed history, Import an analysis file.
- One tap and the job was done. Best screen in the app for me.

### Task 6: "what should I practise"
- *"This is literally why I downloaded it."* Analysis has no sessions yet, so I tapped **"Try the example session"** to see what it would tell me. **Nothing happened, twice** (the second tap was on the label itself) (`08-example-session-dead-tap.png`). *"Is it broken?"*
- Earlier, under Teams → Kabir, "Dismissals & practice clips" was the closest thing: "Counts show what happened, not why." So it's honest, but it doesn't tell me what to practise.
- Tried **Me**: "Use this phone your way · Local profiles work offline. Cloud sign-in is separate." There's an empty "Name for a new local profile" field, then "Sharing & cloud", "Contacts & invitations" and "Cloud sign-in".
- Scrolled down to **"My practice progress"**: "Link your roster player above, then link each analysis session to that player. Simulated examples are excluded." *"Link my what to my what? I just want it to tell me what I'm doing wrong."* (`09-me-practice-progress-jargon.png`)
- "Your data: Portable JSON backups… Legacy .crbackup imports preserve the original file and validate its checksum." *"I'm 14, what is a checksum?"*
- **More than 6 taps, still no answer → skipped.** No screen says "Work on this next" or anything like it.

### Task 7: share the scorecard
- In the live match, I guessed the **⋯** button at the top right. "Match actions" has Sunlight mode, "Ask where the ball went" (Off / Boundaries only / Every scoring shot), Swap strike, Retire striker hurt, **Share match / PDF**, Reload saved match and End innings early (in red) (`10-match-actions-share.png`). Finding it was fine (2 taps).
- Tapping **"Share match / PDF"** closed the sheet and then **nothing happened**. No share sheet appeared, even after waiting about 6 seconds. I retried once (reopened ⋯, tapped the label) with the same result. *"It just… closes. Did it send it somewhere?"* Silent failure is scary when I can't tell where my match went.
- **For the coordinator/Theo:** this looks like the share sheet being presented while the Match actions sheet is still dismissing, so the system drops it. Worth reproducing.
- The ⋯ menu mixes settings, actions and a destructive button. It's fine for adults, but "Retire striker hurt" next to "Share" is an odd mix.
- Sharing was hidden behind ⋯ with no Share button on the scorecard itself. The Teams tab has a share icon at the top right, but that's for the roster, not the scorecard.

## Privacy and junior-safety observations
- Good: "Saved on this phone · optional cloud sync" on Matches. It's the first thing a careful kid or parent wants to see.
- Good: on Dismissals, "Links stay on this phone; they're not in backups or cloud sync." That's clear, and exactly what a junior or parent wants to know about videos.
- Good: Analysis says "Analyse on this phone. Nothing is uploaded." right inside the steps. It's the best privacy line in the app; it should also appear in the junior or parent flow.
- Unclear: "Look for new camera clips: Checks Photos…" doesn't say whether it reads all my photos or only camera clips. A parent would ask.
- Me tab: "Cloud sync, collaboration & follow: Optional. Your data stays on this phone without it." Reassuring. But **"follow"** worries me: who can follow me? Can strangers see my name or videos? It doesn't say, and there's no junior or parent mention anywhere.
- "Contacts & invitations" is visible to anyone using the shared club phone. No age check and no parent step were shown.
- The shared club phone holds everyone's players and matches, with no lock or per-player privacy. Anyone can open "Dismissals & practice clips" for any player, including a junior's linked nets clips.
- Backups: "Videos and account credentials stay on this phone." Good, though "credentials" is an adult word.
- When sharing failed silently, I couldn't tell whether anything had left the phone. A share flow for juniors should say what will be shared (names? videos?) before the system sheet appears.
- No mention anywhere of age, parents, or hiding a junior's full name on shared scorecards or PDFs. For a 14-year-old on a club phone, that's the biggest gap.

## Top 3 frustrations
1. **"What should I practise" doesn't exist yet.** "Try the example session" did nothing when tapped (twice), and "My practice progress" asks me to "link your roster player… link each analysis session". That's the one thing I came for, and I hit a wall in under 6 taps.
2. **Things fail or succeed silently.** "Save correction" gave no feedback, then said "Nothing changed." even though it had worked. "Share match / PDF" closed and nothing happened. "Try the example session" was a dead tap. I never know whether something worked.
3. **Too many grown-up words and long forms.** The new-match form asks for penalty runs, max overs per bowler and comma-separated names. Elsewhere: "Edits replay the match. Invalid changes leave the saved score intact", "checksum", "credentials", "240 fps", and the raw timestamp "2026-10-16T09:48:10.578Z".

Honourable mentions: the keypad covering the field you're typing in; two identical "Mumbai Strikers v Chennai Kings" LIVE cards on Home; the wagon wheel missing from a player's own profile; "1 fours" / "1 dismissals"; a player named just "R".

## One thing she loved
**"Where did it go?" popping up right after I hit a four.** I tapped Cover, and the line showed up on the wagon wheel with "Cover 4 100%". *"That's so cool, it's like on TV."* Close second: the Analysis tab saying "Analyse on this phone. Nothing is uploaded."

## Overall
**Ease: 2.5 / 5.** *"Scoring is quick and the wagon wheel is cool, but the stuff I actually wanted (my nets and what I'm doing wrong) is either empty or broken. I'd use it to score for my team, but I'd delete it if it never tells me what to practise."*

Task ease: 2, 4, 2, 3, 5, 1, 2 (mean 2.7). Success: 4 yes, 0 partial, 2 no/skipped (6, 7), and task 3 succeeded although she believed it had failed.

## Notes for the coordinator
- The session was interrupted once by a session limit (between tasks 3 and 4). Before the limit, the screen hadn't re-laid itself out after a text-size change until the app reloaded (`02-…png`).
- The data I left behind: the second live match (Mumbai Strikers v Chennai Kings, 10/1 after 1 over, ball 0.6 corrected 2→3). Both live matches are still unfinished.
- The simulator is back to dark appearance and `large` text, and the lock is released.
