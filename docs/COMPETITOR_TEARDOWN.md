# Competitor teardown and UI-skills report (UI cycle 2)

Research by **Kabir** (Growth) on **2026-10-13**, for the UI cycle 2 plan
(`docs/plans/2026-10-13-ui-cycle-2.md`). Docs only. It feeds [MARKET.md](MARKET.md) and the
proposed ideas in [IDEAS.md](IDEAS.md).

## Method and limits

- **Public sources only.** I used App Store listings, vendor help centres and release notes,
  vendor product pages, review aggregators and GitHub repository metadata. I made no sign-ups,
  downloaded or installed nothing, and watched or scraped no video.
- **Two help centres blocked direct fetching.** The Play-Cricket help centre
  (`play-cricket.ecb.co.uk/hc`) and the NV Play help centre (`support.nvplay.com`) returned
  HTTP 403. For those pages, I took the content from a search engine's summary of the page on
  2026-10-13 and mark them **(†)**. Treat them as likely but not seen first-hand.
- **App Store dates.** Listings show recent release dates without a year, such as "Sep 15". I
  report them as shown, and I saw them all on 2026-10-13. Ratings are as shown on that day in the
  storefront given (US unless stated).
- **Taps per ball** come from each vendor's own help text, not from using the app. Where a vendor
  doesn't document its flow publicly, I say **not confirmed** and don't guess.
- **Review themes** come from a handful of visible reviews and two aggregators (mwm.ai and
  justuseapp). Neither is a representative sample, and the aggregators' sentiment figures are
  their own automated estimates.
- Reddit and Google Play were not used, the same gap as MARKET.md. The user interviews proposed
  in MARKET.md remain the way to check these findings with real people.

## Summary

1. **Shot placement is a common feature, but it costs taps.** Play-Cricket Scorer opens a wagon
   wheel after every run and needs a tap on the field and then a **Done** tap. PCS Pro and NV Play
   need the field click *before* the runs. Our planned flow takes one tap and closes itself,
   because the ball is recorded first and the next run key skips the sheet. That is already
   better than the leaders' documented flows. Keep it that way.
2. **Left-handers and corrections are where rivals hurt.** A Play-Cricket Scorer reviewer says its
   wheel copes badly with left-handers, and the wheel needs a manual RH/LH toggle when viewing.
   Fixing a wicket after play has moved on, or a wrong striker after the match, is a repeated
   complaint against both Play-Cricket and CricHeroes. Our event log already supports
   corrections, so this is a chance to win by making them easy to find.
3. **Manhattan and worm charts are table stakes.** CricHeroes, CricClubs and Play-Cricket Live all
   list them, but our Expo app doesn't have them yet. UI_DIRECTION.md §2.7 already specifies how
   they should look.
4. **Batting-analysis apps are moving toward match-style charts.** FullTrack AI has added a
   limited-release Shot Data tab (wagon wheel, shot intent, footwork distribution). CricVision
   auto-clips shots and adds coach and parent tools. PitchVision builds wagon wheels from nets
   sessions, but needs its own hardware. Nobody joins a **match** wagon wheel to **nets** video
   for the same player, which is our gap G1 from MARKET.md.
5. **Account gates are the norm.** NV Play and Play-Cricket need a governing-body or club account,
   and CricClubs needs a login from the organiser. CricHeroes uses phone sign-in. Our local-first
   app can let someone score a first match with no account at all.

---

## 1. Cross-app comparison

**Bold** = a documented strength worth copying or beating. "n/c" = not confirmed from public
text.

