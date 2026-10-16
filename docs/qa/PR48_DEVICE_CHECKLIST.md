# iPhone checklist: PR #48 (UI recovery) + PR #51 (wagon wheel)

For the founder, on the iPhone build the coordinator installs. It takes about 10 minutes.
These are the checks the simulator can't do: haptics, sunlight, VoiceOver, real typing speed and the feel of the animations.
Quinn's simulator results are in `docs/screenshots/qa-pr48/` and the PR description.

**Before you start:** turn the ringer switch and Low Power Mode off, because Low Power Mode turns off haptics. Have two teams ready, or create them in step 1.
Mark each box: `[x]` pass, `[!]` fail. Add a note if it fails.

| # | Do this | Expected | Pass / fail |
|---|---|---|---|
| 1 | **Teams** › New team. Type a two-word name quickly, for example "Mumbai Strikers". Add a player with a two-word name. | The whole name is saved: no missing letters or words. The keyboard does **not** hide the field you are typing in. *(Known bug in the simulator: the keyboard covers the field and fast typing lost words. Mei is fixing it.)* | [ ] |
| 2 | Open a saved team from the list. Then open its first player and set **Batting hand: Left-handed** (needed for step 15, before the match is created). | The team editor opens without a crash (this was the old crash). The player saves. | [ ] |
| 3 | **Matches** › New match: two saved teams, T20 (20 overs), 11 a side › Create match. Do the toss and pick the openers. | The scoring pad appears with the score header. Keys are large enough to hit with one thumb. | [ ] |
| 4 | Tap **4**. | One firm **success** tap in your hand. A rope sweeps round the score header. The "Where did it go?" sheet slides up above the pad. | [ ] |
| 5 | On the sheet, tap once on the field (for example, cover). | The sheet closes after one tap. The ball shows in Ball by ball. | [ ] |
| 6 | Tap **6**, then tap **Skip** on the sheet. | A success tap and a ball arcs over the rope. Skip closes the sheet in one tap. | [ ] |
| 7 | Tap **4**, and while the sheet is still open, tap **1**. | The 1 is scored straight away and the sheet goes away by itself (auto-skip). There's no haptic on the 1. | [ ] |
| 8 | Tap **Wd**, then **Nb**. | No haptic for either. Both extras are added to the score and neither counts as a ball in the over. | [ ] |
| 9 | Tap **OUT** and finish the dismissal (caught, for example). | One **warning** buzz, which feels different from the 4. The bails pop. The next-batter prompt is announced once. | [ ] |
| 10 | Tap **Undo** twice, then **Redo** once. | **No haptic** on either Undo or Redo. A bar reads "Undone: … · Redo". Redo puts back the last undone ball. The score matches each step. The bar disappears after about 8 seconds. | [ ] |
| 11 | Finish the over (6 legal balls). | The over slides into the book, its chip springs into Recent overs and the next-bowler prompt appears. | [ ] |
| 12 | **More actions** (•••) › Match actions: turn **Sunlight mode** on and set "Ask where the ball went" to **Every scoring shot**. Go outside into direct sun. Then force-quit the app (swipe it away), reopen it and go back into the match. | It's readable in direct sun with no squinting. After reopening, Sunlight is **still on**. A 1 or 2 now also asks where it went. Set it back to Boundaries only. | [ ] |
| 13 | **Settings** (gear on Home) › turn **Haptics** off. Score a 4. Turn Haptics back on. | No haptic while it's off. The setting stays the same after you leave Settings and come back. | [ ] |
| 14 | Turn on **VoiceOver** (Settings › Accessibility, or triple-click the side button if you've set that shortcut). On the pad, double-tap **4**. | VoiceOver announces the ball and the new score once. The "Where did it go?" sheet offers a **list of named regions** instead of the drawing. The scorecard's wagon wheel reads a spoken summary, and swiping up or down steps through the balls. Turn VoiceOver off. | [ ] |
| 15 | Open the **scorecard**: tap a batter chip and then a line on the wheel. Tap a batter in the score header. In Ball by ball, tap a ball › set a placement › Clear placement. | The wheel shows that batter's shots. Tapping a line shows that ball ("Open this ball" opens the editor). The header opens the batter's own wheel. The left-hander's wheel has **Off and Leg swapped** compared with a right-hander's. Setting or clearing a shot does not change the score and does not mark the ball Edited. | [ ] |

**Also note, if you see it:** any text cut off at your normal text size, anything that's hard to read in Day (light) mode, and any tap that doesn't register the first time, especially tab-bar icons (there was a report that Analysis ignored icon taps).
