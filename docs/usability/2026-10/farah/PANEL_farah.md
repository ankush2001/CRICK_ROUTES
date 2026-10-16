# Panel: Coach Farah, 38, academy coach (persona 3)
Settings: dark appearance, text size `large`. Session 19:05 to 19:18 IST (app clock 7:09 to 7:18). Used the earlier panelists' Mumbai Strikers and Chennai Kings teams and started her own match (6 overs).

> "I score, I review, I go home. Every extra tap is a kid I'm not watching."

## Task table
| # | Task | Success | Taps (exact) | Time | Ease 1-5 | CricHeroes comparison (her words) |
|---|------|---------|--------------|------|----------|-----------------------------------|
| 1 | Set up a first match | Yes | **11** (8 needed; 1 lost to scroll momentum, 1 to chip reflow), plus 3 scrolls | ~2.5 min | 3 | "About the same, 8-9 taps, but CricHeroes doesn't make me scroll past penalty-run boxes." |
| 2 | Score an over with a four (Cover), a wide and a wicket | Yes | **12** for 7 deliveries | ~1.75 min | 4 | "Same or 1 fewer. The boundary prompt is as good as theirs. But they ask who took the catch." |
| 3 | Fix a wrong ball (2 should be 3) | Yes, with doubt | **12** (11 taps + 1 keystroke; 5 needed), plus 8 scrolls | ~3 min | 2 | "Tap the ball, pick the value, save: 3 taps in CricHeroes. Here it's 12 and a text box." |
| 4 | Find a batter's wagon wheel | Partial | **1** in the match (after 4 scrolls); **2** to a player profile, which has no wheel | ~1 min | 3 | "CricHeroes puts the wheel on the player profile. Here it's buried in one match." |
| 5 | Find where to record or import nets video | Yes | **1** plus 1 scroll | ~30 s | 4 | "CricHeroes doesn't do nets at all. Plus for you." |
| 6 | Find "what should I practise" (and review 2 players) | **No** | **13** across Teams, Me, Analysis and the dead example link | ~3 min | 1 | "CricHeroes shows strengths and weaknesses on the profile in 2 taps. You give me counts and a disclaimer." |
| 7 | Share the scorecard (stop at the share sheet) | Yes | **3** (..., Share match / PDF, Share scorecard (PDF)), plus 1 scroll | ~40 s | 3 | "CricHeroes: Share, then WhatsApp image: 2 taps, and it's a pretty card, not a PDF called DFD165EC-..." |

**Total: 53 taps for 7 tasks. Overall ease 2.5/5. Farah's score: 5/10.** "The scoring keypad is as good as CricHeroes. Everything after the last ball is slower. For a coach the app stops being useful right when I need it."

## Top 3 frustrations
1. **Fixing a ball is slow and scary (T3).** The ball list is 5 swipes down inside a half-height scroll strip; tapping the score header or the recent-over chip does nothing. The correction is a free-text field that appends ("2" became "23") under a number pad with no Done key. After saving, the sheet stays open, and the second Save says **"Nothing changed."**, a banner that then sat pinned above the keypad for the rest of the match. Fix: one tap on a ball in the THIS OVER strip opens it, with run chips (0-6) instead of a text field, and Save closes the sheet with a clear "Ball 0.5 changed to 3 runs" toast.
2. **No coaching answer anywhere (T6).** Nothing says "work on X". Dismissals shows "Caught 1 of 2, Bowled 1 of 2" with "Counts show what happened, not why". "My practice progress" is for a single player who owns the phone. "Try the example session" did nothing after 3 taps. Two players can only be reviewed one by one through Back to roster, with no compare and no squad view.
3. **Coach data is missing or scattered (T2/T4/T6).** There's no "caught by" fielder, and the scorecard says just "Caught". The wagon wheel is not on the player profile, only in each match's scorecard. Stats show a raw timestamp ("2026-10-16T13:37:18.223Z") and "1 fours". A junk player "R" from earlier data appears in every picker, and the striker and bowler pickers in the correction sheet mix both teams.

## One thing she loved
**The boundary prompt and the over flow.** Tapping 4 brings up "Where did it go?" with a labelled wheel, and one tap on Cover closes it. Wides are one tap, and the "Over complete, Next bowler" card leaves out the last bowler. "That's the bit that's better than CricHeroes: same taps, but it looks like a real field and I get a wagon wheel for free." Runner-up: linking net clips to a dismissal ("If I could show him the nets video where he fixed it, that's gold").

