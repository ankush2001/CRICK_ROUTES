# Ideas board

> **Current context — 2026-10-12:** Dated idea decisions and cycle status below are historical. Current implementation and required migration gaps are in [parity](migration/parity.md); optional future proposals are in [future.md](../future.md). An old “planned” or “in progress” label is not current source status.

Run by **Jai** (Design Studio) each cycle; see [COMPANY.md](COMPANY.md). Every team adds up to 3 ideas.
**Kabir** scores them against [MARKET.md](MARKET.md), and the owners' board decides in [DECISIONS.md](DECISIONS.md).

Impact and effort are 1–5 (effort 5 = several weeks). **Priority = Impact × (6 − Effort)**, the same formula as MARKET.md §6, so 25 is best.
Persona codes (P1–P6) and complaint codes (C1–C11) come from [MARKET.md](MARKET.md).

| # | Idea | Team | Persona | Problem it solves | Impact (1–5) | Effort (1–5) | Priority | Unique? | Status |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Ground-truth evaluation set + "How accurate is this?" card | Vision Lab (Ravi, Nia) | P2, P4 | Nobody trusts AI numbers (C10) | 4 | 3 | 12 | **Yes**: no rival shows its own measured accuracy in the app | 🚀 shipped (m27, PR #37) |
| 2 | Consent-to-contribute flow + dataset licence register | Vision Lab (Nia) | P1, P3 | We need training data we have the rights to; parents worry about video (C11) | 3 | 2 | 12 | Part | ✅ approved · Cycle 2 · founder yes before collecting |
| 3 | Shot classifier from pose sequences | Vision Lab (Kenji) | P1, P2, P4 | "What shot was I playing when it went wrong?" | 4 | 4 | 8 | Part | 🔁 needs changes: wait for #1 and #2 |
| 4 | Edit any past ball, with a visible change log | Match Squad (Omar) | P5, P1 | Mistakes can't be fixed once play moves on (C4) | 5 | 2 | 20 | Part (Stumps edits scorecards) | 🚀 shipped (m18, PR #15) |
| 5 | Never lose a match: crash-safe journal, auto backup, PDF/CSV export | Match Squad (Omar, Priya) | P5 | Lost matches, blank overs, crashes (C3, C5, C7) | 5 | 2 | 20 | Part | 🚀 shipped (m20, PR #17) |
| 6 | Box cricket and house-rule formats | Match Squad (Omar) | P1, P5 | Turf and office cricket can't be scored properly | 4 | 2 | 16 | Part (Gully Crix) | 🚀 shipped (m25, PR #32) |
| 7 | No-install web link for live following | Platform (Zara, Leo) | P6, P3 | Fans must install, log in, refresh (C6) | 5 | 3 | 15 | Part | 🚀 built (m21, PR #19); off until the founder's Firebase setup |
| 8 | Live Activity for followers, updated by push | Platform (Zara) | P6 | Score on the lock screen | 3 | 3 | 9 | No (CricHeroes has it) | ❌ rejected for now (needs paid Apple account) |
| 9 | Consent and junior-safe mode | Platform (Zara) with Maya | P3, P4 | Players added without consent; child video safety (C8, C11, DPDP, ECB) | 4 | 3 | 12 | **Yes** (unmet need 3) | ✅ approved with change: local part first · Cycle 2 |
| 10 | Confidence badge on every measured number | Design Studio (Mei) | P2, P4 | Bare numbers look more precise than they are (C10) | 3 | 1 | 15 | **Yes** (gap G2) | 🚀 shipped (m17, PR #13) |
| 11 | Outdoor scoring mode: big buttons, high contrast, one hand | Design Studio (Mei) | P5 | Scoring in sun, with a ball in the other hand | 3 | 2 | 12 | Part | ✅ approved · low priority · Cycle 2+ |
| 12 | Small-gaps sweep (NEXT.md §4 list) | Design Studio (Ivy) | P1–P4 | Cramped Review Deck at big text, VoiceOver, dense QR, etc. | 2 | 2 | 8 | No (hygiene) | ✅ approved · Cycle 2 |
| 13 | No-ads promise and free personal stats forever | Growth (Kabir, Lena) | P1, P2, P3 | Ads and paywalled own stats (C1), the top complaint | 5 | 1 | 25 | Part (Gully Crix says "no ads") | 🚀 shipped (in-app promise, PR #27); store copy not published |
| 14 | Share cards (scorecard, innings, best knock) | Growth (Kabir) → Priya | P1, P6 | Sharing a good innings to WhatsApp; growth loop | 4 | 1 | 20 | No | 🚀 shipped (m21, PR #20) |
| 15 | Public player pages for search engines | Growth (Kabir) | P1, P6 | Discovery and installs | 3 | 3 | 9 | No | ❌ rejected (Maya veto: privacy) |
| 16 | Scoring replay fuzz tests (random event sequences) | Quality (Quinn) | P5 | Edits must never corrupt a match | — | — | — | — | ➡️ merged into #4 |
| 17 | Kill-mid-over relaunch UI test | Quality (Quinn) | P5 | Proves "never lose a match" | — | — | — | — | ➡️ merged into #5 |
| 18 | Pose accuracy check in CI on real clips | Quality (Quinn) | P2 | Catch accuracy drops automatically | 3 | 3 | 9 | No | ❌ rejected (Maya veto + Dev); local `make eval` goes into #1 instead |
| 19 | "Why I got out": dismissal evidence linking match wickets to net clips | Jai (bold) | P1, P2, P4 | "Show me *why* I got out" (job #1 for batters) | 5 | 2 | 20 | **Yes** (gap G1, nobody does it) | 🚀 shipped (m23, PR #24) |
| 20 | Match-to-nets plan: next net session built from real match facts | Jai (bold) | P1, P3, P4 | Turning a match into one thing to fix | 4 | 3 | 12 | **Yes** | ✅ approved with change · not built yet; stage 1 proposed in Cycle 3 item 4 (with #25) |
| 21 | Own-clip highlight reel synced to scored balls, on device, free | Jai (bold) | P1, P6 | Highlights are paid and need a stream (C2) | 4 | 4 | 8 | **Yes** | 🔁 needs changes: later, after pose and #19 |
| 22 | Session goals ("10 balls on a good length"), counting measured balls only | Jai (Cycle 3) | P1, P3, P4, P7 | Nets are aimless; nothing says if the session did its job | 4 | 2 | 16 | Part (yes with #25) | 💡 proposed · Cycle 3 item 4 |
| 23 | Bowling on the player profile: per-bowler length and speed from net sessions | Jai (Cycle 3) | P7, P3, P4 | A bowler's net numbers go nowhere | 4 | 2 | 16 | **Yes** (joins nets to match bowling) | 💡 proposed · Cycle 3 item 3 (after seam S2) |
| 24 | Speed gun mode for bowlers (live) | Jai (Cycle 3) | P7, P1, P3 | "How fast was that?" after each ball | 4 | 2 | 16 | Part (rivals meter it) | 💡 proposed · Cycle 3 item 5 (needs live speed) |
| 25 | Two-ended net plan: the batter's dismissals set the bowler's goal (extends #20) | Jai (Cycle 3) | P1, P4, P7 | Match facts and practice never meet | 4 | 2 | 16 | **Yes** | 💡 proposed · stage 1 in Cycle 3 item 4 |
| 26 | "Practise this": drills from every weakness (Home, Me, Dismissals) | Jai (Cycle 3) | P1, P3 | Drills open only on the result screen | 3 | 1 | 15 | No | 💡 proposed · Cycle 3 item 4 |
| 27 | Net-session share card with the fastest ball (range and Beta on the image) | Jai (Cycle 3) | P7, P1, P6 | Bowlers screenshot speeds without context | 3 | 1 | 15 | No | 💡 proposed · Cycle 3 item 6 |
| 28 | Bowling-machine consistency check (our spread at one machine setting) | Jai (Cycle 3) | P1, P2 | Users can't tell how repeatable our speeds are | 3 | 1 | 15 | **Yes** | 💡 proposed · next if there's room |
| 29 | Voice call-outs after each ball ("About one-eighteen") | Jai (Cycle 3) | P7, P3 | The bowler can't see the phone | 3 | 2 | 12 | Part | 💡 proposed · Cycle 3 item 5 (needs live speed) |
| 30 | Nets display on a second phone or iPad, local network, no internet | Jai (Cycle 3) | P4, P7, P3 | The recording phone is out of sight | 4 | 3 | 12 | **Yes** | 💡 proposed · later (live speed, Camera Link pairing) |
| 31 | Coach view comparing two sessions | Jai (Cycle 3) | P4, P3 | "Before and after" for one player | 3 | 2 | 12 | Part | 💡 proposed · next if there's room |
| 32 | Progress report for parents (weekly or monthly, made on the phone) | Jai (Cycle 3) | P3, P4 | Parents can't see progress (backlog #10) | 4 | 3 | 12 | Part | 💡 proposed · after #9 |
| 33 | Speed on scored match balls when the match is filmed | Jai (Cycle 3) | P1, P7, P5 | Match speeds are what bowlers want | 4 | 4 | 8 | **Yes** | 💡 proposed · later (needs timestamps on scored balls) |
| 34 | Live Activity with the last ball's speed at the nets | Jai (Cycle 3) | P7 | Speed at a glance | 1 | 2 | 4 | No | ❌ not now: works without push, but nobody can see it (INTEGRATION.md §3) |
| 35 | Apple Watch glance with the last ball's speed | Jai (Cycle 3) | P7 | Speed on the wrist | 2 | 4 | 4 | Part | 🔁 parked: after #24 and #29 show use |
| 36 | Fearless fixes, one tap away: score header → ball list → edit; post-match striker/bowler/dismissal edits; "apply to rest of innings / this ball" (teardown T1) | Growth (Kabir) → Theo, Omar | P5, P1 | Fixing a ball after play moves on or after the match is hard (C4) | 5 | 2 | 20 | Part (PCS and NV Play auto-correct; CricHeroes lacks post-match ball edits) | 💡 proposed · UI cycle 2 teardown |
| 37 | Dismissal map → "Why I got out": catch positions on the wagon wheel open the linked net clips and "Practise this" (T2) | Growth (Kabir) → Theo, Priya | P1, P2, P4 | Batters want to know *why* they got out; match and nets never meet (G1) | 5 | 2 | 20 | **Yes** | 💡 proposed · after the wagon wheel merges |
| 38 | End-of-over check card: balls, runs, bowler, one-tap fix, next-bowler picker with the overs limit (T3) | Growth (Kabir) → Theo | P5 | End-of-over freezes, blank overs and hidden details (C3) | 4 | 1 | 20 | Part (NV Play has checks) | 💡 proposed · UI cycle 2 teardown |
| 39 | Score now, name players later: placeholder players, rename or link to the roster afterwards, no account (T4) | Growth (Kabir) → Mei, Omar | P1, P5 | Rivals gate scoring behind governing-body, organiser or phone sign-in | 4 | 2 | 16 | Part | 💡 proposed · with Mei's first-run flow |
| 40 | Nets shot plot: optional one-tap direction per nets delivery → a nets wagon wheel by measured length (T5) | Growth (Kabir) → Mei | P1, P3, P4 | Nets sessions show length but not where the ball was hit | 4 | 2 | 16 | **Yes** without hardware (PitchVision needs its kit) | 💡 proposed · reuses Theo's `FieldMap` |
| 41 | Footwork by length from nets pose, with confidence and sample size (T6) | Growth (Kabir) → Ravi, Mei | P1, P2, P4 | "Am I going forward to full balls?" | 4 | 2 | 16 | Part (FullTrack Shot Data, limited release) | 💡 proposed · needs enough measured footwork |
| 42 | Manhattan, worm and partnerships on the scorecard and the live "Recent overs" chip (T7) | Growth (Kabir) → Theo or Priya | P5, P6, P1 | Table stakes in CricHeroes, CricClubs and Play-Cricket Live; missing in the Expo app | 3 | 2 | 12 | No | 💡 proposed · design already in UI_DIRECTION §2.7 |
| 43 | Scorecard-only result entry for career stats (T8) | Growth (Kabir) → Omar | P1, P2 | Matches not scored ball by ball are lost from careers | 3 | 3 | 9 | No (NV Play has it) | 💡 proposed · contract change, Dev decides |
| 44 | Optional swipe shortcuts on the keypad, behind visible keys (T9) | Growth (Kabir) → Theo | P5 | Scoring speed | 2 | 2 | 8 | No (CricTap advertises swipes) | 💡 proposed · usability-panel test first |
| 45 | Share a boundary clip from your own nets video (T10) | Growth (Kabir) → Priya | P1, P6 | Highlights are paid elsewhere (C2) | 3 | 3 | 9 | Part | 💡 proposed · later |
| 46 | Scorer's own Live Activity, local updates only (T11) | Growth (Kabir) → Theo | P6, P5 | Score on the lock screen | 2 | 4 | 4 | No | 💡 proposed · later (followers still need push) |
| 47 | Small-ground flag for leaderboards (T12) | Growth (Kabir) → Priya | P1 | Short boundaries inflate leaderboards | 2 | 2 | 8 | Part | 💡 proposed · later |

Status: 💡 proposed · ✅ approved · 🔁 needs changes · ❌ rejected · ➡️ merged · 🚀 shipped

P7 (a club or academy pace bowler) is a **proposed** persona, not yet in MARKET.md: see [INTEGRATION.md](INTEGRATION.md) §3.

---

## Cycle 4 input (2026-10-13): competitor teardown (proposed)

From **Kabir's** [competitor teardown](COMPETITOR_TEARDOWN.md) for UI cycle 2 (taps per ball, shot entry, undo, charts, onboarding, live features and review complaints across CricHeroes, Play-Cricket Scorer / PCS Pro, NV Play, CricClubs, CricTap, Cricbuzz, ESPNcricinfo, FullTrack AI, CricVision and CrickCoach AI). Ideas #36–#47 above are its T1–T12, scored with the same formula. Nothing is approved; the owners' board votes in [DECISIONS.md](DECISIONS.md).

**Top 5 to build next:** #36 fearless fixes (20, quick win) · #37 dismissal map → "Why I got out" (20, next cycle) · #38 end-of-over check (20, quick win) · #39 score now, name players later (16, quick win) · #40 nets shot plot (16, next cycle). #42 (Manhattan/worm/partnerships) is the best follow-up.

**Lessons for the wagon wheel in build** (Theo, no new scope): no Done button, automatic left-hander mirroring, no sheet on dot balls, boundary as "beyond the rope", placement editable afterwards. See teardown §3.

---

## Cycle 3 (2026-10-06): integration and improvisation (proposed)

Run by **Jai** after the founder asked us to "improvise the features we are doing and integrate
correctly". The full audit (17 seams, S1–S17), the ranked ideas (#22–#35) with Maya's honesty
checks, and the dependencies on Ravi's live speed PR are in **[INTEGRATION.md](INTEGRATION.md)**.
Scores are drafts in Kabir's method; owners' votes and the founder's yes are pending in
[DECISIONS.md](DECISIONS.md).

*Cycle 2 ran without a brainstorm.* It shipped #1 (accuracy card) and #6 (box cricket), plus
founder-led work: ball tracking, length, ball speed (beta) and Camera Link (on its own branch).

**What the audit found:** length and speed stop at the result screen; bowlers in a net session
aren't roster players, so no bowler owns their speeds; the profile joins video and matches for
batting only; and the Beta labels and names differ from screen to screen.

**Proposed plan.** At most 6 items and 2 agents at once. Lane A: Ravi's live speed, then item 5.
Lane B: items 1 → 2 → 3 → 4 → 6.

| Order | Item | Includes | Owner | Effort | Needs live speed? |
|---|---|---|---|---|---|
| 1 | One honest summary everywhere | Seams S1 (Home card), S6 (fixes open the guide), S7 (one `CRBetaChip`), S8 (one behind-the-bowler goal, one name per thing) | Mei (Ivy reviews) | 2 | No |
| 2 | Who's bowling, and with what ball | S2 (bowlers as roster players, per-ball tagging, edit batter or bowler after analysis), S10 (leather or tennis), contract 1.4 | Theo (Dev: contract; Ravi: engine review) | 2–3 | Camera-screen chips after Ravi's PR |
| 3 | Bowling on the profile; length and speed in Me | #23, S3, S12 | Priya | 2 | No |
| 4 | Session goals and "Practise this" | #22, #26, S9, stage 1 of #25 | Mei | 2 | Live counter after |
| 5 | Speed gun mode with voice call-outs | #24, #29 | Theo with Ravi | 2–3 | **Yes** |
| 6 | "Why I got out" from the scorecard; net-session share card | S5, #27 | Priya | 2 | No |

- **Housekeeping (integrator):** CHANGELOG m21–m28, HANDOFF and TEAM.md (seam S13).
- **Next if there's room:** #28, #31, then #30 and #32.
- **Not now:** #34 (Live Activity at the nets), #35 (Watch), #33 (needs timestamps on scored balls).

### Needs the founder's yes (Cycle 3)
1. The Cycle 3 plan above.
2. Contract 1.4 (additive): bowlers linked to roster players, and the ball type.
3. Maya's honest-speed rules for every new surface (INTEGRATION.md §3): no leaderboards of
   unvalidated speeds; range and Beta everywhere, including share images and voice.
4. Record live per-ball speed as a change to D7 ("after recording, not live").
5. Camera Link: merge its free parts to `main` now, or keep everything on the branch.
6. A bowler persona (P7) in MARKET.md and two bowlers in the user interviews.

---

## Cycle 1 (2026-09-30)

Run by **Jai**. Rules every idea had to respect: honest analytics (confidence and sample size, "not measurable" instead of guesses), no invented numbers, and training only on data we have the rights to (no scraping). Already planned and not re-voted: **pose engine phase 1** (Ravi, stream N) and **Firebase** (Zara and Leo, stream M, blocked on the founder's `GoogleService-Info.plist`).

### Round 1: Brainstorm

**Ravi (Vision Lab): video, AI and data.** *The main product, so the most depth.*
- **#1 Ground-truth evaluation set + "How accurate is this?" card**
  - Problem: the moment phase 1 ships real numbers, users will ask "is that right?" FullTrack is criticised for exactly this (C10).
  - Persona: Tom (P2), Coach Rahul (P4).
  - Idea: Nia labels 20–50 of the founder's own net clips in a small labelling view built on the Review Deck (delivery start, front/back foot, head moved or not). A local `make eval` script runs the pose engine over them and writes per-metric accuracy to `docs/ML.md`. In the app, each metric gets a "How accurate is this?" sheet: "Front-foot detection agreed with a human on 41 of 45 labelled deliveries." Metrics below the bar stay "not measurable".
  - Unique: no competitor shows its measured accuracy inside the app.
  - Effort: 3. Clips stay outside git.
- **#2 Consent-to-contribute flow + dataset licence register**
  - Problem: models need more than one person's clips, and the guardrails (NEXT.md "Data guardrails") allow only own, opted-in, licensed or synthetic data.
  - Persona: Arjun (P1) as a contributor; Priya (P3) as a parent who must be asked.
  - Idea: an opt-in screen ("Help train Crick Routes"), off by default, that is easy to withdraw from. Under-18s are excluded unless a parent consents. Every public dataset is logged in `docs/ML.md` with its licence and whether it allows ML training and commercial use. No uploads until Firebase Storage exists and the founder says yes.
  - Unique: part. Being open about data sources is rare in this category.
  - Effort: 2.
- **#3 Shot classifier from pose sequences**
  - Problem: a pitch map is far off (it needs ball tracking), but "which shot was it?" can come from pose alone.
  - Persona: P1, P2, P4.
  - Idea: Kenji trains a Create ML Action Classifier on labelled pose sequences (drive, pull or hook, cut, defend, leave). It shows the shot with a confidence and says "not sure" below a threshold.
  - Unique: part. Rivals classify from ball flight, not the batter's body.
  - Effort: 4. Blocked on labelled data from #1 and #2.
- *Parked, not proposed:* Sam's AI coach (Claude through a Cloud Function) needs Firebase Functions, probably the Blaze plan, and real metrics first. It comes back in Cycle 3.

**Omar (Match Squad): scoring, teams, stats.**
- **#4 Edit any past ball** (backlog #2). Scorers can fix the wrong bowler for overs 6–8, change a dismissal, or swap a player after the match. Each edit is a correction event in the log, so nothing is rewritten, and the change log is visible. P5, P1; C4. Effort 2.
- **#5 Never lose a match** (backlog #3). A crash-safe journal writes after every ball, automatic local backups run, and the scorecard exports to PDF and CSV. P5; C3, C5, C7. Effort 2.
- **#6 Box cricket and house rules** (backlog #6). Last man standing, custom balls per over, overs per bowler, and runs for hitting walls or the roof. House-rule stats are kept apart from standard career stats. P1, P5 (India). Effort 2.

**Zara (Platform): sync, live following, sign-in.**
- **#7 No-install web link for live following** (backlog #7). A read-only page on Firebase Hosting that updates live from Firestore, with no login. P6, P3; C6. Effort 3, as part of stream M.
- **#8 Live Activity for followers**, updated by push (backlog #12). P6. Effort 3.
- **#9 Consent and junior-safe mode** (backlog #5). Players accept before they're added to a team or claim their profile. Under-18 profiles need a parent's consent. Video is private by default, and a "delete my data" button works. P3, P4; C8, C11; DPDP, ECB. Effort 3.

**Mei (Design Studio): UI and ease of use.**
- **#10 Confidence badge everywhere** (backlog #8). One `ConfidenceBadge` component in `CRDesign` shows the level and sample size ("medium · 18 balls"). No measured number is shown without one. P2, P4; C10. Effort 1.
- **#11 Outdoor scoring mode**: large tap targets, high contrast for sunlight, and a one-handed layout on the scoring pad. P5. Effort 2.
- **#12 Small-gaps sweep** (Ivy): the Review Deck at the largest text size, changing the batter after an analysis, VoiceOver with sound on, the dense team QR, the metrics config loaded twice, and chart x-axes using true dates. One PR per gap. Effort 2.

**Kabir (Growth): market and marketing.**
- **#13 No-ads promise** (backlog #1). An in-app "Our promise" screen: no ads, and your own stats are free forever. Lena drafts matching App Store copy, which is not published yet. P1, P2, P3; C1. Effort 1.
- **#14 Share cards** (backlog #4). Scorecard, innings and "best knock" images sized for WhatsApp and Instagram, built by Priya. P1, P6. Effort 1.
- **#15 Public player pages for search engines**: indexable web pages of player stats to drive installs. P1, P6. Effort 3.
- *Note:* the 8–10 user interviews recommended in MARKET.md are research, not a build item. They're listed under founder decisions below.

**Quinn (Quality): tests and reliability.**
- **#16 Scoring replay fuzz tests**: random event sequences with undo and edits, checking that a replay always equals the live state. Goes with #4.
- **#17 Kill-mid-over relaunch UI test**: force-quit during an over, relaunch, and check the match is intact. Goes with #5.
- **#18 Pose accuracy check in CI**: run the engine on real labelled clips on every PR and fail if accuracy drops.

**Jai (bold, "no other cricket app does this").** *All three join technique video to match stats.*
- **#19 "Why I got out": dismissal evidence**
  - Problem: batters' number-one job is "show me *why* I got out" (MARKET §2). Nobody links match wickets to net video (gap G1).
  - Persona: Arjun (P1), Tom (P2), Coach Rahul (P4).
  - Idea: every wicket scored in a match gets a "Link net clips" action. The player profile gains a **Dismissals** section listing each dismissal (type, bowler, shot region from the existing shot map) next to the net clips the player linked to it. Stage 1 is manual links and counts only, and makes no automated claims about cause.
  - Unique: yes. It's the first step of the technique ↔ match insight (backlog #15), shipped staged as MARKET.md advises.
  - Effort: 2. It builds on the m12 video–player link and the m15 shot map.
- **#20 Match-to-nets plan**
  - Problem: after a match, nothing tells a player what to practise.
  - Persona: P1, P3 (parent sees the plan), P4.
  - Idea: from real match facts, such as "caught behind in 2 of your last 3 innings", suggest a net focus. It picks existing drills and a capture checklist, then puts the next net session's measured metrics next to that focus. Every sentence is built from counts we hold. It never says "always" and never predicts.
  - Unique: yes.
  - Effort: 3, after #19.
- **#21 Own-clip highlight reel**
  - Problem: CricHeroes charges for highlights and needs a live stream (C2).
  - Persona: P1, P6.
  - Idea: a phone films the match while another scores. Scored balls carry timestamps, so the app cuts the player's boundaries and wickets from their own video on the device, free and private by default.
  - Unique: yes (on device, no stream, no fee).
  - Effort: 4. Needs clip-to-ball time sync.

### Round 2: Score (Kabir)

| # | I | E | P | Kabir's reason (tied to MARKET.md) |
|---|---|---|---|---|
| 13 | 5 | 1 | **25** | C1 is the loudest category complaint; backlog #1. |
| 4 | 5 | 2 | **20** | C4 is raised against three rivals; the event log makes it cheap (G4). |
| 5 | 5 | 2 | **20** | C3, C5 and C7 are the loudest scoring complaints. #17 merged here. |
| 14 | 4 | 1 | **20** | Sharing drives the P6 growth loop; Stumps already does image cards. |
| 19 | 5 | 2 | **20** | Gap G1, the only gap nobody fills; this staged version is cheap. |
| 6 | 4 | 2 | 16 | Urban box cricket is growing (Tribune); no house rules in the engine today. |
| 7 | 5 | 3 | 15 | C6: fans hate stalls and logins; stream M already planned. |
| 10 | 3 | 1 | 15 | C10 plus the FullTrack speed study; makes G2 visible. |
| 1 | 4 | 3 | 12 | Accuracy doubts (C10); needed before any real claim. |
| 2 | 3 | 2 | 12 | Guardrails in NEXT.md "Data guardrails"; parents' privacy (C11). |
| 9 | 4 | 3 | 12 | Unmet need 3; C8, C11; DPDP phases in about mid-2027. |
| 11 | 3 | 2 | 12 | C5 hints at ground conditions, but no direct complaint; ask in interviews. |
| 20 | 4 | 3 | 12 | Batter job #3, "one thing to fix and a drill". |
| 8 | 3 | 3 | 9 | Table stakes (CricHeroes since 2023); effort rises to 3 because it needs push. |
| 15 | 3 | 3 | 9 | Might help installs, but C8 and C11 show users hate stats appearing without consent. |
| 18 | 3 | 3 | 9 | Useful, but CI minutes are scarce (about 200 a month). |
| 3 | 4 | 4 | 8 | Strategic, but blocked on data. |
| 12 | 2 | 2 | 8 | Hygiene, not market-driven (MARKET §6 note). |
| 21 | 4 | 4 | 8 | Backlog #18; C2. |

**Merged duplicates:** #16 goes into #4 as its test gate, and #17 goes into #5 as its test gate. #13 absorbs the promise text for backlog #1. The export part of #5 goes to Priya alongside #14, since both touch `Scorecard*`.

### Round 3: Decide (owners' board)

Full votes are in [DECISIONS.md](DECISIONS.md). In short:
- **Approved (14):** #1, #2, #4, #5, #6, #7, #9 (split), #10, #11, #12, #13, #14, #19, #20 (with conditions).
- **Needs changes (2):** #3 (no data yet), #21 (too early).
- **Rejected (3):** #8 (push needs a paid Apple account), #15 (Maya veto: publishes players' and juniors' stats without consent), #18 (Maya veto: real people's video in git; Dev: CI minutes).

### Cycle 1 plan

At most **2 agents at once**, and one simulator shared through the lock in [SOCIAL.md](SOCIAL.md).

- **Lane A (already planned):** Quinn finishes stream K (app tests), then **Ravi** runs pose engine phase 1 (stream N) for the rest of the cycle.
- **Lane B (Cycle 1 items, one after another):**

| Order | Item | Builder | Effort | Why this order |
|---|---|---|---|---|
| 1 | #10 Confidence badge | **Mei** | 1 | Lands before the pose engine, so the first real numbers ship with confidence. |
| 2 | #4 Edit any past ball (+ #16 fuzz tests) | **Omar** (Quinn reviews the tests) | 2 | The biggest trust win; the engine is built for it. |
| 3 | #5 Never lose a match: journal and backup (+ #17 relaunch test) | **Omar** | 2 | Same code area as #4, so it follows while context is fresh. |
| 4 | #14 Share cards + #5's PDF/CSV export | **Priya** | 1–2 | Both live in `Scorecard*`; it uses the reliable data from 2 and 3. |
| 5 | #19 "Why I got out" (stage 1) | **Theo** | 2 | Our unique hook. It works with the simulated engine now and gets real metrics when Ravi's engine lands. |
| 6 | #13 No-ads promise screen + store copy draft | **Mei** (screen), **Lena** (copy) | 1 | Runs as soon as the founder says yes; nothing is published until then. |

- **When the founder adds `GoogleService-Info.plist`:** Zara, then Leo, take lane B at the next free slot (stream M, including #7). The remaining lane B items move after them or into Cycle 2.
- **Cycle 2 candidates:** #1, #2 (with pose phase 2), #6, #9 (local part), #12, #20, #11.

### Needs the founder's yes
1. **#13 no-ads promise:** this is a pricing and product rule we can't take back later. The store copy is also published text.
2. **Firebase:** add `GoogleService-Info.plist` to unblock stream M. The **Blaze (pay-as-you-go) plan** will be needed for phone SMS sign-in and Cloud Functions (the AI coach).
3. **#7 public live-follow link:** this publishes match data on the web. Proposed defaults: the link is unlisted and expires, and juniors are shown by initials only.
4. **#1 evaluation set:** may we use your own net clips? They'd be labelled and kept outside git.
5. **#2 contribute-to-train:** collecting other users' video is real user data, so it needs a privacy policy and your yes before any upload.
6. **Paid Apple Developer account (US$99 a year):** needed for push-driven Live Activity (#8, rejected for now) and for TestFlight.
7. **User interviews (8–10) and an in-app survey** (MARKET.md "next research step"): this is contact with real users. Kabir can write the interview guide if you'll recruit people.
