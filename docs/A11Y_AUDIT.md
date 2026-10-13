# Accessibility audit: Expo app (`mobile/src/`)

Ivy (Design Studio), **2026-10-13**, against `main` at `3f77956`. This is a report only: no app code was changed, so it doesn't conflict with Mei's `feature/expo-ui-recovery` work. Parity reference: the SwiftUI client in `ios/CrickRoutes/` (for example `Features/Matches/ScoringScreen.swift` and `Features/Analysis/PitchMapView.swift`), which already had most of the behaviour asked for below.

**Method.** I read every screen and component under `mobile/src/app`, `features`, `components` and `design`. A TypeScript-checker script listed every JSX child that can turn into a string or number outside `<Text>`. I computed WCAG 2.x contrast ratios from `design/tokens.json`, with alpha blended onto the real background. I reproduced the `<Text>` crash in a throwaway Jest render test, which I deleted afterwards. `pnpm --filter @crick-routes/mobile test:screens` passes (6/6) on `main`.

**Not verified:** nothing ran on a device or simulator, and I made no native builds, so I haven't heard VoiceOver or TalkBack or looked at real Dynamic Type sizes. Everything except M1 comes from reading the code. Each fix still needs a check on a device at the largest text size with VoiceOver and with TalkBack.

---

## For Mei's component layer: checklist

Fix these once in `components/ui.tsx` (or its replacement) and most screens get them for free.

