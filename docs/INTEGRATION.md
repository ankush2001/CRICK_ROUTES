# Integration review: seams, improvisations, Cycle 3 proposal

> **Current context — 2026-10-12:** This dated review records the original native app and proposed cycles. Camera Link, speed-gun and Android histories are now preserved on main, with shared Expo implementations. Use [parity](migration/parity.md) for current feature acceptance; this report does not establish complete migration or device validation.

Run by **Jai** (Design Studio), using Kabir's scoring method ([MARKET.md](MARKET.md) §6) and the
owners' published rules (Aria: scope and order; Dev: architecture and contract; Maya: honesty,
privacy, juniors). **Owners' votes and Kabir's scores are drafts until they review this PR.**
State as of **2026-10-06**, `main` at `08c58a4` (tag `m28-ball-speed`).

**The founder's request (2026-10-06):** "improvise the features we are doing and integrate correctly".

**Method:** I read the docs listed in the brief and checked each seam against the code
(`App/`, `Features/{Home,Me,Teams,Dismissals,Analysis,HowToRecord,NewAnalysis,Matches}`,
`Data/`, `CRScoring`, `CREngines`). Docs only: no app code was changed. Ravi is building live
per-ball speed in parallel (`feature/live-speed`, no commits yet), so §5 lists what depends on it.

---

## 0. Short version

- **Each feature works on its own, but the newest ones stop at the analysis screen.** Length
  and ball speed appear only on the result screen and its ball card. Home, Me, the player
  profile, share cards and "Why I got out" don't show them.
- **Bowlers aren't players.** A net session's bowlers are typed names, not roster players. The
  on-device engine credits a ball to a bowler only when the session has exactly one bowler. So
  speed, which is a bowler's number, can't reach any bowler's profile.
- **The two halves meet in the player profile for batting only** (Technique and Dismissals). For
  bowling, the profile shows scored figures but no video.
- **Labels drift.** "Pitch map", "Length" and "Pitch map (length)" all name one result. There are
  four Beta chip styles, and three of them use volt, which the design system keeps for the ball.
