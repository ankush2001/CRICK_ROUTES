# Usability panel, October 2026

**Date:** 2026-10-16.
**Build:** `main` at 3f3d5ca (cycle 2 merged; cycle 3, PR #57, **not** included), as a Debug dev client on the iPhone 17 Pro simulator (iOS 27).
**Plan and prompts:** [plans/2026-10-16-usability-panel-cycle3.md](plans/2026-10-16-usability-panel-cycle3.md).

> These are **AI agents role-playing users**, not real people. They're good at catching obvious friction such as wrapping, dead taps, hidden actions and unclear feedback. They can't tell us whether real club players want the product. Run real-player sessions with marketing/interview-guide.md before treating any score as truth.
>
> **Test conditions:** the Mac was heavily loaded during some sessions, so input lag affected timings. The Expo dev-tools gear overlaps titles and back buttons in dev builds only, and is not counted as an app issue.

## Scores

| Persona | Conditions | Tasks fully done | Overall |
|---|---|---|---|
| Ravi Uncle, 54, club scorer | text size AX-XL, one thumb | 4 of 7 | **2 / 5** |
| Aanya, 14, junior batter | first time, gives up after 6 taps | 5 of 7 | **2.5 / 5** |
| Coach Farah, 38 | counts taps, compares with CricHeroes | 5 of 7 (53 taps) | **2.5 / 5** (she scored 5/10) |
| Sam, 27, low vision | AX-XXXL, labels and contrast | 2 of 7 | **2 / 5** |
| Dev, 31, outdoor scorer | light mode + Sunlight, gloves, fast | 6 of 7 (5 mis-hits) | **3.7 / 5** |

Per-task ease, averaged over the five personas (1 = hard, 5 = easy):

| # | Task | Average | Note |
|---|---|---|---|
| 1 | Set up a match | 2.4 | long form; "Score a match" opens an old unfinished match |
| 2 | Score an over: four (with where it went), wide, wicket | 3.4 | the keypad is the best-loved part of the app |
| 3 | Fix a wrong ball | 2.0 | **4 of 5 struggled** |
| 4 | Find a batter's wagon wheel | 2.6 | only inside the match; not on the player profile |
| 5 | Find nets record/import | 4.4 | one tap on Analysis |
| 6 | Find "what should I practise" | **1.4** | **0 of 5 found it outside the example session** |
| 7 | Share the scorecard | 3.2 | Share sits behind "…"; it failed for one persona |

## What people loved
- **The scoring keypad.** Mentioned by all 5: big keys with a symbol and a word ("4 four", "Wd wide", "OUT wicket"), plus clear confirmations ("Record wicket: Bowled").
- **"Where did it go?" after a four.** One tap on the field, and the line appears on the wagon wheel (Aanya, Farah, Ravi).
- **One-tap Undo with the Redo bar.** "Undone: No-ball", and nothing was lost (Dev).
- **The "THIS OVER" row** reads like a scorebook (Ravi). Linking net clips to a dismissal (Farah). The privacy wording "Nothing is uploaded" (Aanya).

## Top 10 friction points
Ranked by personas affected × severity. **Owner:** M = Mei (screens and components), T = Theo (matches), O = Omar (scoring core), Z = Zara (cloud).

| # | Problem | Who hit it | Severity | Fix | Owner | #57 helps? |
|---|---|---|---|---|---|---|
| 1 | **"What should I practise" can't be found.** It only exists inside the example session. Me › "My practice progress" needs profile linking first and gives no advice. | 5/5 | High: the main reason juniors and coaches open the app | Add a "What to practise" card on Home and on each player profile, built from real sessions and dismissals (with an honest "Record a session to get advice" empty state) | M | No |
| 2 | **Fixing a ball is slow and the feedback is wrong.** <ul><li>The ball list is buried in a scroll area, and shot placement comes before Correct ball.</li><li>Runs are typed (2 became "23"), and the number pad has no Done key and hides the field.</li><li>There's no confirmation after Save, and a second Save shows "Nothing changed." that **stays on screen**. At large text it traps the user (Back and tabs don't leave).</li></ul> | 4/5 | High | Use #57's ball list. In the correction sheet:<ul><li>runs as tappable run buttons, not text;</li><li>Correct-ball fields first, shot placement second;</li><li>a success toast that closes the sheet;</li><li>"Nothing changed" only if truly nothing changed, auto-dismissing;</li><li>never block navigation.</li></ul> | T | Partly: #57 adds the ball list from the score header |
| 3 | **The scoring screen leaves a tiny strip at large text.** The header and keypad leave about 100–120 pt; the score, batters and bowler scroll out of view; the shot sheet is crushed (Sam couldn't record the four's direction). | 4/5 | High (accessibility) | At large text sizes:<ul><li>shrink the keypad to its minimum;</li><li>collapse the header to one line (score · overs · striker);</li><li>open the shot sheet full-screen;</li><li>pin the score.</li></ul> | T + M | No |
| 4 | **Text breaks mid-word and clips at large sizes:** "Matc/hes", "Analy/sis", "Cho/ose to/bat", "Dismi/ssals", truncated titles, "10/1 (1.0" with no team names, bowler figures run together, stat numbers that don't scale | 3/5 | High (accessibility) | <ul><li>Tab labels: icon only above the size cap, with an accessibility label.</li><li>Buttons and chips: allow wrapping at word boundaries, never mid-word.</li><li>Stack rows vertically at AX sizes.</li><li>Scale the stat numbers.</li></ul> | M | No |
| 5 | **Share is hidden or broken.** It's behind "…" next to "Retire striker hurt"; the share sheet didn't appear for Aanya (twice); there's no progress indicator during the 3–4 s PDF build; the file is named with a UUID ("5A2C…pdf") | 5/5 | Medium-high | <ul><li>A visible Share button on the scorecard.</li><li>Open the share sheet after the menu finishes closing.</li><li>Show a spinner with "Preparing PDF…".</li><li>Filename "TeamA-v-TeamB-2026-10-16.pdf".</li><li>Consider a WhatsApp image card (as CricHeroes has).</li></ul> | T | No |
| 6 | **Match setup is long and surprising.** "Score a match" opens an old unfinished match; Home and Matches show duplicate identical live or unfinished matches; the form takes about 6 swipes with adult jargon (penalty runs, max overs per bowler); there's no clear Start; "FORMAT" appears twice; the opening bowler is auto-picked; the second-team picker offers the first team again | 4/5 | Medium | Use #57's Quick match as the default "Score a match" (resume only if the user picks it). Dedupe the unfinished list. Hide advanced rules behind "More rules". Exclude the chosen team. Ask for the opening bowler. | T | Yes, mostly (Quick match) |
| 7 | **Wagon wheel and coach data are scattered.** <ul><li>There's no wagon wheel on the player profile.</li><li>Catches have no fielder.</li><li>Dates are raw ("2026-10-16T13:37:18.223Z").</li><li>Plurals are wrong ("1 fours").</li><li>There's no side-by-side compare of two players.</li><li>Tapping a team opens Edit team, not its stats.</li></ul> | 4/5 | Medium | <ul><li>A career wagon wheel on the profile (Priya; `WagonWheel` is reusable).</li><li>Optional "caught by".</li><li>Format dates.</li><li>Fix plurals.</li><li>Team rows open a team view with Edit inside.</li><li>Coach compare later.</li></ul> | M + T (+ O for the fielder) | No |
| 8 | **Actions fail silently or look like links:** "Try the example session" did nothing (3 personas); Save with no confirmation; a stale layout after a text-size change until a reload | 4/5 | Medium | Fix the example-session tap target. Every action gives visible feedback. Rerender on font-scale change. | M | No |
| 9 | **Small or moving targets:** <ul><li>The Sunlight switch only responds on one half.</li><li>The gaps between keys ignore taps.</li><li>Chip rows reflow on select.</li><li>"Record wicket" jumps about 60 pt.</li><li>"End innings early" sits under "Reload saved match".</li><li>Redo is a small underlined word.</li><li>After a wicket, Undo moves to a different button.</li></ul> | 2/5 | Medium | Full-row hit areas, no gaps between keys, a stable layout, the destructive button separated, Redo as a button, and Undo kept in place | T + M | No |
| 10 | **Junior safety and colour-only cues:** nothing on age, parents or hiding a junior's name on shared PDFs and links; "Follow" doesn't say who can follow; a shared phone exposes every player's clips; live shown only by a red dot; team shown only by the avatar ring colour; several icons have no visible label ("…", share, sun, refresh, sync) | 2/5 | Medium (trust and accessibility) | <ul><li>A junior or privacy toggle per player (initials on shares).</li><li>"Who can follow" text.</li><li>Text labels on icons.</li><li>Shape or text alongside colour.</li></ul> Maya to review. | M + Z | No |