- [ ] **No bare text in a `View`.** `Card`, `Screen` and any container must never get a string, number or `{" "}` child. Optionally add a dev-only guard that throws on a string child. The current crash is M1.
- [ ] **`Button`** takes `accessibilityLabel` (defaults to `title`), `accessibilityHint` and `variant` (`primary | secondary | destructive | quiet`). Volt is for the one primary action per area (DESIGN.md: "Nothing else is volt"). The `✓` glyph must not be in the spoken label, and selection goes in `accessibilityState.selected`.
- [ ] **`Choices`** is a real group: the container gets `accessibilityRole="radiogroup"` and `accessibilityLabel={label}`. Each option gets `accessibilityRole="radio"` and `accessibilityState={{ checked }}`; check that iOS reads "selected" and fall back to `button` + `selected` if it doesn't. A selected option looks different (filled) from unselected ones (outlined), not just a `✓`. Options always show human words, never enum ids (`noBall`, `COVER_DRIVE`).
- [ ] **`Toggle`/`Switch` row** for every on/off setting (`accessibilityRole="switch"`, `accessibilityState={{ checked }}`). No "On/Off" or "tap to mute" in button titles.
- [ ] **`Disclosure`** for show/hide sections, with `accessibilityState={{ expanded }}`.
- [ ] **`Field`** passes through `keyboardType`, `inputMode`, `textContentType`, `autoComplete` and `returnKeyType`. The visible label is hidden from the screen reader because the input already carries it (or use `nativeID` + `accessibilityLabelledBy` on Android). Add `NumberField` (number-pad, or a stepper for 0–9).
- [ ] **`announce(message)`** helper: `AccessibilityInfo.announceForAccessibility` on iOS (`accessibilityLiveRegion` does nothing on iOS); keep the live region for Android. `ErrorText` uses it whenever its message changes.
- [ ] **Focus helper** (`useFocusOnMount(ref)`, which calls `AccessibilityInfo.setAccessibilityFocus(findNodeHandle(ref))`) for every inline panel or sheet that opens. When it closes, focus goes back to the control that opened it.
- [ ] **Theme**: `tokens.ts` exports both palettes and picks one with `useColorScheme()`, honouring Increase Contrast and Bold Text where the platform tells us. Nothing is hard-coded (`#FFB547`, `#254435`, `#DBFF00`, `#C3F953`).
- [ ] **Type ramp** from `tokens.json` (`display 44 … micro 12`) as text styles that all scale. Only display numerals and the tab bar get `maxFontSizeMultiplier`, and the full value is still in their accessibility label.
- [ ] **Charts** (pitch map now, wagon wheel and progress when rebuilt): one element with `accessibilityLabel` (what the chart is) and `accessibilityValue` (a spoken summary), `accessibilityRole="adjustable"` with increment/decrement to step through the items, and no colour-only encoding (use shape + fill, per tokens `encoding`).
- [ ] **Targets** at least 44 pt (48 for scoring, 56 recommended for outdoor scoring) and at least 8 pt apart. Use `hitSlop` for small visual marks.
- [ ] **Motion**: any new animation checks `AccessibilityInfo.isReduceMotionEnabled()` (or Reanimated's `useReducedMotion`) and falls back to a 0.15 s fade (tokens `motion.reducedMotion`).
- [ ] **Readable numbers**: scores, overs and figures get spoken labels ("24 for 1, 3.2 overs"; "12 not out off 9 balls"), not "24 slash 1".

---

## Must-fix

### M1. Crash: "Text strings must be rendered within a `<Text>` component" — **Teams › Team details** (reproduced)
- **Where:** `mobile/src/features/teams/TeamsScreen.tsx:287`. A stray `{" "}` sits at the start of the fragment that shows "Share saved team" and "Delete team" inside `<Card>` (a `View`).
- **When:** Teams → tap any *saved* team. A new, unsaved team doesn't trigger it, because the fragment only renders when `roster.teams.some(t => t.id === team.id)`.
- **Evidence:** rendering `TeamsScreen` with one saved team and pressing it throws `Invariant Violation: Text strings must be rendered within a <Text> component. Detected attempt to render " " string within a <View> component.` The static scan found no other string or number child outside `Text` anywhere in `mobile/src`. The only other flags were the generic `children` slots of `Screen`/`Card` in `components/ui.tsx:25,41`.
- **Fix:** delete line 287 (`{" "}`). Add a regression render test, for example:
  ```tsx
  // mobile/__tests__/teams.screen-test.tsx
  jest.mock('../src/data/database',()=>({database:async()=>({roster:{get:async()=>({teams:[{id:'t1',name:'Aces',shortName:'AC',colorHex:'#F97316',playerIDs:[]}],players:[],revision:1})},matches:{list:async()=>[]}})}));
  await render(<TeamsScreen/>);
  await fireEvent.press(await screen.findByRole('button',{name:/AC · Aces/}));
  expect(await screen.findByText('Team details')).toBeTruthy();
  ```
- **Component:** Teams screen. Also the `Card`/`Screen` guard in the checklist.

### M2. Scoring changes are silent for VoiceOver users — **Matches › Scorer**
- **Where:** `features/matches/MatchScreen.tsx:226-233` (`event`), `:185-225` (`save`), score card `:497-518`.
- **Problem:** after "4" (or any key) the score updates silently. The only spoken feedback is `accessibilityLiveRegion="polite"` on "Saving…" (`:514`), and that only works on Android. A blind or eyes-on-the-game scorer can't confirm a ball was recorded. The score also reads as "24 slash 1" (`:501-503`), overs as "3.2 / 6 overs" (`:505`), and "FREE HIT" (`:512`) is never announced.
- **Fix:** after a successful `save`, call `announce()` with what happened and the new state, for example "Four. Aces 24 for 1, 3.2 overs. Free hit next." (SwiftUI equivalents: `ScoringScreen.swift:283`, `:376`). Group the score card into one element (`accessible` + `accessibilityLabel`) using spoken forms. Announce prompts ("Choose the next batter") when `state.prompt` changes.
- **Component:** Scorer header / `announce` helper.

### M3. Scoring keys have unhelpful or raw labels — **Matches › Scorer, Extras or wicket, Correction panel**
- **Where:** run keys `MatchScreen.tsx:606-619` (titles "Dot", "1" … "6"); extras and wicket choices with enum ids `:414-417` (format), `:688-691` (`noBall`, `legBye`), `:697-707` (`runOut`, `hitWicket`, `obstructingField`); `CorrectionPanel.tsx:18-31` (same ids), `:146`, `:152`.
- **Problem:** VoiceOver says "1, button", with no "run" and no hint, and it reads camel-case ids as one word. There is no direct Wicket key. A wicket needs a 3-step form (`:678-728`).
- **Fix:** labels "Dot ball", "1 run", "2 runs", "Four", "Six" with hint "Records the ball" (as `ScoringScreen.swift:547-549`). Map every enum to words ("No-ball", "Leg bye", "Run out", "Hit wicket", "Obstructing the field", "Standard", "Box cricket", "Gully"). Add a **Wicket** key that opens a focused panel (M7) with the dismissal list. When relabelling, update the selectors in `mobile/__tests__/scoring.screen-test.tsx` (it looks up `{name:'4'}` and `{name:'Dot'}`).
- **Component:** scoring keypad; `Choices` options.

### M4. Selection state isn't exposed (and the tick is read aloud) — **all choice lists, especially Matches**
- **Where:** Matches has its own `Button`/`Choices` with no `selected` state: `MatchScreen.tsx:38-58`, `:80-105` (tick added to the title at `:98`). The shared `Button` puts the glyph in the text: `components/ui.tsx:67-70`.
- **Problem:** in Matches, picking striker, bowler, toss winner, extra or dismissal gives no "selected" announcement, only "check mark, …" when VoiceOver reads the glyph. Visually, selected and unselected options are identical volt blocks apart from a small `✓`.
- **Fix:** delete the local copies in `MatchScreen.tsx` and use the shared component. In the shared component, set `accessibilityLabel={title}`, keep `accessibilityState.selected/checked`, show the tick as a decorative icon, and give the selected option a distinct look (checklist "Choices").
- **Component:** `Button`, `Choices`.

### M5. The scoring pad is out of thumb reach and Undo is buried — **Matches › Scorer layout**
- **Where:** `MatchScreen.tsx:280-457`: one long `ScrollView`. Above the keys come "Import shared match", "All matches", "Share match / PDF" (`:294-315`), the score card and the corrections toggle (`:519`). **Undo** (`:333-355`) comes *after* the whole Scorer, including every innings card (`:750-777`) and the full ball-by-ball list (`:778-801`), so it moves further down with every ball.
- **Problem:** one-handed scoring at the nets means scrolling for every ball. VoiceOver users have to swipe past the entire scorecard to reach Undo. "Retire striker hurt" sits right next to "No-ball" in the same style (`:627-638`), so a mis-tap is easy.
- **Fix:** a fixed bottom keypad (`SafeAreaView edges={['bottom']}` outside the `ScrollView`). Rows of at least 56 pt: `0 1 2 3` / `4 6 Wkt Undo` / `Wide No-ball Bye Leg bye`, with walls above when box cricket is on (SwiftUI keeps the keypad fixed: `ScoringScreen.swift:159`, 4-column grid `:494`). Move rare actions (Retire, Swap strike, End innings, Share, Reload) to a "More" menu or the header, styled secondary or destructive. Make the Undo confirmation say what it removes ("Undo 4 runs to Ravi, ball 3.2?"). Cap the keypad labels' scaling (`maxFontSizeMultiplier≈1.5`) because the keys have spoken labels; let the header and scorecard scroll.
- **Component:** Scorer screen layout; `Button` variants.

### M6. Errors aren't announced on iOS — **all screens via `ErrorText`, Matches inline error**
- **Where:** `components/ui.tsx:129-135`, `MatchScreen.tsx:289-293`.
- **Problem:** `accessibilityRole="alert"` doesn't make VoiceOver speak. A rejected ball ("That combination … is not valid", "Only the match owner …") or a failed save is silent. The error also appears at the top of a long scroll, away from the key that was pressed.
- **Fix:** `ErrorText` calls `announce(message)` in an effect when `message` changes. In Scorer, also show the error just above the keypad.
- **Component:** `ErrorText`.

### M7. Panels open without moving focus — **Analysis review, Matches corrections, drills, Teams, Share import, Dismissals linking**
- **Where:** Review card shown at `AnalysisScreen.tsx:264-272`, *above* the pitch map and video, but opened from the Review deck at the bottom (`:369-377`), from map markers (`:278-281`) or from evidence buttons (`:300-303`). Drill card `:355-368`, opened from `:313-319`. Correction panel `MatchScreen.tsx:792-800`. Advanced corrections `CorrectionPanel.tsx:228-236`. Team/Player details `TeamsScreen.tsx:212`, `:343`. Share "Review import" `ShareScreen.tsx:310` (after a QR scan). Dismissals "Link clips" `DismissalsScreen.tsx:289`.
- **Problem:** VoiceOver focus stays on the button that was pressed, and nothing is announced. On Analysis the new card is off-screen above, so sighted large-text users don't see it either. There's no expanded state on the disclosure buttons.
- **Fix:** move focus to the panel heading when it opens (focus helper) and scroll it into view. When it closes, return focus to the control that opened it. Better still, make the Review card and Correction panel real sheets (`Modal` with `presentationStyle="pageSheet"` or `@gorhom/bottom-sheet`, with `accessibilityViewIsModal`). Give "Advanced corrections" `accessibilityState.expanded`.
- **Component:** Focus helper, `Disclosure`, sheet component.

### M8. The pitch map has no spoken summary, uses colour alone, and has 32 pt targets — **Analysis › Pitch map**
- **Where:** `AnalysisScreen.tsx:578-628`.
- **Problem:** the container has no label or summary, so VoiceOver hits N anonymous "Review ball 3, pitch confidence 72 percent" buttons in data order, with no length, line or contact. Low confidence is shown only by colour (`#DBFF00` vs `#C6BFA8`, `:620`), against DESIGN.md "Colour is never alone" and tokens `lowStyle: hollow + 50% opacity`. Markers are 32×32 pt (`:609-610`) and can overlap.
- **Fix:** one `adjustable` element: label "Pitch map", value "12 deliveries: 5 good length, 4 short, 3 full; 2 low confidence". Swipe up or down moves between balls and announces "Ball 3, good length, 6.2 metres, middled, low confidence". Double-tap opens review (port `PitchMapView.swift:52-63`). Use shape + fill for contact and confidence. Give markers a 44 pt hit area (`hitSlop`), and offset overlapping ones.
- **Component:** chart pattern; Analysis.

### M9. Toggles look like buttons — **Match rules, Correction "Boundary", Live voice, Settings Photos, Advanced corrections**
- **Where:** `MatchRules.tsx:75-80` ("Re-bowl no balls: On"), `CorrectionPanel.tsx:85-89` (Boundary, state only through the `✓`), `LiveCapturePanel.tsx:288-296` ("Voice callouts on · tap to mute"), `SettingsScreen.tsx:118-132` (Photos), `CameraLinkPanel.tsx:93-120` (Look for new camera clips).
- **Problem:** screen readers announce "button" with the state hidden inside the title, so users can't tell whether a press will turn it on or off. Switch Control and Voice Control users get the wrong control type.
- **Fix:** a `Toggle` row (`Switch` or `accessibilityRole="switch"` + `accessibilityState.checked`) with a plain label ("Voice callouts").
- **Component:** `Toggle`.

### M10. Number entry uses the full keyboard and reads labels twice — **every numeric `Field`**
- **Where:** `components/ui.tsx:74-98` (`...rest` only allows `maxLength`/`multiline`, `:82-84`; label shown at `:88` *and* set as `accessibilityLabel` at `:90`). Local copy `MatchScreen.tsx:59-79`. Numeric uses: `MatchScreen.tsx:421-426`, `:680-685`; `MatchRules.tsx:47-63`, `:81-85`; `CorrectionPanel.tsx:73-78`, `:251-260`; `AnalysisScreen.tsx:688-693`. Phone and code: `MeScreen.tsx:309-313`, `:327-331`.
- **Problem:** typing runs on a QWERTY keyboard is slow and error-prone on the wicket path. VoiceOver reads the label as text and then again on the field. The phone field has no `phone-pad`, and the SMS code has no one-time-code autofill.
- **Fix:** pass-through props, `NumberField` (`keyboardType="number-pad"`, or a stepper for 0–9 runs), `phone-pad` + `textContentType="telephoneNumber"` + `autoComplete="tel"`, and `textContentType="oneTimeCode"` + `autoComplete="sms-otp"`. Hide the visible label from accessibility.
- **Component:** `Field`.

### M11. Tapping calibration points with VoiceOver silently places wrong points — **Analyse this video, Live speed**
- **Where:** `AnalysisSetup.tsx:318-337`, `LiveCapturePanel.tsx:342-360`.
- **Problem:** the whole frame is one button labelled with the next point ("Near middle stump base"). Double-tapping with VoiceOver activates at the *centre* of the view, so a point lands in the wrong place without any warning. Wrong taps feed length and speed (an honesty risk). DESIGN.md (Calibration › Accessibility) says the taps need sight and should point users to Skip.
- **Fix:** when `AccessibilityInfo.isScreenReaderEnabled()`, label the frame "Calibration needs sight: ask someone to tap the stumps, or skip calibration", disable activation, and put focus on Skip. Add numbered point buttons and arrow nudges for Switch and Voice Control (DESIGN.md spec).
- **Component:** calibration view.

---

## Should-fix

| # | Where | Problem | Fix | Component / screen |
|---|---|---|---|---|
| S1 | `design/tokens.ts:2-6`, `app.json:8` (`userInterfaceStyle: "dark"`), `_layout.tsx:23` | Only dark tokens are exported and the app is locked to dark. The SwiftUI app followed the system setting, and light is an accessibility preference for some low-vision users. Increase Contrast and Bold Text are ignored. | Export both palettes and switch with `useColorScheme()`. Before shipping light, fix the light failures in the contrast table (textTertiary, chalk/accent on pitch, disabled button). | Theme |
| S2 | `_layout.tsx:30-31` | Tab labels have no icons and a fixed 13 pt that scales unchecked; at accessibility sizes "Analysis"/"Matches" truncate. There's also no non-text cue. | Add icons (SF Symbols / Material via `expo-symbols` or vector icons), `tabBarAllowFontScaling` with a capped multiplier (~1.3), and `tabBarAccessibilityLabel`. | Tab bar |
| S3 | `MatchScreen.tsx:756-775`, `CloudScreen.tsx:485-501` | Scorecard rows read as "Ravi dot 12 star slash 9 bowled" and "2.0 slash 0 slash 14 slash 1". | Row `accessibilityLabel`: "Ravi, 12 not out off 9 balls" / "Sam, 2 overs, 0 maidens, 14 runs, 1 wicket" (`ScoringScreen.swift:348`, `:361`). Use a table layout with column headers. | Scorecard, Live follow |
| S4 | `MatchScreen.tsx:93`, `:392`, `:498`, `:679`, `:752` | Section titles have no `header` role, so the VoiceOver rotor can't jump between sections on Matches. | Use `Card title` or `accessibilityRole="header"`. | Matches |
| S5 | `AnalysisScreen.tsx:185`, `:188-192`, `:373`, `:645-649` | Raw enums shown and spoken: `PARTIALLY_ANALYZED`, `NO_CALIBRATION: …`, `COVER_DRIVE`, `THICK_EDGE`. | Word maps in `packages/core` (unit-tested, like `ConfidenceBadgeText`). Show the message, not the code. | Analysis, Review deck |
| S6 | `AnalysisScreen.tsx:629-727` | **Review deck at large text**: 18 shot chips + 6 contact chips + a field + 4 volt buttons stack into several screens per ball. Every deck entry (`:370-376`) is a full-width volt button. | Shot and contact as one picker row each ("Shot: cover drive", opens a list). Confirm / Not a delivery / Correct as a sticky action row. Port the swipe actions from `ReviewDeck.swift:136` as `accessibilityActions` (confirm, reject, next). | Review deck |
| S7 | `LiveCapturePanel.tsx:228-234`, `:259-267` | Native TTS speaks callouts over VoiceOver. New ball readings and notices ("Phone moved") aren't announced to screen-reader users. | If a screen reader is on, call `announce()` instead of `speak`. Always announce "Phone moved: recalibrate". | Live speed |
| S8 | `LiveCapturePanel.tsx:200-204`, `CapturePanel.tsx:126-136`, `ShareScreen.tsx:296-305` | Camera previews have no label. A successful QR scan isn't announced. | `accessibilityLabel="Camera preview"` and `accessible`. Announce "Code scanned: review import" and move focus (M7). | Capture, Share |
| S9 | `ShareScreen.tsx:133-142` | The QR `View` has `accessibilityLabel` but not `accessible`, so on iOS it isn't focusable. | `accessible accessibilityRole="image"`, and say what it shares ("QR code for Aces v Bees scorecard"). | Share |
| S10 | `MatchScreen.tsx:383`, `HomeScreen.tsx:68`, `AnalysisScreen.tsx:439`, `MeScreen.tsx:435` | List buttons pack data into titles: "AC v BE · 24/1 (3.2)", locale timestamps. Spoken letter by letter or as "slash". | `accessibilityLabel` in words: "Aces versus Bees, 24 for 1 after 3.2 overs, unfinished". Visible text stays short. | Lists |
| S11 | `AnalysisScreen.tsx:378-405`, `MatchScreen.tsx:731-749`, `MeScreen.tsx:212-274`, `TeamsScreen.tsx` delete buttons | Destructive actions look exactly like primary ones (volt). Confirmed by alert, but easy to hit and visually loud. | `variant="destructive"` placed away from frequent actions. Alert destructive buttons already use `style: "destructive"`; keep that. | `Button` variants |
| S12 | `components/ui.tsx:142`, tokens `surface` vs `background` 1.16:1 | Cards don't separate from the background (no `surfaceStroke` border), so large-text layouts read as one wall, especially in sunlight. | 1 pt `surfaceStroke` border and spacing tokens (`spacing.l` between cards). | `Card` |
| S13 | `MeScreen.tsx:363-370` | The progress "chart" is one `Body` joined with `\n`, so VoiceOver reads every session in one breath. | Rows (one element per session) or a chart with summary + adjustable steps (checklist "Charts"). | Me › Progress |
| S14 | Scoring has no haptics | The SwiftUI scorer gave haptic confirmation (`ScoringScreen.swift:117`). Outdoors, without looking, there's no confirmation. | `expo-haptics` success / warning on record, undo and rejection. | Scorer |

---

## Nice

| # | Where | Suggestion |
|---|---|---|
| N1 | `AnalysisSetup.tsx:347-365`, `LiveCapturePanel.tsx:369-386` | Calibration digits in 20 pt dots scale with text and overflow. Use `allowFontScaling={false}` on the digit; the count is already in text below. |
| N2 | `MatchScreen.tsx:812-817` (`score` 44 pt) | Cap the display numerals with `maxFontSizeMultiplier≈2` so "124/10" doesn't wrap at AX5; the full value is in the spoken label (M2). |
| N3 | `components/ui.tsx:159`, `MatchScreen.tsx:835` | Hard-coded `#FFB547`. Use `colors.warning`, and add an icon so errors don't depend on colour alone. |
| N4 | `AnalysisScreen.tsx:185-186` | "Confidence 78%" should use the confidence badge words ("Medium confidence, based on 18 balls"), per DESIGN.md, for honesty and screen-reader parity. |
| N5 | Reduced motion | No animations exist yet, so nothing to fix. Apply the checklist rule as Mei adds motion (marker drop, sheet springs). |
| N6 | Bold Text (iOS) | `AccessibilityInfo.isBoldTextEnabled()`: bump body to semibold when it's on. |
| N7 | `MatchScreen.tsx:288`, `:811` (`muted` 14 pt) | Below the 15 pt callout size. Use `caption`/`callout` from the type ramp, at least 13 pt. |

---

## Contrast (WCAG 2.x, computed from `design/tokens.json`, alpha blended)

The app currently renders **dark only**, so the light column applies once S1 lands. AA: 4.5:1 text, 3:1 large text and non-text marks. For outdoor scoring, aim for **7:1** on anything glanced at in sunlight.

| Pair | Dark | Light | Note |
|---|---|---|---|
| textPrimary on background / surface | 16.80 / 14.51 | 16.24 / 18.20 | OK |
| textSecondary on background / surface | 6.79 / 6.35 | 4.89 / 5.09 | AA; below 7:1 outdoors, so don't use it for scoring state |
| textTertiary on background / surface | 4.80 / 4.60 | **3.92** / **4.04** | Light **fails AA**; dark is marginal. Captions only, never key info |
| accent (volt) on surface / background | 14.14 / 16.37 | 5.14 / 4.59 | OK (light background is marginal) |
| onAccent on accent (button text) | 15.95 | 5.14 | OK |
| warning / error on surface | 9.49 | 6.33 | OK |
| simulated on surface | 9.90 | 5.88 | OK |
| pitchLabel on pitch | 4.78 | 4.89 | OK |
| chalk on pitch | 5.17 | **1.59** | Light fails (creases and lines vanish) |
| accent on pitch (selected marker) | 6.82 | **3.07** | Light is marginal for non-text |
| contact.beaten / noContact / pads on pitch | **2.67** / 3.08 / 3.53 | 3.29 / 3.10 / 3.67 | Dark beaten **fails 3:1**: add an outline or put markers on turf |
| surface vs background | 1.16 | 1.12 | Cards blend in (S12) |
| disabled button (0.45 opacity) text | 4.16 | **1.91** | Light disabled is unreadable; show disabled as an outline plus a reason |
| Pitch map now: `#DBFF00` / `#C6BFA8` on `#254435` | 9.36 / 5.84 | — | Passes, but the two confidence levels differ only by colour (M8) |
| Calibration dot `#C3F953` on mid-grey video | 3.20 | — | Add a dark ring (it has one in `AnalysisSetup`, not in `LiveCapturePanel`) |

**Sunlight:** the dark theme reflects badly outdoors. Volt-on-black buttons (15.95:1, heavy weight) hold up best. Keep scoring state in textPrimary or volt at 600+ weight, never secondary or tertiary. Consider an outdoor high-contrast theme (light background, textPrimary 16:1) as a scorer setting once S1 exists. Everything being volt today also dilutes the one signal outdoor users look for.

---

## Coverage notes
- **Touch targets:** `Button` has `minHeight: 48` (`ui.tsx:145`, `MatchScreen.tsx:823`), which is fine. The one undersized target is the pitch map markers (M8). Gaps are 8 pt (`wrap`), which is fine.
- **Dynamic Type:** RN `Text` scales by default and nobody disables `allowFontScaling`, which is good. There's no fixed-height text container except the calibration dots (N1). Video and camera boxes have fixed heights (230/250/300 pt) but no text. The real large-text risks are length and layout (M5, S2, S6), not clipping.
- **Wagon wheel / progress charts** don't exist in the Expo app yet (shot zones are a text list in `CorrectionPanel.tsx:238-249`). When Mei rebuilds them, apply the checklist "Charts" rule from the start.

## Decisions for the owners' board (Maya)
1. **Light mode and outdoor contrast.** Bring back system light/dark (S1) and add an outdoor high-contrast scorer theme? Both need the light-token fixes above.
2. **Calibration with a screen reader (M11).** Confirm the DESIGN.md position: sighted help or Skip, never a guessed point.
