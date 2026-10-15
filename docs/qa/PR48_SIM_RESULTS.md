# Simulator results: PR #48 + PR #51 (Quinn, 2026-10-13 to 15)

**Build tested:** the native dev client of PR #48 already on simulator "iPhone 17 Pro" (iOS 27), with JS from `feature/wagon-wheel` (merged at `82c2900`) served by Metro `--offline`. It's a Debug build, so speed and typing behaviour are slower than in Release.
**Screenshots:** `docs/screenshots/qa-pr48/`, scaled to 900 px tall.
**Founder device script:** [PR48_DEVICE_CHECKLIST.md](PR48_DEVICE_CHECKLIST.md).

## Environment caveat
The host machine was badly overloaded throughout: load averages of 60 to 108 from other work (an iPhone `xcodebuild`, `diskimagesiod`, Chrome). Simulator input often arrived seconds late or was dropped, and the input connection went down twice. One cold boot of the simulator took more than 30 minutes. The coverage table below says what I actually exercised. Anything marked *not run* still needs the device checklist or a later simulator pass.

## Bugs, by severity

### High
1. **The keyboard covers the field you are typing in (every `Screen` form).** `components/ui.tsx` `Screen` renders a `ScrollView` without `automaticallyAdjustKeyboardInsets` (or a `KeyboardAvoidingView`). On Teams › New team, the Team name field sits under the keyboard: you can't see what you type, and the Return key doesn't move it into view. The same goes for Player name and the match-setup name fields.
   *Repro:* Teams › New team › tap Team name and type. *Screenshot:* `03-teams-keyboard-covers-field.png`.
   *Fix:* add `automaticallyAdjustKeyboardInsets` to the `Screen` `ScrollView` (`ui.tsx`, around line 47), or wrap it in a `KeyboardAvoidingView`. (The coordinator says Mei is fixing this.)

### Medium
2. **New team / New player / Edit player open their editor off-screen, with no scroll and no focus.** The editor card is added below the lists. With 22 players, the Player details card for "Edit player" is about three screens down. Tapping the button appears to do nothing, and VoiceOver focus doesn't move either.
   *Repro:* Teams › tap a player › Edit player. The view goes back to the top of the roster. *Screenshot:* `02-teams-save-error-offscreen.png` (also shows #3).
   *Fix:* open the editor as a `Sheet` (as #51 does for the ball editor), or `scrollTo` the editor and focus its first field.
3. **The team save error appears at the top of the page, far from Save, and is vague.** Save team with an empty name. The banner "Check team names, abbreviations, colours and player memberships." is shown above the fold while the user is looking at the Save button. Nothing marks the field that's wrong.
   *Repro:* Teams › New team › Save team with an empty name. *Screenshot:* `02-teams-save-error-offscreen.png`.
   *Fix:* show the error next to Save, or inline on the name field ("Give the team a name"), and disable Save until the name and abbreviation are filled in.
4. **Typed text was lost in name fields (needs device confirmation).** On the Debug simulator, fast typing into Player name kept only part of the text: "Rohit Sharma" followed by Return saved "R", and "Arjun Mehta" saved "Arjun". Single words typed without Return were fine. This looks like the controlled `TextInput` re-rendering the whole Teams screen on each keystroke, so iOS text-replacement events get overwritten. It might not happen in a Release build, but a scorer typing a two-word name quickly on an older phone could lose part of it. It is in device checklist step 1.
   *Fix (if it reproduces):* keep the name in local state inside the field and commit it on blur or save, or memoise the roster list so typing doesn't re-render it.

### Low
5. **Duplicate title on the player profile.** The heading reads "PLAYER PROFILE / R / Player profile": the eyebrow and the subtitle say the same thing. Drop one.
6. **Team colour for a new team defaults to Ember for every team.** Two new teams start with the same colour unless the user changes it. Consider defaulting to the next unused colour.
7. *(Dev-only, not a product bug)* The Expo dev-client floating tools button sits on top of the Home Settings button until you drag it away. It isn't in Release builds.

## Coverage

| Area | Result |
|---|---|
| Create 2 teams × 11 players (Teams) | **Done**, with bugs #1 to #4. Both teams show 11 players (`04-teams-two-teams-11-each.png`). |
| Open a saved team / player (old crash) | **Pass:** a saved player's profile and "Edit player" open without a crash. |
| T20 over: 4, 6, Wd, Nb, W, Undo/Redo, shot sheet | **Not run.** The host overload stopped the simulator (see the caveat). Covered by device checklist steps 3 to 11. |
| Scorecard wagon wheel, batter wheel, left-hander mirror, ball-editor set/clear shot | **Not run.** Device checklist step 15. |
| Sunlight persistence across a relaunch, Shot placement setting | **Not run.** Device checklist step 12. |
| Light mode, largest text size (Home + scoring) | **Not run.** Needs a simulator pass. |
| Tab taps on icon vs label | **Partial.** Teams icon taps switched tabs, but one icon tap was ignored straight after a drag gesture (inconclusive). Analysis icon not tested. |

## Automated checks
On PR #48's head (2026-10-13): `pnpm typecheck` passed, and `pnpm test` passed (core 132, mobile 119). `test:screens` had **1 failure**: `scoring persistence UI › rejects a scoring write if the account changed after opening` exceeded the 5 s Jest timeout. It was the first test in a cold run while Metro was starting, so it's likely load-related, but worth a `jest.setTimeout` or a rerun in CI. Lint didn't run because the chain stopped at that failure. I didn't rerun on #51 because the host load was too high to give meaningful timings. Theo's PR body reports everything green.

## Still to do (next simulator slot)
In this order: (a) the over with the shot sheet and Undo/Redo, (b) the wagon wheels, (c) Sunlight persistence, (d) light mode and the largest text size, (e) tab taps. The two teams of 11 (Mumbai Strikers, Chennai Kings) are already saved on the simulator, so the next pass can start at Matches › New match. Note: player "R" (Mumbai, first in the order) is still being edited. It was meant to become a left-hander for the mirrored-wheel check.
