# Panel rerun: Coach Farah, 38, academy coach (after 4a and 4b)
These are AI role-play results, not findings from real users.

Settings: dark appearance, text size `large`. The session ran on 18 Oct, 12:20 to 12:31 IST, on the simulator with Metro on 8081. I reloaded the dev client once at the start because the layout hadn't picked up the text-size setting. Sunlight mode was already **off** ("Match actions" toggle), so I didn't change it. I used the earlier panelists' data and started a new quick match, **Sunday X v Railway**, with placeholder players ("SX Player 1…6", "RAI Player 1…6").

> "Last time the app went quiet right when I needed it. This time fixing a ball is actually faster than CricHeroes. The coaching side is still mostly empty."

## Task table
| # | Task | Success | Taps now (Oct) | Time | Ease now (Oct) | vs Oct | What changed on screen |
|---|------|---------|----------------|------|----------------|--------|------------------------|
| 1 | Set up a first match | Yes | **12** (11) + 2 text entries, 2 scrolls | ~2.5 min | 3 (3) | Same | Quick match with placeholder players ("SX Player 1") means no typing of squads, but the keyboard focus jumped once and I typed into the wrong field; picking existing team chips was faster. |
| 2 | Score an over: four (**Mid-wicket**), wide, wicket | Yes | **12** (12) for 7 deliveries | ~1.5 min | 4 (4) | Better (feel), same taps | New end-of-over card: "Over 1 · 9/1", ball glyphs, "RAI Player 1 1.0-0-9-1", NEXT BOWLER preselected "RAI Player 2", **Fix a ball** / **Looks right**, "Or just score the next ball." Still no "caught by" fielder: the scorecard says just "Caught". |
| 3 | Fix a wrong ball (0.5 was a 2, should be 3) | Yes | **5** (12) + 1 scroll | ~40 s | **5** (2) | **Much better** | "Fix a ball" on the over card opens "Innings 1, ball by ball / Tap a ball to place the shot or fix it." Ball sheet: "Fix ball 0.5 / Tap what really happened." with run **chips 0-7**, "Will change: 2 → 3 runs.", **Save fix**, then the banner "✓ Ball 0.5 fixed: 2 → 3 runs" and an orange **Edited** tag. The total updated to 10/1 everywhere. |
| 4 | Find a batter's wagon wheel | Partial | **6** (≈3) + 3 scrolls | ~1.5 min | 3 (3) | Same | The match scorecard wheel still works ("WAGON WHEEL", chip "SX Player 2", line to Mid-wicket). The player profile (Arjun) **still has no wheel**. Tapping a team row now opens "Edit team" (a form) instead of a team view, which cost 2 taps. |
| 5 | Find where to record or import nets video | Yes | **1** (1) + 1 scroll | ~20 s | 4 (4) | Same | "Record your nets", "Open camera", "+ Import a video" one scroll down, Camera Link card. Still no way to say whose video it is. |
| 6 | Find "what should I practise" (and review 2 players) | Partial | **7** (13) + 3 scrolls | ~2 min | 2 (1) | Better | The example net session ("Nets · 20 Sep", **SIMULATED**) now opens and shows "FOCUS AREA: Timing in the off-stump channel … Work on getting your front foot down earlier", "Watch the 7 balls" and "Drill: Off-stump gate". It's labelled "Example data from the simulated engine, not your batting." The player profiles still have no "work on X". The Dismissals date is fixed ("MUM v CHE · 16 Oct · Ball 0.4"). |
| 7 | Share the scorecard (stop at the share sheet) | Yes | **4** (3) + 1 scroll | ~45 s (≈10 s PDF build) | 3 (3) | Same | The path is the same: "..." → "Share match / PDF" → "Share scorecard (PDF)". The buttons go dashed for about 10 s with no spinner. The share sheet still names the file **"E5BB7057-24DB-4003-84D8-EF3… PDF Document · 26 KB"**. The extra tap was the Matches tab, because I came from Teams; from the scoring screen it's still 3. |

**Total: 47 taps now vs 53 in October (−6, almost all from T3 and T6). Overall ease 3.5/5 (Oct 2.5/5). Farah's score vs CricHeroes: 6/10 (Oct 5/10).**
"Scoring and fixing are now at CricHeroes level or better. Reviewing players is still where CricHeroes wins."

