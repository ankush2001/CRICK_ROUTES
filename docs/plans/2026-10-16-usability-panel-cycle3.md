# Usability panel + cycle 3: prompts (2026-10-16)

Base: `main` at 3f3d5ca. All cycle-2 PRs are merged and green locally.

**Runs:**
- **Cycle 3:** Theo, now, on `feature/cycle3-scoring` from `main`. No simulator.
- **Usability panel:** five simulated users, **one at a time**, on the simulator.
  - The coordinator first rebuilds the simulator dev client from `main` (Firebase and expo-updates are new native code). No other native build runs during panel sessions.
  - The coordinator runs Metro from the main checkout on port 8081 for the whole panel. Panelists don't need a worktree or `node_modules`; they only drive the simulator.
- At most two agents at a time: Theo plus one panelist.

## Cycle 3: Theo
> You are Theo (read `.claude/agents/theo.md`). Founder-approved cycle 3, from Kabir's teardown (docs/COMPETITOR_TEARDOWN.md, ideas #36, #38, #39 in docs/IDEAS.md). All of it is in `mobile/src/features/matches/**`, which you own. Branch `feature/cycle3-scoring` from `origin/main`.
>
> 1. **One-tap fixes ("fearless fixes").** Tap the score header to open the ball list for the innings, grouped by over and using the ball glyphs.
>    - Tapping a ball opens the existing correction/shot editor sheet.
>    - Works during and after the match. Completed matches open read-only by default; **Edit** asks once ("Editing a finished match changes its stats").
>    - When changing the striker or bowler, offer "this ball only" or "from this ball to the end of the over/innings" if core corrections support it. If core doesn't, list it as a follow-up for Omar and do only "this ball only".
>    - Edits stay in history and are marked "Edited". Undo and redo still work.
> 2. **End-of-over check card.** When an over completes, a compact card above the keypad shows:
>    - the over's six or more ball glyphs, runs, wickets and bowler figures;
>    - **Looks right** (primary, one tap) and **Fix a ball** (opens that over in the ball list);
>    - a **Next bowler** picker that respects the overs-per-bowler limit and the rule that the same bowler can't bowl consecutive overs. The usual next bowler (the one from two overs ago) is preselected.
>
>    It must never block scoring: the next run key accepts the card. It merges with the existing "Choose the next bowler" announcement into one announcement (keep Maya's fix). VoiceOver reads it as one summary.
> 3. **Score now, name later from Matches.** Mei's `/first-match` already makes placeholder players ("ACE Player 3") saved to the roster with matching ids, and renames show in past matches (playerNames.ts).
>    - Make **Quick match** reachable from the Matches tab: pick or type two team names and overs, start scoring immediately with placeholders.
>    - After the match a "Name your players" card lets you rename placeholders in one sheet.
>    - Reuse Mei's helpers; don't duplicate them.
>
> **Tests:**
> - the ball list grouping and opening a ball;
> - the read-only versus edit prompt for finished matches;
> - the card appearing at the end of an over, "Looks right", accepting by the next key, and the bowler picker rules (limit, no consecutive overs, preselect);
> - the quick match with placeholders and the rename sheet;
> - no haptics replayed on edits.
>
> Run the four checks (`pnpm typecheck && pnpm test && pnpm --filter @crick-routes/mobile test:screens && pnpm --filter @crick-routes/mobile lint`, Node 24). **Commit and push after each feature** (session limits stop agents mid-task). Open a PR to `main`. No native builds or simulator. Report what you built, the tests, a screenshot plan and any core follow-ups.

## Usability panel: one prompt per persona
These are **AI agents role-playing real users**. They catch obvious friction but don't replace real players; Kabir's interview guide in marketing/ covers real people. Results go to `docs/USABILITY_PANEL_2026-10.md`, which the coordinator compiles.

**Harness, the same for every panelist:**
- Simulator "iPhone 17 Pro", UDID C7E7F7DA-8CA1-492C-B363-7D977CACEC3D. Take the lock with `mkdir /tmp/crickroutes-sim.lock` and `rmdir` it at the end, even on failure.
- The app is already open, served from Metro on 8081. If it isn't, run `xcrun simctl openurl <udid> "exp+crick-routes://expo-development-client/?url=http%3A%2F%2F127.0.0.1%3A8081"`.
- Drive it only with `mcp__Claude_Code_iOS_Simulator__control`: tap with `duration: 0.15`, swipe, text, screenshot.
- Persona settings, through `xcrun simctl ui <udid> ...`: `appearance light|dark`, and `content_size <size>` for text size. Reset to dark and `large` at the end.
- **Act as the persona.** Don't read source code or docs during tasks; you only know what's on screen. Think aloud in writing at every step.
- **Record per task:** success (yes / partial / no), number of taps, rough time, every hesitation, mis-tap or confusing word (quote the on-screen text), and screenshots at friction points only (resize with `sips -Z 900`).
- **Tasks:**
  1. Set up a first match from nothing.
  2. Score one over that includes a four (and say where it went), a wide and a wicket.
  3. Fix a wrong ball.
  4. Find a batter's wagon wheel.
  5. Find where to record or import nets video. Don't record; the simulator has no camera.
  6. Find "what should I practise".
  7. Share the scorecard. Stop at the share sheet.
- **Output:** write `PANEL_<name>.md` plus screenshots to `/private/tmp/claude-501/-Users-ankushchoudhary-Developer-CRICK-ROUTES/43cf1b28-0e76-4774-983b-d76ad1110de8/scratchpad/panel/<name>/`. It should hold a task table, quotes, a 1–5 ease score per task and overall, the top 3 frustrations, and one thing they loved.
- Don't change app settings beyond the persona's needs. If a previous panelist's data exists, use it; it's realistic for a shared club phone.

**Personas:**
1. **Ravi Uncle, 54, club scorer.** Reading glasses: text size `accessibility-extra-large`. One thumb. Scores every Sunday on paper, distrusts apps, hates hidden menus. Patient but gives up if lost twice.
2. **Aanya, 14, junior batter.** First time using the app; wants her nets videos and "what am I doing wrong". Short attention span: if a task takes more than about 6 taps without progress, she skips it. Watch for junior-safety and privacy wording.
3. **Coach Farah, 38, academy coach.** Scores a match, then reviews two players. Fast, impatient, counts taps, compares everything to CricHeroes.
4. **Sam, 27, low vision.** Uses VoiceOver for the whole flow. The simulator's VoiceOver can't be driven reliably, so judge from accessibility labels instead: use the screenshot plus the visible element text, note unlabeled icons, and check that a ball, the shot sheet and the wagon wheel can be done without precise tapping (region list). Text size `accessibility-extra-extra-extra-large`.
5. **Dev, 31, outdoor scorer.** Bright sun, so he turns on Sunlight mode. Wears gloves, so he taps fast and imprecisely (tap near button edges). Scores quickly, makes mistakes and relies on Undo/Redo. Light appearance.

## Afterwards (coordinator)
1. Compile `docs/USABILITY_PANEL_2026-10.md` with:
   - a per-persona summary;
   - the top 10 friction points, ranked by how many personas hit them × severity;
   - fixes, each assigned to an owner (Mei for screens and components, Theo for matches).
2. Open it as a PR together with the screenshots, resized and kept small.
3. Ask the founder which fixes go into cycle 4.