## Quotes
- "Two clones of the same match on Home. Whose is whose?" (two identical "LIVE MATCH Mumbai Strikers v Chennai Kings 10/1 (1.0)" cards)
- "FORMAT, FORMAT. Did someone paste it twice?"
- "Why is Anand already picked to bowl? I never said Anand."
- "I want the score pinned. I don't want to scroll up to see who's on strike."
- "Did it save or not? It told me 'Nothing changed' when it HAD changed. That's the scariest message a scorer can see."
- "What is this, a server log? Just say 'Today, 4:37 pm'."
- "I film twelve kids a session. Where do I say whose video this is?"
- "Who is 'R'? It looks like a broken button."
- "The file's called DFD165EC-something. Parents will think it's a virus."

## Harness notes (not app issues)
- Screenshots lag about 1 s behind taps.
- The Expo dev "Tools" gear floats over the back chevron on every pushed screen. I tried to hide it from the dev menu; a mis-tap hit "Go home" and reloaded the app, so it stayed. Back navigation used the on-screen "Back" links or tab taps.
- Taps counted as wasted because of scroll momentum (a tap that only stops a fling) are marked in the logs; real fingers would hit some of these too.
- No data was shared: the share sheet was dismissed by swiping down.

---
## Detailed task log


### T1 Set up a first match: success, 11 taps (8 needed), ~2.5 min, ease 3/5
- Home opens on two identical "LIVE MATCH  Mumbai Strikers v Chennai Kings 10/1 (1.0)" cards. Farah: "Two clones of the same match. Whose is whose?"
- "Score a match" is below the fold under both live cards: 1 scroll. (One tap wasted on scroll momentum.)
- Lands on Matches with "New match" form: teams as chips (good, 2 taps), FORMAT heading printed twice ("FORMAT / FORMAT"), defaults 6 overs / 6 players fine.
- Form is long: venue, balls per over, max overs per bowler, wide/no-ball penalty runs, player name fields. 2 more scrolls to reach "Create match".
- Toss screen: Mumbai preselected as toss winner, "Choose to bat" = 1 tap. Good.
- Openers: striker, non-striker, opening bowler chips. The selected chip jumps to the front and the row reflows, so the chip under your thumb moves. Opening bowler was preselected as "Anand" (5th name) for no visible reason; changing to Karthik took 2 extra taps (one lost to the reflow/scroll).
- "Start innings" then straight to the keypad. 
- Taps: Score a match, (wasted), Mumbai, Chennai, Create match, Choose to bat, Virat Kohli, Arjun, (Karthik lost), Karthik, Start innings = 11. Plus 3 scrolls.
- CricHeroes: "Start a match in CricHeroes is teams, overs, toss, openers, bowler: about the same, maybe 8-9 taps. But it doesn't make me scroll past penalty-run boxes." 

### T2 Score one over (four + direction, wide, wicket): success, 12 taps, ~1.75 min, ease 4/5
Over bowled: 1, 4 (Arjun, through Cover), Wd, 0, W (Arjun caught), 2, 1, so 9/1 (1.0). The totals and strike rotation were right.
- Taps: 1, 4, Cover on the wheel, Wd, 0, OUT, Caught, "Record wicket: Caught", Kabir (next batter), 2, 1, Suresh (next bowler) = 12.
- The four opens "Where did it go?" on its own: wheel plus shot chips (Auto/Drive/Cut/Pull/Hook) and a "Skip". One tap on Cover closes it. Farah: "That's exactly CricHeroes' boundary prompt, and it's one tap. Good."
- Wide: 1 tap, no sheet. "Perfect."
- Wicket: OUT opens a full sheet, "Wicket: how out?". After a dismissal you get "BATTER OUT", where the striker is preselected, then "Record wicket: Caught". So a catch is 3 taps plus the next batter. There is no "caught by" fielder picker. Farah: "CricHeroes asks who took the catch. I need that for my fielding awards. And the scorecard just says 'Caught', not 'c X b Karthik'."
- Next batter chips include a player literally called "R" (left by an earlier panelist, I assume). It looks like a broken button.
- The over-complete "Next bowler" card is clear, and it correctly leaves out Karthik. One tap.
- The score header (striker, bowler, this-over strip) scrolls under the nav bar, so mid-over "THIS OVER" is cut in half at the top. "I want the score pinned. I don't want to scroll up to see who's on strike."
- CricHeroes: "About the same tap count as CricHeroes for this over, maybe 1 fewer. The wicket sheet is heavier, but it's fine."