- **The plan:** six Cycle 3 items (§4). The first two (one honest summary everywhere; "Who's
  bowling?") don't depend on Ravi's live speed. The live-speed items come after his PR.

---

## 1. What's shipped, and where it lives

| Feature | Where you find it | On `main`? | Feeds into | Gets data from |
|---|---|---|---|---|
| Scoring (pad, scorecard, shot map) | Matches tab | Yes (m8, m15) | Career stats, Me › Match stats, share cards, export, Dismissals, live follow | Teams roster |
| Edit any ball | Scorecard › ball › Edit | Yes (m18) | "Edited" marks on cards and exports; dismissal links follow edits | The match's event log |
| Box cricket and house rules | Matches › new match presets | Yes (m25) | Stats filter (house-rule stats kept apart) | — |
| Share cards | Scorecard › Export › Share card; profile › Share best knock | Yes (m21) | WhatsApp, Instagram | Scoring only |
| Export (PDF, CSV) | Scorecard › Export | Yes (m20) | Leagues, records | Scoring only |
| "Why I got out" | Player profile › Dismissals | Yes (m23) | — | Scored wickets plus video sessions linked to that batter |
| Video analysis (pose) | Analyse tab › result | Yes (m17; on-device default on a phone, m21) | Home latest card, Me › Batting progress, profile › Technique, Dismissals link picker | "Who's batting?" |
| Length strip (beta) | Result (real results without line) and the ball card | Yes (m26) | **Nothing else** | Calibration taps |
| Ball speed (beta) | Result, under the length strip, and the ball card | Yes (m28) | **Nothing else** | Calibration, 120 fps or more |
| "How accurate is this?" | Badge sheets on the result | Yes (m27) | — | `accuracy.v1.json` |
| How to record | Analyse setup (goal picker, setup card, checklist, live chips); Me › Settings › Help | Yes (m24) | Camera position, calibration step | — |
| Calibration (tap the stumps) | After recording, behind-the-bowler goals only | Yes (m26) | Length, speed | A still from the recorded video |
| Camera Link import | Home import card, Analyse › Import from camera, Me › Settings › Cameras | **No**: `camera-link` branch | Capture rate and lens mode in the result | Photos, Files |
| Keep your videos | Me › Settings › Videos and storage; session export | Yes (m22) | Photos, Files | Sessions |
| Sync and live follow | Cloud sign-in; scoring › More › Share live link; Following | Built (m19, m21), **off** until the founder adds the Firebase file | Web link for fans | Matches only (no video, by design) |
| Welcome and Our promise | First launch; Me › Settings › Help | Yes (m24, PR #27) | — | — |

**How data flows today:**

```
Analyse ─► result ─► skills ─► Home card · Me batting progress · Profile › Technique · Dismissals picker
                 └─► length, speed ─► (stop here: the result screen only)
Matches ─► events ─► scorecard ─► career stats · share cards · export · Dismissals · live follow
Bowlers in a net session ─► typed names ─► (not linked to any player)
```

---

## 2. Part 1: the integration audit

### 2a. Seams (ranked)

Impact and effort are 1–5. **Score = Impact × (6 − Effort)**, the same formula as IDEAS.md (25 is
best). Priority: **P1** = Cycle 3, **P2** = next cycle, **P3** = later.

| # | Seam | What happens today (evidence) | What should happen | Effort | Impact | Score | Priority |
|---|---|---|---|---|---|---|---|
| S1 | **Home ignores length and speed** | The latest-session card always draws `PitchMapView`, so a real length-only session shows an empty pitch. It shows no length and no speed, and the title says "Your batting" even for a bowling session (`HomeScreen.latestCard`) | A compact summary: length median and zone counts, "≈ 104 km/h · 96–112 · Beta" median with n, and the top skill for batting sessions. Each with its badge. A neutral title | 1 | 4 | 20 | P1 |
| S2 | **Bowlers aren't players** | Session bowlers are free-text `Bowler` names, not `PlayerID`s. The on-device engine sets `bowlerId` only when there is exactly one bowler (`OnDeviceAnalysis`, `PoseAnalysis`: `onlyBowler`). Batter and bowler can't be changed after analysis (NEXT.md §4 gap) | "Who's bowling?" picks roster players (as "Who's batting?" does). Balls get a bowler from "took turns", from bowler chips on the camera screen, or from a fix in the Review Deck. Batter and bowler can be edited after analysis | 2 | 4 | 16 | P1 |
| S3 | **The player profile has no bowling video** | The profile has Batting, Bowling (scored), Technique (batting video) and Dismissals. No length or speed from net sessions (`PlayerProfileScreen`) | A "Bowling (video, beta)" section: sessions, length zone counts, speed median and fastest with ranges, all with badges, next to the scored bowling figures. Needs S2 | 2 | 4 | 16 | P1 |
| S4 | **Calibration comes after recording; live speed needs it before** | The tap screen uses a still from the recorded video (DESIGN.md "Calibration") | A "calibrate on the live picture, then don't touch the phone" step before recording (HOW_TO_RECORD.md §7 already says this). Shares the tap maths. **Coordinate with Ravi's PR** | 2 | 4 | 16 | P1 |
| S5 | **"Why I got out" is reachable only from the profile, and linked balls show no facts** | Only `PlayerProfileScreen` hosts `DismissalsSection`. The wicket row in the scorecard or ball-by-ball has no "Link net clips". Linked net balls show a title and date, but no length or speed | "Link net clips" on every wicket row (idea #19 asked for this). Each linked net ball shows its length zone and speed range with badges. Counts only: no cause claims | 2 | 4 | 16 | P1 |
| S6 | **"Next time" fixes are text only** | The length strip and speed card print "Next time: …" (`CalibrationCopy.fix`, `SpeedCopy.fix`). They don't open How to record | Each fix is a link to its guide card (setup, light, 240 fps, calibration) | 1 | 3 | 15 | P1 |
| S7 | **Four Beta labels** | `BetaChip` (speed, volt); a copy pasted inline in `LengthStripView` (volt); Welcome's chip (warning colour, smaller); `OnDeviceBetaTag` "On-device (beta)" (volt); "(beta)" in Settings prose. DESIGN.md: "Nothing else is volt" | One `CRBetaChip` in CRDesign, not volt. One VoiceOver line ("Beta: accuracy not checked yet"). A test that every speed and length view uses it | 1 | 3 | 15 | P1 |
| S8 | **Two goals for one camera; the names change on the way** | The "Pitch map" and "Speed" goals both put the phone behind the bowler, use the same taps, and give both results. The goal says "Pitch map", the result says "Length", Welcome says "Pitch map (length)", and the speed goal "Speed" becomes "Ball speed" | One goal: "Bowling: length and speed (behind the bowler)". One name per thing (§2b) | 1 | 3 | 15 | P1 |
| S9 | **Weaknesses open drills only inside the result** | The drill sheet opens from insights and skills on the result screen. Home's "Training focus", Me's recurring focus and Dismissals have no drill link | "Practise this" on each, opening the drill sheet or a session goal (idea #22) | 1 | 3 | 15 | P2 |
| S10 | **Ball type is never asked** | Speed always adds a leather-vs-tennis term (3.2–4.5 km/h of each range, SPEED.md §13) and assumes leather drag. Box cricket (P1) is mostly tennis ball | "Leather or tennis?" in session setup; contract `input.ballType` (proposed in SPEED.md §9). It removes that term and the drag bias | 2 | 3 | 12 | P1 (rides with S2) |
| S11 | **Share cards are scoring only** | `ScorecardShareCard.Kind` is match, innings or best knock | A net-session card (idea #27) | 1 | 3 | 15 | P2 |
| S12 | **Me progress is batting only** | "Batting progress" uses the 8 skills. Length and speed aren't skills (`MeProgress`) | "Progress" with Batting and Bowling (video) parts. Speed per session shown as ranges; "no clear change" when they overlap | 2 | 3 | 12 | P1 (with S3) |
| S13 | **Docs behind the code** | CHANGELOG stops at m20 (tags go to m28); HANDOFF's "Built so far" stops at m15; TEAM.md shows Cycle 1 #14 "in progress"; DECISIONS.md had no row for "ship speed as beta" (recorded in this PR) | The integrator brings the shared files up to date | 1 | 3 | 15 | P1 (housekeeping) |
| S14 | **Camera Link's free parts aren't on main** | The import card, slow-motion question and lens warning live on `camera-link`. CAMERA_LINK.md §16 says importing, rate fix and lens correction stay free | Founder decision: merge the free parts now, or wait for Pro (§6) | 2 | 3 | 12 | P2 |
| S15 | **Sessions and matches never meet in time** | Scored balls carry no timestamp (`CRScoring.BallEvent`). A session in "Match" mode has no match ID | Additive `recordedAt` on ball events and `matchId` on a session. This is the base for speed on scored balls (#33) and the highlight reel (#21) | 4 | 4 | 8 | P3 |
| S16 | **Two storage stories** | Keep your videos (save to Photos, export) is on main. Camera Link's "Keep only the deliveries" is on a branch | One Videos and storage screen and one per-session menu when Camera Link lands | 1 | 2 | 10 | P3 |
| S17 | **Video numbers stay on one phone** | Sync carries teams and matches only. Video sessions, player links and dismissal links don't sync (private by design) | Later, opt-in: sync the *numbers* (no video) so a profile looks the same on a second phone. Maya to set the rules | 3 | 2 | 6 | P3 |

**Seams that already work (keep them):**
- Edits flow everywhere: share cards and exports mark edited balls, and dismissal links follow
  corrections and say when an edit changed the dismissal.
- Box cricket stats stay apart from career stats through the stats filter.
- "Who's batting?" puts sessions on the profile's Technique section and in the Dismissals picker.
- Share cards use initials for every player (DECISIONS 2026-10-01).
- Deleting an account also removes dismissal links.
- Welcome, Settings and the speed card all describe length and speed as beta, and speed as "not
  checked against a radar gun yet".

### 2b. Naming, icons and Beta labels

| Thing | Names and styles today | Proposal |
|---|---|---|
| Behind-the-bowler result | Goal "Pitch map"; result "Length"; Welcome "Pitch map (length)"; "Pitch map unavailable" | **Length (beta)** for the measurement. Keep "Pitch map" for when line exists |
| Behind-the-bowler goal | Two goals: "Pitch map" and "Speed" | One goal: **"Bowling: length and speed"** |
| Speed | Goal "Speed"; result "Ball speed"; Settings "speed as a likely range" | **Ball speed (beta)** everywhere, always "≈ 104 km/h · 96–112" |
| Beta | Four styles, three in volt | One **`CRBetaChip`**, not volt; the on-device tag becomes "On-device" plus the chip |
| Progress | Me "Batting progress" | "Progress", with Batting and Bowling (video) parts |
| Home title | "Your batting" | Neutral ("Your cricket"), because sessions can be bowling |
| Icons | `speedometer` (speed goal), `scope` (pitch map), `figure.cricket` (batting and the on-device tag) | Reuse `speedometer` for speed and `scope` for length on Home and the profile. Keep `figure.cricket` for batting only |

---

## 3. Part 2: improvisations, ranked

Personas P1–P6 are from [MARKET.md](MARKET.md). **P7 is proposed, not validated:** a club or
academy pace bowler. MARKET.md's personas are batters, scorers, parents, coaches and fans, but
ball speed is a bowler's number. FullTrack and Matcha sell speed (MARKET.md §3), but we have no
interview evidence about bowlers yet. Kabir should add P7 as a hypothesis and include two
bowlers in the planned interviews (§6).

Scores use Kabir's formula; Kabir to confirm. "Join" means it builds on our strength of joining
technique video to match stats.

| Rank | # | Idea | Persona | I | E | Score | Unique? | Join? | Needs live speed? |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 22 | Session goals ("10 balls on a good length") | P1, P3, P4, P7 | 4 | 2 | 16 | Part | Yes, via #25 | No (live counter later) |
| 2 | 23 | Bowling on the player profile: per-bowler length and speed from nets | P7, P3, P4 | 4 | 2 | 16 | **Yes** | **Yes** | No (needs S2) |
| 3 | 24 | Speed gun mode for bowlers | P7, P1, P3 | 4 | 2 | 16 | Part | No | **Yes** |
| 4 | 25 | Two-ended net plan: the batter's dismissals set the bowler's goal | P1, P4, P7 | 4 | 2 | 16 | **Yes** | **Yes** | No (after #22, #20) |
| 5 | 26 | "Practise this": drills from every weakness | P1, P3 | 3 | 1 | 15 | No | Yes (Dismissals) | No |
| 6 | 27 | Net-session share card with the fastest ball (Beta) | P7, P1, P6 | 3 | 1 | 15 | No | No | No |
| 7 | 28 | Bowling-machine consistency check | P1, P2 | 3 | 1 | 15 | **Yes** | No | No |
| 8 | 29 | Voice call-outs after each ball | P7, P3 | 3 | 2 | 12 | Part | No | **Yes** |
| 9 | 30 | Nets display on a second phone or iPad (local, no internet) | P4, P7, P3 | 4 | 3 | 12 | **Yes** | No | **Yes** |
| 10 | 31 | Coach view comparing sessions | P4, P3 | 3 | 2 | 12 | Part | Yes | No |
| 11 | 32 | Progress report for parents (weekly or monthly) | P3, P4 | 4 | 3 | 12 | Part | **Yes** | No (after #9) |
| 12 | 33 | Speed on scored match balls when the match is filmed | P1, P7, P5 | 4 | 4 | 8 | **Yes** | **Yes** | No (needs S15) |
| 13 | 34 | Live Activity with the last ball's speed at the nets | P7 | 1 | 2 | 4 | No | No | **Yes** |
| 14 | 35 | Apple Watch glance | P7 | 2 | 4 | 4 | Part | No | **Yes** |

### The ideas, one by one

Each idea has **Maya's honesty check**: Maya's published rules (DESIGN.md, DECISIONS.md,
NEXT.md "Data guardrails") applied to it. Maya confirms in review.

**#22 Session goals.**
- *Problem:* nets are aimless; nothing says whether the session did what you came for.
- *Idea:* before a session, pick a goal: "10 balls on a good length", "6 balls clocked" or
  "20 balls with head still". The result counts **measured balls only**: "7 of 9 measured balls
  were good length; 3 not measurable." Later, a live counter (after Ravi's PR).
- *Effort 2.* *Unique:* part, but yes when the goal comes from match facts (#25).
- *Maya:* not-measurable balls never count as hits or misses. A length goal says "by beta
  length". No streaks or guilt prompts for juniors. "Goal met" never becomes a badge or a ranking.

**#23 Bowling on the player profile.**
- *Problem:* a bowler's net speeds and lengths go nowhere. The profile shows their match figures
  but not their nets.
- *Idea:* after S2, each net ball belongs to a bowler. The profile gets "Bowling (video, beta)":
  sessions, length zone counts, median and fastest speed with ranges, next to the scored figures.
  One clip credits both players: the batter's technique and each bowler's length and speed.
- *Effort 2 (after S2).* *Unique:* yes. No app in MARKET.md §3 puts a bowler's net speed next to
  their match bowling.
- *Maya:* ranges and badges on every number, n shown, Beta chip. Only the player's own data. No
  team ranking by speed.

**#24 Speed gun mode.**
- *Problem:* bowlers want "how fast was that?" after each ball, not a report at the end.
- *Idea:* a stripped-down camera screen behind the bowler. Calibrate once on the live picture
  (S4), then bowl. The last ball shows big as "≈ 118 km/h · 110–126 · Beta", with a running list
  and the normal result at the end.
- *Effort 2 on top of Ravi's live speed.* *Unique:* part (FullTrack and Matcha measure speed, but
  meter deliveries; ours is unlimited, on the phone, and shows ranges).
- *Maya:* never a bare number, including at a glance. "Not measured" shown as plainly as a speed.
  No "new record" fanfare. "Fastest today" is allowed; "clearly faster" only when the new ball's
  range sits above the old one's. If a live value differs from the final value after recording,
  the final one replaces it and says "updated".

**#25 Two-ended net plan** (extends approved #20).
- *Problem:* the batter's match facts and the bowler's practice never meet.
- *Idea:* from Dismissals ("caught behind in 2 of your last 3 innings"), "Plan a net session"
  sets the batter's focus and suggests the **bowler's** goal ("12 balls on a good length").
  The session's results then sit next to that dismissal.
- *Effort 2 (after #22 and #20).* *Unique:* yes. *Join:* yes, the strongest one.
- *Maya:* the #20 wording rule: counts with sample size, never "always", no cause claims, no
  predictions. Line isn't measured, so no "outside off" goals until it is.

**#26 "Practise this".**
- *Problem:* weaknesses are listed on Home, Me and Dismissals, but drills open only on the result.
- *Idea:* a "Practise this" button on each that opens the drill sheet, or sets a goal (#22).
- *Effort 1.* *Unique:* no (hygiene with impact).
- *Maya:* a drill is a suggestion, never "this will fix it".

**#27 Net-session share card with the fastest ball.**
- *Problem:* bowlers share speeds anyway (screenshots of the result); a proper card is safer.
- *Idea:* a fourth share-card kind: session date, balls bowled, length zone counts, fastest ball
  "≈ 118 km/h (110–126) · Beta", footer "Speed not checked against a radar gun yet".
- *Effort 1.* *Unique:* no.
- *Maya:* the range, the Beta label and the footer are printed **on the image**, because images
  travel without context. Initials only. No comparisons with other players. Juniors' speeds are
  not shareable until junior-safe mode (#9). Shared only when the user taps share.

**#28 Bowling-machine consistency check.**
- *Problem:* users can't tell how repeatable our speeds are.
- *Idea:* setup already asks for a machine's "~speed" (`Bowler.nominalSpeedKph`), but the speed
  card ignores it. For machine sessions, show "Machine set to 110 · our estimates for 12 balls:
  101–109". This shows our **spread** (repeatability), the honest half of accuracy.
- *Effort 1.* *Unique:* yes; no rival shows its own repeatability.
- *Maya:* the dial is a "setting", never "true speed" (machine dials drift). Only for machine
  sessions, never for a person's typed guess.

**#29 Voice call-outs.**
- *Problem:* a bowler walking back can't see a phone 4 m behind the stumps.
- *Idea:* the phone says "About one-eighteen" or "Not measured" after each ball (on-device speech,
  no network). A setting, off by default.
- *Effort 2 (audio while recording needs care).* *Unique:* part (not checked against rivals).
- *Maya:* always "about". Say once at the start that speeds are beta estimates. Never call out
  a record.

**#30 Nets display on a second device.**
- *Problem:* the recording phone is on a tripod; nobody can see it.
- *Idea:* an old iPhone or iPad near the crease shows the last ball's length band and speed range,
  sent over the local network (peer to peer, no internet, no account). It reuses Camera Link's
  second-iPhone pairing work (CAMERA_LINK.md §15, idea 4).
- *Effort 3.* *Unique:* yes.
- *Maya:* numbers only, never video. Explain the local network permission. Beta on the display.

**#31 Coach view comparing sessions.**
- *Problem:* a coach wants "before and after" for one player.
- *Idea:* pick two sessions of one player; side by side: skills, length zones, speed median with
  ranges, n.
- *Effort 2.* *Unique:* part (OnForm compares video; ours compares measured numbers).
- *Maya:* reuse Me's honest change wording. Overlapping ranges mean "no clear change".

**#32 Progress report for parents.**
- *Problem:* Priya (P3) can't tell if Kabir is improving (MARKET.md backlog #10).
- *Idea:* made on the phone, weekly or monthly as the parent chooses: matches, net sessions, one
  measured thing that changed (with confidence), one drill. The parent shares it from the share
  sheet.
- *Effort 3.* *Unique:* part (academy apps sell reports; ours joins nets and matches).
- *Maya:* after junior-safe mode (#9, local part). Nothing is sent automatically. No comparison
  with other children.

**#33 Speed on scored match balls.**
- *Problem:* match speeds are what bowlers really want; nets are practice.
- *Idea:* film a match from behind the bowler while another phone scores. Matching the n-th
  detected delivery to the n-th scored ball, with timestamps as a check, puts "≈ 121 · Beta" on
  that ball in the scorecard.
- *Effort 4.* Needs S15 and the clip-to-ball sync that #21 (highlights) also needs. *Unique:* yes.
- *Maya:* a camera behind one end sees only that end's overs; the rest say "not filmed". No match
  speed leaderboards.

**#34 Live Activity at the nets: don't build now.**
- **Feasibility check:** ActivityKit lets an app start and update a Live Activity **locally,
  without push**, so no push certificate and no server
  ([Apple forum](https://developer.apple.com/forums/thread/715138)). It needs a widget extension;
  free-team signing should cover it, but that's **not verified**: a 30-minute spike on the
  founder's iPhone would confirm it.
- **Why not:** (1) updates come only while our app runs, and recording keeps it in the
  foreground, where its own Live Activity isn't shown. (2) Locking the phone stops the camera.
  (3) The phone is on a tripod 4 m behind the stumps, so nobody sees its lock screen. (4) A second
  phone's Live Activity can't be updated remotely without push (paid account and server), and a
  peer-to-peer link pauses when that app goes to the background.
- **Instead:** #29 (voice) and #30 (second-device display). Revisit the scorer-only version Aria
  suggested for #8.
- *Maya:* no concerns; Beta and the range would apply.

**#35 Apple Watch glance: park.**
- *Idea:* the last ball's speed on the bowler's wrist.
- *Effort 4:* a new watch app target, `WatchConnectivity`, and keeping the app alive between
  balls (a cricket workout session would be the honest way). It needs a test watch. MARKET.md
  rejected Watch scoring for low demand. Revisit after #24 and #29 show bowlers use live speed.
- *Maya:* the same as #24; a tiny screen makes the range easy to drop, so it must not be dropped.

### Maya's honest-speed rules (proposed for every new surface)

1. Never a bare speed: always "≈ value · low–high", plus Beta, until the radar session clears
   the ship bar (SPEED.md §15). This covers images, voice, the watch, Home and the profile.
2. **No leaderboards, rankings or cross-player comparisons of unvalidated speeds**: not in Teams,
   not in share cards, not on a nets display.
3. "Fastest" and "personal best" only within one player's own data. "Clearly faster" only when
   the ranges don't overlap.
4. "Not measurable" is shown as plainly as a number, with its fix.
5. Juniors: no shareable speeds until junior-safe mode (#9) records consent.
6. A live value that the after-recording analysis changes is replaced and marked "updated".

---

## 4. Part 3: Cycle 3 proposal

At most **6 items** and 2 agents at once. **Lane A:** Ravi's live speed (in progress), then item 5.
**Lane B:** items 1 → 2 → 3 → 4 → 6, one at a time.

| Order | Item | Includes | Owner | Effort | Depends on |
|---|---|---|---|---|---|
| 1 | **One honest summary everywhere** | S1 (Home card), S7 (`CRBetaChip`), S8 (one behind-the-bowler goal, names), S6 (fixes open the guide) | **Mei** (Ivy checks VoiceOver and contrast) | 2 | Nothing. Ravi's live screen adopts the chip and format afterwards |
| 2 | **Who's bowling, and with what ball** | S2 (bowlers as roster players, per-ball tagging, edit batter or bowler after analysis), S10 (leather or tennis), contract 1.4 (additive) | **Theo** (Dev approves the contract; Ravi reviews the engine's use of tags and ball type) | 2–3 | Camera-screen bowler chips land after Ravi's PR (same file) |
| 3 | **Bowling on the profile; length and speed in Me** | #23, S3, S12 | **Priya** | 2 | Item 2 |
| 4 | **Session goals and "Practise this"** | #22, #26, S9, and stage 1 of #25 (a goal set from a dismissal) | **Mei** | 2 | Item 1. A live goal counter after Ravi's PR |
| 5 | **Speed gun mode with voice call-outs** | #24, #29 | **Theo** with **Ravi** | 2–3 | **Ravi's live speed PR**, S4, item 2 |
| 6 | **"Why I got out" from the scorecard, and the net-session card** | S5, #27 | **Priya** | 2 | Items 1 and 3 |

- **Housekeeping (integrator, not a cycle item):** S13, bringing CHANGELOG (m21–m28), HANDOFF
  and TEAM.md up to date.
- **Next if there's room:** #28 (machine check, effort 1), #31 (coach compare), #30 (nets display,
  after Camera Link's pairing work), #32 (after #9).
- **Not now:** #34 (Live Activity at the nets), #35 (Watch), #33 (needs S15, a later cycle).
- **Already approved, still waiting:** #2 (consent to contribute), #9 (junior-safe mode, local
  part), #11 (outdoor mode), #12 (small gaps). Item 2 closes one of #12's gaps (changing the
  batter after analysis).

---

## 5. Dependencies on Ravi's live speed PR

What I assume the PR delivers (**Ravi to confirm**): a speed for each ball shortly after it's
bowled, while recording continues, from the same `BallSpeed` fit, with the same range, cap and
Beta rules.

| Depends on it | How |
|---|---|
| Item 5 (#24, #29) | Fully blocked |
| #30, #34, #35 | Blocked (not in Cycle 3) |
| Item 4 (#22) | Counting after the session works now; a live counter comes after |
| Item 2 (S2) | Bowler chips on the camera screen touch `CaptureCoach`, which the live PR probably touches too. Theo does setup and Review Deck first, and the camera chips last |

**Points to agree with Ravi before his PR merges:**
1. **Calibration before recording (S4).** Live speed needs the taps on the live picture first.
   The tap screen is Theo's (Cycle 2 #1), so agree who builds the live version.
2. **One format.** Use `SpeedCopy` ("≈ 112 km/h · 104–120") and the Beta chip. Item 1 then
   moves everyone to `CRBetaChip`.
3. **Live vs final.** If the after-recording analysis changes a live value, the final value
   replaces it and is marked "updated" (Maya's rule 6).
4. **Heat and battery.** A live tracker at 240 fps heats the phone (the reason for D7). The live
   pass must back off and say so, and never stop the recording.
5. **Contract order.** If live speed adds fields, sequence them with item 2's contract 1.4 and the
   `camera-link` 1.3 union (Dev).
6. **D7 says "after recording, not live"** (founder, 2026-10-02). If the founder asked for live
   speed, record that change in DECISIONS.md (§6).

---

## 6. Decisions needed

| # | Decision | Who | Jai's recommendation |
|---|---|---|---|
| 1 | Approve the Cycle 3 plan (§4: 6 items, order, owners) | Board, founder | Approve |
| 2 | Contract 1.4 (additive): `context.bowlers[].playerId` (a roster link) and `input.ballType` (`LEATHER`, `TENNIS`, `OTHER`) | Dev, board | Approve; sequence after the live speed PR |
| 3 | The honest-speed rules in §3, for every new surface (no leaderboards of unvalidated speeds; ranges and Beta everywhere, including images and voice) | Maya (can veto), board | Adopt as written |
| 4 | Live per-ball speed changes D7 ("after recording, not live"): record the founder's yes | Founder | Record it |
| 5 | Live Activity at the nets: not now (possible without push, but nobody can see it). Apple Watch: park | Board | Agree |
| 6 | Camera Link: merge the free parts (import by hand, slow-motion question, lens warning) to `main` now, or keep everything on the branch until Pro | Founder, Dev | Merge the free parts after T1 (the founder's file test), since CAMERA_LINK.md §16 promises them free |
| 7 | Add a bowler persona (P7) to MARKET.md as a hypothesis and include 2 bowlers in the 8–10 interviews (contact with real users still needs the founder's yes from Cycle 1) | Kabir, founder | Yes |
| 8 | The parent report (#32) waits for junior-safe mode (#9, local part) | Board | Agree |

**Shared-file requests (integrator):** CHANGELOG.md (m21–m28 entries), docs/HANDOFF.md ("Built so
far" past m15), docs/TEAM.md (statuses), docs/MARKET.md (P7, with Kabir).