**Other findings:**
- Sunlight mode applies only to the scoring screen. Dev wanted it everywhere outdoors, and grey and brown secondary text is still weak in it.
- Region labels in the shot sheet don't scale with text size.
- The correction sheet's striker and bowler pickers list both teams.
- A placeholder player named "R" came from earlier QA data. This is not a bug, but it shows that single-letter names are allowed.

## Recommendation for cycle 4
1. **Merge PR #57 first.** Its ball list, over card and Quick match address parts of friction points 2 and 6.
2. Then run, in order:
   - **Cycle 4a, the scoring screen at large text (3, 4, 9):** Theo and Mei.
   - **Cycle 4b, "fearless fixes" finished (2):** Theo.
   - **Cycle 4c, "What to practise" (1):** Mei with Sam (the AI coach is out of scope). Start with a rules-based card from real session metrics, never invented numbers.
   - **Cycle 4d, share (5) and coach data (7):** Theo and Priya.
   - **Cycle 4e, junior safety and labels (10):** Mei, reviewed by Maya.
3. **Rerun the panel** after 4a and 4b, and **add 3 real club players** using the interview guide.

Raw per-persona reports and screenshots are in `docs/usability/2026-10/` (copied from the session scratchpad).

## Rerun after cycle 4a and 4b (2026-10-17/18)