## Top 3 frustrations (now)
1. **Still no coach view of a player (T4, T6).** The profile shows "RUNS 12 · AVERAGE 6.00 · STRIKE RATE 150.0 · 2 fours · 0 sixes" with no wagon wheel, no shot zones and no "work on" line. The only "Focus area" is in a SIMULATED example net session, not tied to Arjun or Kabir. Reviewing two players still means Back to roster, scroll and tap each time, with no compare. "CricHeroes: tap the player, wheel and strengths on one screen."
2. **No fielder on catches (T2).** The flow is OUT → "Wicket: how out?" → Caught → "BATTER OUT" → "Record wicket: Caught". The scorecard reads "SX Player 2 / Caught" and never "c X b Y". "My fielding award is decided by who caught it. CricHeroes asks."
3. **Sharing is still a PDF with a UUID name and a silent wait (T7).** Every button goes dashed for about 10 s with no "Preparing PDF…". The sheet then shows "E5BB7057-24DB-…" instead of "Sunday X v Railway 18 Oct.pdf", and there's no image card for WhatsApp. "Parents will think it's spam."

## What got better
- **Fearless fixes (T3): 12 taps down to 5.** The "Fix a ball" button sits right on the over card. Run chips replace the text field, the sheet previews "Will change: 2 → 3 runs.", and Save gives a clear "✓ Ball 0.5 fixed: 2 → 3 runs" banner with an "Edited" tag. The scary "Nothing changed." is gone. "This beats CricHeroes. I didn't have to think."
- **End-of-over card (T2).** The summary, bowler figures, a preselected next bowler (it correctly leaves out RAI Player 1) and "Looks right" sit in one card, and "Or just score the next ball." means it never blocks.
- **Text fixes:** "1 four · 0 sixes" on Kabir (October showed "1 fours"), the Dismissals date "16 Oct" (October showed a raw ISO timestamp), and Arjun's "1 not out" against Kabir's "2 not outs".
- **Example session works (T6):** last time "Try the example session" was dead. Now it opens a session with honest "SIMULATED" labels, focus areas and drills. It shows what the coaching *will* look like.

## New friction (after 4a / 4b)
- **Team row opens "Edit team".** On Teams, tapping "Sunday X" opens an edit form (Team name, colour chips, "Tap players in batting order. Tap again to take one out.") with a big "Save team" button. "I wanted to look, not edit. One wrong tap and I've reordered my batting." This may predate 4a/4b, but this is the first time I hit it.
- **"Back" on Dismissals landed on Home**, not on Arjun's profile. One Back tap may have been lost to lag, so treat this as unconfirmed, but I ended up on "Your cricket" and had to go back through Teams.
- **Home now shows three identical "LIVE MATCH Mumbai Strikers v Chennai Kings 10/1 (1.0)" cards** (October had two), all dated 16 Oct. These come from earlier panelists, but there's still no way to tell them apart or clear them. My own new match wasn't at the top.
- **Placeholder bowler chips get cut off** on the over card at `large` ("RAI Playe" clipped at the right edge). It's a horizontal scroller, but nothing shows that it scrolls.
- Not new: the junk player "R" is still the first player on the roster and in the batting-order chips.

## Quotes
- "Fix a ball, tap the ball, tap 3, save. Four taps. That's the one I'd show other coaches."
- "'Will change: 2 → 3 runs.' Thank you. That's what a scorer needs before pressing save."
- "Who caught it? The app still doesn't care."
- "Focus area: off-stump channel, front foot down earlier. Great, now put that on Arjun's page."
- "E5BB7057-something.pdf again."
- "Three clones of the same live match on Home now. Worse, not better."

## Harness notes (not app issues)
- The Expo dev-tools gear floats over the content. In T3 my first tap on ball 0.5 hit the gear and opened the Expo dev menu (Reload / Go home). I closed it and dragged the gear to the bottom-left. Those 2 taps (gear and close) are **not counted**.
- The simulator lagged about 1–3 s per tap. I waited and took new screenshots instead of tapping again. One repeat tap in T1 and one in T6 were lag repeats and are not counted.
- T1 detail is thinner than other tasks: the first text entry went into a field I didn't intend, and the final teams came from existing chips. The tap count (12 counted, 14 raw) is accurate, but I can't quote every T1 screen.
- No data was shared. The share sheet was dismissed by swiping down.
- The text size was `large` and the appearance dark throughout. Both are left as they were.

## Screenshots
- `t2_over_check_card.png`: end-of-over card with Fix a ball / Looks right and a preselected next bowler (bowler chip clipped at right)
- `t2_caught_no_fielder.png`: the scorecard shows "Caught" with no fielder
- `t3_fix_ball_chips.png`: the "Fix ball 0.5" sheet with run chips 0–7
- `t3_fixed_toast_edited.png`: "✓ Ball 0.5 fixed: 2 → 3 runs" banner and the Edited tag
- `t4_profile_still_no_wheel.png`: Arjun's profile with no wagon wheel or practice focus
- `t6_focus_area_simulated_session.png`: focus area and drills, only in the SIMULATED example session
- `t7_pdf_building_no_spinner.png`: all share buttons dashed while the PDF builds, with no progress text
- `t7_share_sheet_uuid_still.png`: share sheet with the UUID file name