### T3 Fix a wrong ball (Kabir's "2" was really a 3): success, 12 taps + 1 keystroke (5 needed), ~3 min, ease 2/5
- Instinct 1: tap the big score header "9/1 (1.0)". Nothing happens. Instinct 2: tap the "9/1 ov 1" recent-overs chip. Nothing. (2 wasted taps.)
- Then she scrolls in the strip above the keypad (only about the top half of the screen scrolls): 5 swipes down past partnership, "Advanced corrections", the scorecard and a whole wagon wheel, to reach "Ball by ball: TAP A BALL TO PLACE THE SHOT OR CORRECT IT". Farah: "Five swipes to find the last over. CricHeroes: tap the ball in the over strip and edit, done."
- Tapping row "1 · 0.5 · Kabir, 2 runs" opens a sheet that leads with "WHERE DID IT GO? Not placed" plus 14 stroke chips and a wheel. The correction is below: 1 more scroll.
- "Correct ball 0.5" is a form: a "Corrected bat runs" text field holding "2", "Corrected additional extras", extra chips, a Boundary toggle, dismissal chips, and full striker and bowler lists. Tapping the field does not select the old value, so typing 3 gave **"23"**. The number pad also covered the field, so she typed blind (screenshot t3_correct_ball_form.png). She fixed it with 2 backspaces and a 3. There is no Done key; she tapped outside to dismiss.
- The striker and bowler lists mix both teams (Karthik offered as striker, Virat as bowler) plus the stray "R".
- "Save correction": the sheet **stays open** with no confirmation, so she tapped Save again and got the banner "Nothing changed." (t3_nothing_changed.png). Only after closing the sheet does she see the row now reads "3 runs, edited" with a small orange corner mark. Farah: "Did it save or not? It told me 'Nothing changed' when it HAD changed. That's the scariest message a scorer can see."
- Taps: header (x), recent-over chip (x), ball row, runs field, backspace, backspace, 3, tap-out, Save, Save (x), close = 11 + 1 keystroke ("3" typed into "2"), so 12. Plus 5 + 3 scrolls.
- CricHeroes: "In CricHeroes it's tap the ball, pick the new run value, save: 3 taps. Here it's 12 and a text box."

### T4 Find a batter's wagon wheel: partial, 1 tap in-match (after 4 scrolls); 0 on the profile, which has none; ~1 min; ease 3/5
- In the live match she remembered the wheel from the scorecard: 4 swipes up from "Ball by ball" to "WAGON WHEEL", where the chips are "All batters" and "Arjun". One tap on Arjun and the wheel shows his Cover four. Only batters with placed shots get a chip; Kabir and Virat don't appear. "Fine. Readable, with clean labels."
- The yellow "Nothing changed." banner from T3 is **still pinned above the keypad** minutes later. "Still lying to me."
- Coach angle: she went Teams, then Players, then Arjun (2 taps) expecting his career wheel. The profile shows runs 12, avg 6.00, SR 150.0, "2 fours · 0 sixes", wickets, matches, "Dismissals & practice clips" and "Edit player". **No wagon wheel on the player profile** (t4_profile_no_wheel.png). Farah: "In CricHeroes I tap a player and his wagon wheel and shot zones are right there. Here it lives only inside one match's scorecard, 4 scrolls deep under a keypad."

### T5 Find where to record or import nets video: success, 1 tap + 1 scroll, ~30 s, ease 4/5
- Analysis tab: "Record your nets" (3 steps) and "Record with this phone, Open camera" fill the first screen. One scroll down: "+ Import a video", then "Camera link: Action cameras" (DJI/Osmo/GoPro) with "Look for new camera clips" toggle, then "Sessions: No net sessions yet, Try the example session".
- Home also has a "Record nets" tile.
- Farah: "Easy. Clear. 'Nothing is uploaded' is good for the parents." Coach gripe: "It says 'Your batting'. I film twelve kids a session. Where do I say whose video this is? CricHeroes doesn't do nets at all, so this is a plus for you, but tag it to a player."
- "Open camera" needs only 1 tap; she would expect "Import a video" above the long explanation, not below it.