**Build:** `main` at 56fb7b7 (4a-scoring, 4a-text and 4b merged; #62, #63, #65 and #66 **not** included), as a Debug dev client on the iPhone 17 Pro simulator with JS from Metro.
**Who:** the three most affected personas: Ravi, Sam and Farah. Same harness and tasks as above; prompts are in [plans/2026-10-17-cycle4-resume.md](plans/2026-10-17-cycle4-resume.md).

> These are still **AI agents role-playing users**, not real people, and the Mac was heavily loaded again. Treat any change of one point as a signal, not proof. The real-player kit (PR #67) is how we check this with people.

### Scores

| Persona | Conditions | October | Now | Notes |
|---|---|---|---|---|
| Ravi Uncle | AX-XL, one thumb | 2 / 5 | **2.5 / 5** | Ball fix and Quick match better; scoring an over got worse (blank run keys) |
| Sam | AX-XXXL, labels | 2 / 5 | **2.5 / 5** | Ball fix 1 → 4; the region list lets him record where a four went |
| Coach Farah | default text, counts taps | 2.5 / 5 (5/10 vs CricHeroes) | **3.5 / 5 (6/10)** | 47 taps vs 53; fixing a ball dropped from 12 taps to 5 |

Per-task ease, averaged over these three (1 = hard, 5 = easy):

| # | Task | October | Now | Change |
|---|---|---|---|---|
| 1 | Set up a match | 2.3 | 2.7 | Slightly better: Quick match with placeholder players |
| 2 | Score an over | 3.0 | 2.7 | **Worse at large text**: blank run keys, cramped panel |
| 3 | Fix a wrong ball | 1.3 | **4.0** | **Fixed (4b)**: run buttons, "Will change: 2 → 3 runs.", "Edited" tag |
| 4 | Find a batter's wagon wheel | 2.0 | 1.7 | Not addressed yet (4d-coach, #66, isn't merged) |
| 5 | Find nets record/import | 4.0 | 4.0 | Same |
| 6 | Find "what should I practise" | 1.3 | 2.3 | Better only because the example session now opens (#8); the real card (#62) isn't merged |
| 7 | Share the scorecard | 3.3 | 3.3 | Not addressed yet (4d-share, #63, isn't merged) |

### Friction points: what closed
- **#2 Fixing a ball:** closed for all three. Runs are buttons, the change is previewed, and the ball shows "Edited".
- **#8 Silent actions:** the example session opens and dates and plurals read correctly ("16 Oct", "1 four").
- **#3 and #4 Large text:** only partly. The region list for "where did it go" works at AX sizes, but words still break mid-word ("Matc/hes", "Team/s", "Choo/se to/bat") and the scoring panel is still too short at AX sizes.

### New or still open
1. **Blank run keys (new, regression).** With Sunlight mode on at accessibility text sizes, the 0–6 keys draw their digits at about 3–4 pt, so they look empty. Wd, Nb, B, LB, OUT and Undo are fine, and taps still register. In dark mode the digits are fine. Seen by Ravi and Sam. Owner: Theo (`MatchScreen` key text shrinking to fit a compact key).
2. **The scoring panel at AX sizes is still a "porthole".** "Choose the next batter above to carry on." points at a strip with no height. The end-of-over card and the wagon wheel in "More" are cut off. (Ravi, Sam.)
3. **Mid-word breaks remain** on the Matches and Teams titles, the toss choice and the shot sheet heading. The first text-size change garbles Home until a reload. (Ravi, Sam.)
4. **Home shows three identical live-match cards.** These are different unfinished matches with the same teams and score, so dedupe by id doesn't merge them. Show the start time, or group them. (Ravi, Farah.)
5. **A caught wicket doesn't ask for the fielder while scoring.** The fielder exists only when fixing a ball later. (Farah.)
6. Smaller:
   - tabs don't respond on the scoring screen;
   - the "Save fix" error flashes and scrolls away;
   - the next-bowler chip is clipped on the over card;
   - ball-list glyphs and avatar initials don't scale.

Waiting on open PRs: team rows open "Edit team" and there's no wagon wheel on the profile (#66); share still names the PDF with a UUID and shows no progress (#63); what to practise only exists in the simulated example session (#62).

Raw reports and screenshots: `docs/usability/2026-10/rerun/`.