| App | Taps for a scoring shot with placement | How direction is entered | Undo / fix | Charts | Onboarding gate | Live / social |
|---|---|---|---|---|---|---|
| **Play-Cricket Scorer** (ECB, phone/tablet) | Run key, then field tap, then **Done** (3) (†) | The wheel opens after each run; tap where the ball went; RH/LH toggle when viewing (†) | Undo the last ball; pencil-edit any ball or over, insert a missing ball, then choose whether to carry the change forward (†) | Batter wagon wheel under Graphs (†); fans see Manhattans and worms in Play-Cricket Live | Play-Cricket club setup (†) | Play-Cricket Live app: scores, Manhattan, worm, ball by ball, streams |
| **PCS Pro** (ECB, Windows) | Click the field first, then the runs (2+); one-click mode cuts clicks for extras (†) | Click on a rotatable wheel; off and leg flip for left-handers; ends can be locked (†) | Undo the previous ball only; Edit for earlier balls, with **auto-correct** for the rest of the innings (†) | Worms, Manhattans and run rate under Statistics › Graphs (†) | Laptop software | Feeds Play-Cricket Live |
| **NV Play** (Windows + mobile) | Desktop: click the wheel, then enter runs (†). Mobile: the wheel no longer opens on dot balls (v2.0.0) | Click the green circle; beyond the rope for boundaries; rotate to match the scorebox (†) | **Edits auto-correct later balls**; second-scorer cross-check; end-of-over checks | Wagon wheel and pitch map (x,y) in analysis tiers; wagon-wheel cards on stream overlays (†) | NV Play account through the governing body | Online Match Centre; stream overlays |
| **CricHeroes** | n/c | n/c (wagon wheel is an advertised chart) | Undo, plus a "live match edit" mode (third-party course listing); post-match ball edits requested by a reviewer | **Wagon wheel, Manhattan, worm, run rate, MVP**; CricInsights (Pro) | Phone sign-in (third-party write-up) | Live follow, phone streaming, AI highlights (paid), Live Activity under 30 overs, GIF/video highlight sharing, Siri |
| **CricClubs** | n/c | n/c | n/c | Wagon wheel, Manhattan, worm, run rate (listing) | Login from the league organiser (third-party copy of its FAQ) | League pages, streaming, community |
| **CricTap Scorer** (new, May 2026) | n/c | Wagon wheel advertised; **swipe actions** for fast scoring; drag-to-zone for indoor nets | n/c | Wagon wheel | n/c | iCloud sync |
| **Cricbuzz / ESPNcricinfo** (fan apps) | n/a | n/a | n/a | Cricbuzz: Ball Map, TV-style partnership graphics, win probability. Cricinfo: Smart Stats (pressure-weighted runs) | n/a | Reviewers ask Cricinfo for Live Activity and a text-size setting |
| **FullTrack AI** | n/a | Detected from video | n/a | Pitch map; Shot Data tab (wagon wheel, shot intent, loft, footwork; limited release) | Sign-up; phone on a tripod | Cloud sharing, team privacy controls |
| **CricVision** | n/a | Detected from video | n/a | Shot feedback, multi-clip comparison | **Role-based onboarding, guest mode** | QR coach link, parent dashboard, PDF reports, reels |
| **Crick Routes (planned, Theo's PR)** | **Run key, then one field tap (2); the next run key skips it** | Field map, mirrored for left-handers from the batter's hand; VoiceOver region list | Corrections in the event log (core) | Wagon wheel (in build); Manhattan and worm specified, not built | **None: local-first** | Share cards, scorecard export, follow links (Firebase off) |

---

## 2. App by app

### 2.1 CricHeroes (India, global market leader)

- **Scoring flow:** The listing promises free ball-by-ball scoring and a full scorecard
  ([App Store US][ch-us]). How shot direction and stroke are entered is **not documented
  publicly**: no CricHeroes help article turned up. A third-party Udemy course says there is an
  Undo function and a "live match edit" mode for fixing mistakes without undoing ball by ball,
  and calls live edit one of the most requested features ([Udemy listing][ch-udemy]; listing
  text via search, the page blocked fetching).
- **Analytics:** Wagon wheel, Manhattan, worm, run rate and MVP are all in the listing
  ([App Store IN][ch-in]). CricInsights (strengths and weaknesses, form, opposition) is
  **Pro-only** ([What is CricHeroes PRO, updated Jan 2025][ch-pro]). Recent releases add AI
  scores for each shot and delivery inside highlights, real-time innings insights, and "Current
  Form" filters ([App Store US version history][ch-us]).
- **Onboarding:** A third-party security write-up describes phone-number sign-in by one-time
  code on the CricHeroes website ([InfoSec Write-ups][ch-otp]). A recent review says adding
  players by QR code failed ([App Store CA reviews][ch-ca]).
- **Social and live:** Followers get live scores, commentary and scorecards. There's streaming
  from a phone or OBS/vMix, and AI highlights after each match ([App Store US][ch-us]). Live
  Activity works for matches under 30 overs and is switched on from the scorecard
  ([CricHeroes blog, Oct 2023][ch-la]). Highlights can be looped, slowed down and shared as video
  or GIF (version 26.9.3, "Sep 15") ([App Store US][ch-us]). In-app purchases (US) include Pro at
  US$24.99 a year, a player highlight at US$3.00 and streams at US$2.49–4.99 ([App Store US][ch-us]).
- **Top complaints, which are our opportunities:**
  - Paywalled personal stats and frequent full-screen ads ([mwm.ai review analysis][ch-mwm]).
    This is the same as C1 in MARKET.md.
  - Matches deleted or not saved, and paying separately for streaming and then highlights
    (review dated "Sep 23") ([App Store CA][ch-ca]). This is C2 and C3.
  - **No way to edit a ball after the match**, for example a wrong striker. The reviewer could
    only swap the batter (review dated "Sep 16") ([App Store CA][ch-ca]).
  - **Added to teams without consent**, so others play under your profile (review dated
    "Jun 16") ([App Store CA][ch-ca]). This is C8.
  - Fake tournament scores and duplicate grounds ([App Store IN][ch-in]).
  - Analytics may overwhelm new users ([App Store IN][ch-in]), and oversized fonts in the new UI
    ([mwm.ai][ch-mwm]).

### 2.2 ECB Play-Cricket Scorer (phone/tablet) and PCS Pro (Windows)

- **Scoring flow (phone app):** Wagon wheels are on by default for ball-by-ball scoring and can be
  turned off in Match Settings. Each time a run is recorded, the wheel appears; the scorer taps
  where the ball went and then taps **Done**. The wheel is saved after each over (†)
  ([How to Score on PCS][pcs-score], [Using a Wagon Wheel (PCS)][pcs-ww]). So a scoring shot is
  at least **3 taps**, while a dot ball skips the wheel.
- **Scoring flow (PCS Pro):** The order is reversed: click the field position first, then the
  runs. The help text says the order matters (†) ([PCS Pro wagon wheel][pcspro-ww]). The wheel
  can be rotated to match the scorer's view, flips off and leg side for left-handers, and can
  have its ends locked for video scoring (†) ([Locking ends][pcspro-lock]). One-click mode
  reduces clicks for extras, but extra details such as the wagon wheel must be chosen before
  the runs (†) ([Standard and one-click modes][pcspro-modes]).
- **Undo and fixes:** Undo is meant for the previous ball only. Earlier balls use Edit, and an
  edit can auto-correct the rest of the innings (†) ([Undo a ball][pcspro-undo],
  [Editing balls][pcspro-edit]). On the phone app, a pencil icon edits a ball or a whole over,
  and **+** inserts a missing ball. After an edit, a prompt asks whether to apply it to the rest
  of the innings, the rest of the over, or only that ball (†) ([Edit a ball or over][pcs-edit]).
  The latest release (8.0.57) fixes dismissal editing and scorecard totals when a dismissal moves
  between batters ([App Store GB][pcs-gb]).
- **Analytics:** Batter wagon wheels are under the three-dot menu › Graphs, colour-coded, with an
  RH/LH toggle (†) ([How to Score on PCS][pcs-score]). PCS Pro has worms, Manhattans and run
  rate under Statistics › Graphs (†) ([Viewing graphs][pcspro-graphs]). Fans get Manhattans,
  worms and ball-by-ball commentary in **Play-Cricket Live** ([App Store][pcl]).
- **Onboarding:** Built around Play-Cricket club accounts and downloaded fixtures (†)
  ([Getting started][pcs-start]). Casual matches with custom teams are also supported
  ([App Store GB][pcs-gb]).
- **Social and live:** Live upload to Play-Cricket, sharing results to social media, and
  resuming a match on another device ([App Store GB][pcs-gb]).
- **Top complaints** ([App Store GB reviews][pcs-gb]):
  - Freezes at the end of an over during sync, leaving a blank over that can't be edited
    (review dated "30 May"). This is C3.
  - **Undoing a wicket error is hard once play has moved on** (same review). This is C4.
  - The end-of-over summary hides match details until the next bowler is entered (same review).
  - **The wagon wheel doesn't handle left-handed batters well** (same review).
  - Fixing the wrong batter or bowler mid-match is hard (May 2022), and there are too many
    sub-menus (2019).
  - Ball-by-ball and wagon wheel data isn't visible after the match in the scorer app (2020); the
    developer pointed to Play-Cricket Live.

### 2.3 NV Play (Cricket Ireland and other governing bodies; the engine behind PCS Pro)

- **Scoring flow:** On the desktop, click a point on the green circle for the shot, beyond the
  outfield for boundaries, and rotate the circle to match the scorebox; then enter the runs (†)
  ([NV Play wagon wheel article][nv-ww]). The mobile scorer removed the wagon wheel for dot balls
  in v2.0.0 (10/01/2023). It added inserting balls, changing an over's bowler, junior formats
  and DLS v5 in v2.1.0, and scorecard-only and totals-only results in v2.2.0
  ([App Store][nv-ios]).
- **Fixes and checks:** Editing a ball auto-corrects later balls (striker, runs, bowler figures).
  A second scorer can cross-check after each over. "Scoring assists" prompt for the end of the
  over, overs limits and a new ball due, and end-of-over checks verify counts and bowlers
  ([NV Play scoring software][nv-product]).
- **Analytics:** The analysis tier adds shot type, pitch map, ball arrival and custom events to
  each ball ([NV Play scoring software][nv-product]). Pitch maps store exact x,y coordinates from
  v8.7.0, and wagon-wheel cards can be shown on live-stream overlays (†)
  ([8.7.0 release notes][nv-870], [manually coded pitch-map coordinates][nv-pm]).
- **Onboarding:** An NV Play account through the national governing body is required
  ([App Store][nv-ios]). After a team's first live-scored match, the app loads the previous
  match's players (†) ([Mobile scoring FAQ][nv-faq]).
- **Complaints:** The iOS listing has too few ratings to show reviews ([App Store][nv-ios]).

### 2.4 CricClubs (USA and league-run cricket)

- **Scoring flow:** Not documented in public text. A third-party copy of its FAQ describes the
  setup: log in with organiser-issued credentials, pick the game, squads and overs, then score
  from "My Games" ([shared FAQ copy][cc-faq]). Cricket Leinster runs scoring workshops for it
  ([Cricket Leinster][cc-leinster]).
- **Analytics:** Wagon wheel, Manhattan, worm, run rate and a ball tracker are listed
  ([App Store US][cc-us]).
- **Pricing signal:** The listing shows in-app purchases from US$7.99 for one match up to
  US$399.00 for 80 matches, and plans of US$24.99 a month or US$249.99 a year. It also says the
  app contains ads ([App Store US][cc-us]). What each purchase unlocks isn't stated.
- **Top complaints:**
  - Logouts and timeouts *while scoring*, slow loading, frequent "check your connection"
    prompts and crashes ([justuseapp][cc-jua], [App Store US][cc-us]). This is C5.
  - Requests for separate practice versus competitive stats, and for catches in keeper stats
    ([App Store US][cc-us]).

### 2.5 CricTap Scorer (new iPhone app, first released 2026-05-29)

- It advertises fast ball-by-ball scoring with **buttons plus swipe actions** ("Rapid Swipe
  Controls"), and indoor-cricket zones you score by dragging the ball (front net, side net, back
  net) ([mwm.ai listing mirror][ct-mwm]).
- It also has a wagon wheel showing shot direction and boundary patterns, custom rules, iCloud
  sync, and unspecified "Pro tools" ([mwm.ai][ct-mwm]).
- It has no ratings yet and fewer than 1k downloads by that tracker's estimate ([mwm.ai][ct-mwm]).
  The direct App Store page returned 404, so I couldn't check the listing myself.
- **What to learn:** swipe-to-score is a speed idea worth a usability test, but only as an
  addition to visible keys, never instead of them (VoiceOver, gloves, Sunlight mode).

### 2.6 Cricbuzz and ESPNcricinfo (how fans expect charts to look)

- **Cricbuzz** (4.6 from 37K ratings) has added a **Ball Map** for ball-by-ball action and TV-style
  **partnership graphics** (v26.5), win probability (v26.1), and Graphs quick links in the
  Commentary tab (v26.4) ([App Store US][cb-us]). Reviewers complain about more ads, articles
  behind a paywall, and streams opening when they just want the scorecard ([App Store US][cb-us]).
- **ESPNcricinfo** (4.7 from about 38K ratings) doesn't list charts on its store page. Reviewers
  ask for **Live Activity** and a **text-size setting** (2023) ([App Store][ci-us]). Its Smart
  Stats weight each run by match pressure, on a 0–10 pressure index ([ESPNcricinfo, Mar 2019][ci-smart]).
- **What to learn:** fans read **partnerships** and a **ball-by-ball strip** as first-class views,
  and "tap the match, see the scorecard" beats any interstitial. Our score-header-to-ball-list
  tap (UI_DIRECTION.md) fits that.

### 2.7 Batting-analysis apps

- **FullTrack AI** (4.3 from 40 ratings; version 4.8.0 dated "Oct 6"):
  - Setup is a phone on a tripod pointed at the pitch ([App Store US][ft-us]).
  - A limited-release **Shot Data** tab adds a wagon wheel, shot distribution, outcomes, shot
    intent, loft and footwork distribution (v4.6.2), plus filtering chips ([App Store US][ft-us]).
  - The 4.8.0 notes add session notes, team privacy and admin approval, and large-font support
    ([App Store US][ft-us]).
  - A reviewer says the free tier is 75 deliveries a month and that pitch maps used to be free
    (Apr 2025) ([App Store US][ft-us]). Pricing is the top complaint. This is C9.
- **CricVision: AI Shot Analysis** (Bosc Tech Labs; version 1.0.27 dated "Aug 31"):
  - **Auto-clips shots while recording**, gives feedback on timing, footwork and posture, and
    compares several clips. It also has **stump calibration** ([App Store US][cv-us]).
  - Coaches connect players by **QR code** and assign drills. There is a parent dashboard, PDF
    reports, reels, role-based onboarding and a **guest mode** ([App Store US][cv-us]).
  - The description and the in-app purchase list show different prices, for example a Player
    Pro of US$19 in the description against US$19.99 in the purchase list ([App Store US][cv-us]).
    There are too few ratings to show reviews.
- **CrickCoach AI** (Saksham Gupta, free): upload or record batting or bowling clips, get shot
  type, body-position feedback, drills and side-by-side comparison, plus workload and injury
  tracking ([Similarweb mirror of the listing][cc-ai]). It has no ratings, and its accuracy
  claims are unverified.
- **PitchVision** (hardware) builds **wagon wheels of nets sessions**, each shot linked to its
  replay and to the line, length and pace of the ball (†) ([PitchVision][pv-shot]). This is the
  closest thing to joining nets and match-style charts, but it needs PitchVision's own kit.
- **Pattern:** every analysis app gates useful volume behind a subscription or hardware. None of
  them reads the player's real match record. Our on-device, unmetered analysis joined to scored
  matches is still unique (G1, G3).

---

## 3. Lessons for the wagon wheel now being built (for Theo; no new scope)

These confirm or refine the brief in the cycle plan. They are evidence, not new requirements.

1. **No Done button.** Play-Cricket's phone app needs a field tap *and* Done (†). One tap that
   records and closes, with Skip and auto-skip on the next run key, is a real speed advantage.
   The usability panel should time it.
2. **Mirror automatically from the batter's hand.** Play-Cricket needs a manual RH/LH toggle when
   viewing, and a reviewer says its wheel handles left-handers badly ([App Store GB][pcs-gb]).
3. **No sheet on dot balls.** NV Play removed the wheel from dots ([App Store][nv-ios]).
   Defaulting to "Boundaries only" goes further and is the right default.
4. **Let the boundary zone be "beyond the rope".** NV Play's boundary click outside the circle
   (†) is the same as the brief's distance-from-tap rule.
5. **Make placement editable after the fact.** PCS Pro lets you click a new spot or clear it (†).
   Core's `setShot` in the edit flow covers this.
6. **Show partnerships next to the wheel later.** Cricbuzz's partnership graphics show fans read
   them together ([App Store US][cb-us]). That fits the Manhattan/worm idea (#38 below).

---

## 4. Feature ideas, ranked

**Scoring** is the same as MARKET.md §6: Impact 1–5, Effort 1–5 (5 = several weeks), **Priority =
Impact × (6 − Effort)**. Persona (P) and complaint (C) codes are from MARKET.md; C12–C13 are new
(see MARKET.md "Update 2026-10-13").

**Labels:**
- **quick win** = effort ≤ 2, with no contract change or new dependency.
- **next cycle** = effort 3, or it waits for work in flight (the wagon wheel or Mei's redesign).
- **later** = effort ≥ 4, or blocked on hardware, Firebase or a paid account.

| # | Idea | Why (evidence) | Our strength it uses | P | I | E | Priority | Label |
|---|---|---|---|---|---|---|---|---|
| T1 | **Fearless fixes, one tap away.** Tap the score header to open the ball list and edit (UI_DIRECTION already says so). Allow post-match edits of the striker, bowler or dismissal on a ball without swapping players, and ask PCS-style "apply to the rest of the innings / this ball only" | CricHeroes reviewer can't edit a ball after the match ([CA][ch-ca]); PCS wicket undo hard, blank overs ([GB][pcs-gb]); PCS and NV Play both needed auto-correct tools (†) | Event-sourced corrections already exist in core (`CorrectionPanel`) | P5, P1 | 5 | 2 | **20** | quick win |
| T2 | **Dismissal map to "Why I got out".** The wagon wheel marks catch positions (UI_DIRECTION §2.7 wicket cross); tapping a dismissal opens the linked net clips and "Practise this" | No rival links match dismissals to nets video (G1); CricInsights strengths and weaknesses are paywalled ([PRO page][ch-pro]) | Dismissals feature, net-clip links and the wagon wheel in build | P1, P2, P4 | 5 | 2 | **20** | next cycle (after the wagon wheel merges) |
| T3 | **End-of-over check card.** Six legal balls, runs, the bowler; one tap to fix; next-bowler picker with the overs-limit warning; the match summary stays visible | NV Play's end-of-over checks and scoring assists ([product][nv-product]); PCS hides details until the next bowler and freezes at the over end ([GB][pcs-gb]) | Rules engine already knows overs limits and balls per over | P5 | 4 | 1 | **20** | quick win (Theo owns matches this cycle) |
| T4 | **Score now, name players later.** Quick start with placeholder players ("Batter 1") that can be renamed or linked to roster players afterwards, with no account | NV Play and PCS need governing-body or club accounts; CricClubs needs organiser logins; a CricHeroes QR add failed ([CA][ch-ca], [NV][nv-ios], [CC FAQ][cc-faq]) | Local-first; no sign-in needed | P1, P5 | 4 | 2 | **16** | quick win (with Mei's first-run flow) |
| T5 | **Nets shot plot.** After a nets analysis, optionally tap where each shot went (one tap, skippable, marked "your input"). Shows a nets wagon wheel split by the measured length | PitchVision does this only with its hardware ([PitchVision][pv-shot]); FullTrack's Shot Data is limited release ([App Store][ft-us]) | Reuses the new `FieldMap` plus our length and pitch map | P1, P3, P4 | 4 | 2 | **16** | next cycle |
| T6 | **Footwork by length** from nets pose (front or back foot against the measured length), with confidence and sample size | FullTrack added footwork distribution and shot intent ([App Store][ft-us]) | On-device pose plus ball length; honesty rules | P1, P2, P4 | 4 | 2 | **16** | next cycle (needs measured footwork on enough balls) |
| T7 | **Manhattan, worm and partnerships** on the scorecard and the live "Recent overs" chip | CricHeroes, CricClubs and Play-Cricket Live all have them ([IN][ch-in], [CC][cc-us], [PCL][pcl]); Cricbuzz partnership graphics ([CB][cb-us]); specified in UI_DIRECTION §2.7 but not built | All data is in the event log; react-native-svg is already planned for `FieldMap` | P5, P6, P1 | 3 | 2 | 12 | quick win |
| T8 | **Scorecard-only result entry** to keep career stats when a match wasn't scored ball by ball | NV Play added totals-only and scorecard-only results in 2024 ([App Store][nv-ios]) | Format-separated career stats | P1, P2 | 3 | 3 | 9 | next cycle (contract change: Dev) |
| T9 | **Swipe shortcuts on the keypad**, for example swipe up on 4 for "four + placement". Visible keys stay; off by default; usability-tested | CricTap advertises swipe actions ([mwm.ai][ct-mwm]) | Keypad redesign in PR #48 | P5 | 2 | 2 | 8 | later (test with the panel first) |
| T10 | **Shareable boundary clip from your own nets video**, as GIF or short video, with honest labels | CricHeroes charges per highlight and shares GIFs ([US][ch-us]) | Native trim and export, share cards | P1, P6 | 3 | 3 | 9 | later |
| T11 | **Scorer's own Live Activity** (local updates while scoring, no push) | Cricinfo reviewers ask for it ([App Store][ci-us]); CricHeroes has it under 30 overs ([blog][ch-la]) | Expo native modules | P6, P5 | 2 | 4 | 4 | later (follower version still needs push and a paid account) |
| T12 | **Small-ground flag** so leaderboards can separate short-boundary grounds | A CricHeroes reviewer says boundaries under 30 m inflate scores ([mwm.ai][ch-mwm]) | Ground and house-rule formats | P1 | 2 | 2 | 8 | later |

**Existing items this research strengthens** (not re-scored): #9 consent and junior-safe mode
(CricHeroes "added without consent" review, [CA][ch-ca]), #13 no-ads promise (ads and paywall
remain the top complaint, [mwm.ai][ch-mwm]), #19 "Why I got out" (extended by T2), and #20/#25
match-to-nets plan (T2 and T5 feed it).

### Top 5 to build next

| Rank | Idea | Priority | Label | Suggested owner |
|---|---|---|---|---|
| 1 | **T1 Fearless fixes, one tap away** | 20 | quick win | Theo (matches) with Omar's review |
| 2 | **T2 Dismissal map to "Why I got out"** | 20 | next cycle | Theo after the wagon wheel; Priya for the profile |
| 3 | **T3 End-of-over check card** | 20 | quick win | Theo |
| 4 | **T4 Score now, name players later** | 16 | quick win | Mei (first-run flow) with Omar (roster linking) |
| 5 | **T5 Nets shot plot** | 16 | next cycle | Mei (analysis) reusing Theo's `FieldMap` |

T7 (Manhattan/worm/partnerships, 12) is the best follow-up after these. It's table stakes rather
than a differentiator, but it's cheap, already designed, and the founder asked for "close to
perfect". Ties at 20 are ordered by how loud the complaint is (T1) and whether the idea is unique
(T2).

---

## 5. UI skills for Claude Code

The question was which Claude Code UI/UX skills would help a **React Native/Expo** app built
against an approved direction (docs/UI_DIRECTION.md). Licences, stars and dates come from the
GitHub API on 2026-10-13. I read each repo's file tree and its main skill files, and did not
install or run anything.

**Already available in this environment:** Anthropic's `design:*` skills (design-critique,
ux-copy, accessibility-review, design-system, user-research), which the cycle plan already uses.
A new skill has to add something these don't.

| Skill | What it is | Licence | What it adds for our RN app | Supply-chain risk | Verdict |
|---|---|---|---|---|---|
| **ui-ux-pro-max** (`nextlevelbuilder/ui-ux-pro-max-skill`, about 135k stars, pushed 2026-10-12, HEAD `7246805`) | A searchable local database (styles, palettes, fonts, 119 UX guidelines, 25 chart types, 22 stacks including `react-native` and `swiftui`) driven by a Python search script, plus a mobile pre-delivery checklist (`references/pro-rules.md`: touch targets, safe areas, light and dark contrast, accessibility) | **MIT** | A mobile checklist and chart-type guidance (useful for Manhattan, worm and wagon wheel). Its RN stack rules are generic, and some don't fit us (it says "use React Navigation" while we use Expo Router) | **Medium.** The core skill runs `scripts/search.py` (Python standard library only; I found no network imports in `core.py`, `search.py` or `design_system.py`). `--persist` writes `design-system/<slug>/MASTER.md` into the repo. The **plugin bundles 6 other skills**; one (`design/scripts/logo/generate.py`) calls the Gemini and AtlasCloud image APIs when keys are present, and another references Pexels image URLs | **Recommend, restricted:** only the `ui-ux-pro-max` folder, pinned to a commit; never `--persist`; UI_DIRECTION.md overrides it |
| **Apple HIG skills** (`raintree-technology/apple-hig-skills`, 144 stars, pushed 2026-10-12, HEAD `fdc3599`) | 14 instruction-only skills (foundations, components, patterns, inputs, platforms) from a frozen **2025-02-02** HIG snapshot, plus an optional `hig-doctor` CLI and MCP server | **MIT for the tooling; the HIG text belongs to Apple** (attributed, with source links) | iOS-native expectations the founder will judge on the iPhone: sheets, navigation, Dynamic Type, VoiceOver, haptics, dark mode. 14 React Native checks exist in the CLI, which we would not use | **Low** for the `skills/` folders (Markdown only, no scripts). The CLI and MCP are separate Node packages, and we'd skip them. Low community vetting (144 stars) | **Recommend, restricted:** `skills/` only, installed at user level (`~/.claude/skills`), **not committed** to our repo because of Apple's content. Note that the snapshot predates the latest iOS design changes |
| **Anthropic frontend-design** (`anthropics/skills/skills/frontend-design`) | One instruction-only `SKILL.md` on aesthetic direction and typography | **Apache-2.0** (the folder's LICENSE.txt) | Little. It's aimed at web pages ("the hero") and new visual directions, and our direction is already approved | **Very low** (no scripts) | Not needed now; it risks pulling away from the approved direction |
| **Impeccable** (`pbakaus/impeccable`, about 81k stars, pushed 2026-10-12, HEAD `245ad82`) | One skill with 24 commands (audit, critique, polish, typeset…), with references for **iOS, Android and native audits** | **Apache-2.0** | Potentially the most useful native audit content of the group | **High.** The launcher runs a prebuilt platform binary and will **download one with curl** if it's missing (checksum-checked). Its hook setup adds SessionStart, PostToolUse (every Edit/Write) and Stop hooks to `.claude/settings.local.json`. That breaks our "no downloads" rule and would run an opaque binary on every edit | **Reject for now.** Revisit if it ships an instruction-only build |
| **Taste** (`Leonxlnx/taste-skill`, about 95k stars, pushed 2026-10-12) | Anti-"AI slop" frontend skills with variance, motion and density dials | **MIT** | Poor fit. The main skill says it's for landing pages and portfolios, not dashboards or multi-step product UI, and defaults to Next.js, Tailwind and Motion | **Low to medium.** The main skill is Markdown, but the repo ships `install.sh`/`skill.sh` and tells the agent to install packages | Reject: wrong product type and stack |
| **Owl-Listener designer-skills** (about 2.9k stars, pushed 2026-09-05) | 111 Markdown skills across 9 plugins (research, UX strategy, UI, interaction, design systems, ops) | **MIT** | Mostly duplicates the `design:*` skills we already have | **Low** (its Python and shell scripts are repo maintenance, not skill runtime) | Not needed |
| **Other iOS HIG skills** (`ebuntario/apple-hig`, 5 stars, MIT, last push 2026-04-21) | One skill, SwiftUI/UIKit-focused | MIT | A SwiftUI focus doesn't fit RN | Low | Not needed |

### Recommendation (the founder must approve before anything is installed)

1. **ui-ux-pro-max, core skill only.** Copy only `.claude/skills/ui-ux-pro-max/` at commit
   `7246805992a42b7bba37d4cac83b01416f0c6c44`. Don't install the plugin or the CLI, and don't run
   `npx`. Use it only for the mobile pre-delivery checklist and chart guidance. Never use
   `--persist`. UI_DIRECTION.md and DESIGN.md win any conflict. Dev reviews the diff before any
   update.
2. **Apple HIG skills, `skills/` folders only.** Install at user level at commit
   `fdc35993d580730a60b827ed39adc6c9991ade41` and keep them out of git, because the text is
   Apple's. Use them for the iPhone-feel checks Maya and Ivy run. Check anything time-sensitive
   against Apple's live HIG.

Both are instruction content. The only code either runs is ui-ux-pro-max's local,
standard-library Python search. If the founder wants zero executable code, take option 2 alone.

---

## Sources

All accessed 2026-10-13. (†) = page blocked direct fetching; content from a search-engine
summary of that page.

**CricHeroes**
- [ch-us]: https://apps.apple.com/us/app/cricheroes-cricket-scoring-app/id1222844050
- [ch-in]: https://apps.apple.com/in/app/cricheroes-cricket-scoring-app/id1222844050
- [ch-ca]: https://apps.apple.com/ca/app/cricheroes-cricket-scoring-app/id1222844050?see-all=reviews
- [ch-pro]: https://blog.cricheroes.com/what-is-cricheroes-pro/
- [ch-la]: https://blog.cricheroes.com/cricheroes-dynamic-live-scores-keeping-you-in-the-game-anywhere-anytime/
- [ch-mwm]: https://mwm.ai/apps/cricheroes-cricket-scoring-app/1222844050
- [ch-udemy]: https://www.udemy.com/course/cricheroes-live-scoring/ (third-party course listing; text via search)
- [ch-otp]: https://infosecwriteups.com/otp-login-rate-limit-bypass-the-easiest-bug-for-beginners-to-discover-74cbf2432b72 (third-party; cited only for the sign-in method)

**ECB Play-Cricket**
- [pcs-gb]: https://apps.apple.com/gb/app/play-cricket-scorer/id1213190783
- [pcl]: https://apps.apple.com/app/id1266121457
- [pcs-score]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360018664597-How-to-Score-on-PCS (†)
- [pcs-ww]: https://play-cricket.ecb.co.uk/hc/en-us/articles/115005849585 (†)
- [pcs-edit]: https://play-cricket.ecb.co.uk/hc/en-us/articles/115005851125-Edit-a-Ball-Or-Over-Or-Insert-A-Ball-PCS (†)
- [pcs-start]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360000739725-Getting-Started-With-PCS-PCS (†)
- [pcspro-ww]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360000341329-How-Do-I-Use-A-Wagon-Wheel-When-Scoring-PCS-Pro (†)
- [pcspro-lock]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360001225837-Locking-Ends-on-the-Wagon-Wheel-PCS-Pro (†)
- [pcspro-modes]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360000431729-Scoring-A-Match-Balls-Runs-Extras-Wickets-Standard-And-One-Click-Modes-PCS-Pro (†)
- [pcspro-undo]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360000422365-Undo-A-Ball-PCS-Pro (†)
- [pcspro-edit]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360000207065-Editing-Balls-PCS-Pro (†)
- [pcspro-graphs]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360000210269-Viewing-Graphs-Worms-Manhattans-Run-Rate-PCS-Pro (†)

**NV Play**
- [nv-ios]: https://apps.apple.com/app/id1616737129
- [nv-product]: https://www.nvplay.com/products/cricket-scoring-software
- [nv-ww]: https://support.nvplay.com/hc/en-gb/articles/360057776413 (†)
- [nv-870]: https://support.nvplay.com/hc/en-gb/articles/32473137384217 (†)
- [nv-pm]: https://support.nvplay.com/hc/en-gb/articles/32473170149273-Manually-Coded-Pitch-Map-Coordinates (†)
- [nv-faq]: https://support.nvplay.com/hc/en-gb/articles/5618438972185-Common-Questions-About-Mobile-Scoring (†)

**CricClubs**
- [cc-us]: https://apps.apple.com/us/app/-/id978682715
- [cc-jua]: https://justuseapp.com/en/app/978682715/cricclubs/reviews
- [cc-faq]: https://docs.google.com/document/d/1EFkyP6JrSKxvQ6p1qyPU5U7PHUTvSS4G/export?format=pdf (third-party copy; via search)
- [cc-leinster]: https://cricketleinster.ie/news/cl-club-scoring-seminar-cricclubs

**CricTap Scorer**
- [ct-mwm]: https://mwm.ai/apps/crictap-scorer/6772423040 (listing mirror; the App Store page for id6772423040 returned 404)

**Fan apps**
- [cb-us]: https://apps.apple.com/us/app/cricbuzz-live-cricket-scores/id360466413
- [ci-us]: https://apps.apple.com/app/417408017
- [ci-smart]: https://www.espn.co.uk/cricket/story/_/id/26312448/hd-version-conventional-cricket-stats

**Batting analysis**
- [ft-us]: https://apps.apple.com/us/app/fulltrack-ai/id1568524044
- [cv-us]: https://apps.apple.com/us/app/-/id6744972352
- [cc-ai]: https://www.similarweb.com/app/apple/6758755963/
- [pv-shot]: https://www.pitchvision.com/researchers-working-to-make-cricket-net-practice-more-realistic and the PVC 3.6 release page https://cdn0.pitchvision.com/pvc-3point6 (the latter did not resolve; via search)

**UI skills (GitHub API metadata and file trees)**
- https://github.com/nextlevelbuilder/ui-ux-pro-max-skill
- https://github.com/raintree-technology/apple-hig-skills
- https://github.com/anthropics/skills/tree/main/skills/frontend-design
- https://github.com/pbakaus/impeccable
- https://github.com/Leonxlnx/taste-skill
- https://github.com/Owl-Listener/designer-skills
- https://github.com/ebuntario/apple-hig

[ch-us]: https://apps.apple.com/us/app/cricheroes-cricket-scoring-app/id1222844050
[ch-in]: https://apps.apple.com/in/app/cricheroes-cricket-scoring-app/id1222844050
[ch-ca]: https://apps.apple.com/ca/app/cricheroes-cricket-scoring-app/id1222844050?see-all=reviews
[ch-pro]: https://blog.cricheroes.com/what-is-cricheroes-pro/
[ch-la]: https://blog.cricheroes.com/cricheroes-dynamic-live-scores-keeping-you-in-the-game-anywhere-anytime/
[ch-mwm]: https://mwm.ai/apps/cricheroes-cricket-scoring-app/1222844050
[ch-udemy]: https://www.udemy.com/course/cricheroes-live-scoring/
[ch-otp]: https://infosecwriteups.com/otp-login-rate-limit-bypass-the-easiest-bug-for-beginners-to-discover-74cbf2432b72
[pcs-gb]: https://apps.apple.com/gb/app/play-cricket-scorer/id1213190783
[pcl]: https://apps.apple.com/app/id1266121457
[pcs-score]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360018664597-How-to-Score-on-PCS
[pcs-ww]: https://play-cricket.ecb.co.uk/hc/en-us/articles/115005849585
[pcs-edit]: https://play-cricket.ecb.co.uk/hc/en-us/articles/115005851125-Edit-a-Ball-Or-Over-Or-Insert-A-Ball-PCS
[pcs-start]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360000739725-Getting-Started-With-PCS-PCS
[pcspro-ww]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360000341329-How-Do-I-Use-A-Wagon-Wheel-When-Scoring-PCS-Pro
[pcspro-lock]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360001225837-Locking-Ends-on-the-Wagon-Wheel-PCS-Pro
[pcspro-modes]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360000431729-Scoring-A-Match-Balls-Runs-Extras-Wickets-Standard-And-One-Click-Modes-PCS-Pro
[pcspro-undo]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360000422365-Undo-A-Ball-PCS-Pro
[pcspro-edit]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360000207065-Editing-Balls-PCS-Pro
[pcspro-graphs]: https://play-cricket.ecb.co.uk/hc/en-us/articles/360000210269-Viewing-Graphs-Worms-Manhattans-Run-Rate-PCS-Pro
[nv-ios]: https://apps.apple.com/app/id1616737129
[nv-product]: https://www.nvplay.com/products/cricket-scoring-software
[nv-ww]: https://support.nvplay.com/hc/en-gb/articles/360057776413
[nv-870]: https://support.nvplay.com/hc/en-gb/articles/32473137384217
[nv-pm]: https://support.nvplay.com/hc/en-gb/articles/32473170149273-Manually-Coded-Pitch-Map-Coordinates
[nv-faq]: https://support.nvplay.com/hc/en-gb/articles/5618438972185-Common-Questions-About-Mobile-Scoring
[cc-us]: https://apps.apple.com/us/app/-/id978682715
[cc-jua]: https://justuseapp.com/en/app/978682715/cricclubs/reviews
[cc-faq]: https://docs.google.com/document/d/1EFkyP6JrSKxvQ6p1qyPU5U7PHUTvSS4G/export?format=pdf
[cc-leinster]: https://cricketleinster.ie/news/cl-club-scoring-seminar-cricclubs
[ct-mwm]: https://mwm.ai/apps/crictap-scorer/6772423040
[cb-us]: https://apps.apple.com/us/app/cricbuzz-live-cricket-scores/id360466413
[ci-us]: https://apps.apple.com/app/417408017
[ci-smart]: https://www.espn.co.uk/cricket/story/_/id/26312448/hd-version-conventional-cricket-stats
[ft-us]: https://apps.apple.com/us/app/fulltrack-ai/id1568524044
[cv-us]: https://apps.apple.com/us/app/-/id6744972352
[cc-ai]: https://www.similarweb.com/app/apple/6758755963/
[pv-shot]: https://www.pitchvision.com/researchers-working-to-make-cricket-net-practice-more-realistic