### T6 Find "what should I practise" (coach angle: review 2 players): no, 13 taps, ~3 min, ease 1/5
Path tried: Teams, Arjun (from T4), "Dismissals & practice clips" (1), Me tab (1) + scroll, Analysis tab (1) + scroll, "Try the example session" (3 taps, **no response**, a dead link), Teams (1), "Back to roster" (1), Kabir (1). Including the 2 taps from T4 that is 11, plus the extra navigation taps between tabs, so 13 taps in all.
- **Arjun, "Dismissals"**: "How Arjun got out in scored matches, next to net clips you choose." Shows "2 dismissals · Standard cricket: Caught 1 of 2, Bowled 1 of 2", then per-dismissal cards with "Link net clips". The fine print says: "Counts show what happened, not why." The date is printed raw: **"MUM v CHE · 2026-10-16T13:37:18.223Z · Ball 0.4"** (t6_dismissals_iso_date.png). Farah: "What is this, a server log? Just say 'Today, 4:37 pm'."
- **Me, "My practice progress"**: "Link your roster player above, then link each analysis session to that player." It's for one player who owns the phone, not for a coach with a squad.
- **Analysis**: no sessions; "Try the example session" did nothing on 3 taps (2 at the bottom near the tab bar and 1 after scrolling it to mid-screen).
- **Kabir profile**: runs 12, avg 12.00, SR 171.4, "**1 fours** · 0 sixes" (grammar). The layout is identical to Arjun's, but you can't compare them side by side, and there's no "focus" or "work on" line.
- Coach verdict: "Nowhere does the app say 'Arjun: work on X'. I got raw counts (caught 1, bowled 1) and an honest disclaimer. Reviewing two players took Back-to-roster plus scroll plus tap each time, and nothing told me what to practise. CricHeroes shows me the player's wagon wheel, dismissal types and strengths/weaknesses on one profile in 2 taps. I'd want: on the profile, 'Gets out caught 50%, scores 100% through the off side: practise straight drive and leaving', with a link to drills."
- Positive: the dismissal-to-net-clip linking idea is genuinely coach-useful once there's video. "If I could link the video of the nets where he fixed it, that's gold. CricHeroes can't do that."

### T7 Share the scorecard: success, 3 taps + 1 scroll, ~40 s, ease 3/5
- The scoring screen has no visible share button; she guessed the "..." menu (1 tap). "Match actions" mixes Sunlight mode, "Ask where the ball went", Swap strike, Retire striker hurt, **Share match / PDF** (1 tap), Reload saved match and End innings early. "Share is hiding next to 'Retire hurt'?"
- "Share & import" screen: a big QR code, then Share code, Export as a file, Share scorecard (CSV), **Share scorecard (PDF)** (highlighted, after 1 scroll; 1 tap) and Hand over scoring, then a whole "Import a team or match" section. "Six share options. I wanted one: send to the parents' WhatsApp group."
- All buttons went dashed or disabled for about 3 s while the PDF built, with no spinner or "Preparing PDF..." text, so she nearly tapped again.
- The share sheet shows the file as **"DFD165EC-396F-462F-A323-CCE... PDF Document · 26 KB"** (t7_share_sheet_uuid_name.png). "Call it 'MUM v CHE 16 Oct scorecard.pdf'." She stopped at the share sheet as instructed and dismissed it.
- CricHeroes: "Share, then WhatsApp, and it's an image card everyone can read without opening a PDF. 2 taps."

## Screenshots
- `t3_correct_ball_form.png`: correction sheet with a text field for runs and long chip lists
- `t3_nothing_changed.png`: "Nothing changed." banner after a real edit; the row shows "3 runs, edited"
- `t4_profile_no_wheel.png`: player profile with stats but no wagon wheel or practice focus
- `t6_dismissals_iso_date.png`: dismissals screen with the raw ISO timestamp and "Counts show what happened, not why"
- `t7_share_sheet_uuid_name.png`: share sheet with the UUID file name
