# Market analysis: what to build next (stream L)

> **Current context — 2026-10-12:** Research, prices, market shares and competitor observations below retain their original dates and need rechecking before decisions or publication. The current project targets Android and iPhone through Expo; Android has emulator/standalone verification and iPhone testing is deferred. See [HANDOFF.md](HANDOFF.md).

Research only, done **2026-09-30** from public web pages and app-store listings.
Every price is marked with the date it was seen and the store region. Figures that the source did not back up are flagged **(unverified)**.

**Method and limits**
- Sources: vendor sites, App Store listings (India, US, UK, Canada, Australia storefronts), review aggregators, news and governing-body pages. All are listed in [section 8](#8-sources).
- **Reddit could not be reached** by the research tools, and Google Play pages did not load. So the complaint themes come from App Store reviews, review aggregators, vendor blog comments and news reports, not from Reddit threads. A follow-up with real user interviews (see the end) should fill this gap.
- Download counts and user numbers are mostly **self-reported by vendors** or **third-party estimates**. They are marked that way.

**One-paragraph summary**
Scoring apps are crowded and good enough, but users are angry about **ads, paywalls on their own stats, lost or uneditable data, and flaky sync**. Ball-tracking apps (FullTrack AI, Matcha) are strong on bowling and pitch maps, but **meter deliveries** (75–100 free per month) and charge coach-level prices for unlimited use. **Nobody joins a player's net-session technique video to their match record.** That join, plus honest confidence labels and on-device analysis with no per-delivery cost, is the gap Crick Routes can own. The quickest wins are trust features in scoring (edit any ball, never lose a match, free ad-free personal stats); the big bets are the pose engine and the technique-to-match insight.

**Update 2026-10-13 (UI cycle 2).** [COMPETITOR_TEARDOWN.md](COMPETITOR_TEARDOWN.md) covers:
- Scoring flows (taps per ball, how shot direction is entered, undo) for CricHeroes, Play-Cricket Scorer / PCS Pro, NV Play, CricClubs and CricTap.
- Chart presentation in Cricbuzz and ESPNcricinfo.
- Three batting-analysis apps (FullTrack AI, CricVision, CrickCoach AI), plus PitchVision's nets shot plot.
- A review of Claude Code UI skills.

It adds complaints **C12** and **C13** below and proposes ideas T1–T12, which are entered in [IDEAS.md](IDEAS.md) as #36–#47. The 2026-09-30 findings below still stand.

---

## Market context (sourced numbers only)

| Market | What we found | Source |
|---|---|---|
| India | CricHeroes says it has 30M+ registered users and 300,000 matches scored a month, and partners with 23 BCCI state associations (Aug 2024, **self-reported**). Box cricket on urban turfs is growing fast, driven by lack of grounds, corporate and night leagues (news report, no national figure). | [CricHeroes blog](https://blog.cricheroes.com/cricheroes-raises-1m-for-global-expansion/), [Tribune](https://www.tribuneindia.com/news/delhi/no-grounds-no-problem-box-cricket-redefines-game-for-urban-india/) |
| UK | ECB: about 2.5M active cricketers, 1.4M under 16 (550k playing in an average week), 5,650 active clubs. ECB supplies free scoring (Play-Cricket Scorer / PCS Pro) that uploads to Play-Cricket.com. | [Cricket Yorkshire on ECB 2025–28 strategy](https://cricketyorkshire.com/how-does-the-new-ecb-strategy-for-2025-to-2028-affect-recreational-cricket/), [ECB](https://www.ecb.co.uk/news/349407) |
| Australia | 2024-25 census: 669,642 registered participants, 348,221 in club cricket, and 103,232 South Asian Australians registered (a 2027 target hit two years early). PlayHQ replaced MyCricket and drew complaints about missing stats. | [Tribune India (Aug 2025)](https://www.tribuneindia.com/news/australia/cricket-australia-reports-south-asian-cricket-participation-surpasses-target-two-years-early), [cricket.com.au](https://www.cricket.com.au/news/3646243/cricket-census-reveals-cricket-participation-continues-to-grow) |
| USA | "400+ leagues, 200,000+ active players" is widely repeated, but the law-firm article that uses it **cites no source (unverified)**. Leagues largely run on CricClubs. | [Morgan Lewis](https://www.morganlewis.com/pubs/2025/05/antitrust-considerations-amid-the-rapid-expansion-of-cricket-in-the-us) |

**Rules that shape the product**
- **India DPDP Rules** (finalised Nov 2025): under-18s are "children" and need **verifiable parental consent**. These obligations phase in **18 months after notification**, so about mid-2027 (our estimate from that date). Penalties go up to ₹200 crore. ([MediaNama, Jan 2025](https://www.medianama.com/2025/01/223-data-protection-rules-2025-children-data-india/), [MediaNama, Nov 2025](https://www.medianama.com/2025/11/223-dpdp-rules-real-time-child-tracking-without-consent/))
- **ECB safeguarding** (UK): filming under-18s needs parent or carer consent. Coaching video is allowed, but it must be stored securely and deleted on a parent's request. ([ECB photo/video guidance](https://play-cricket.ecb.co.uk/hc/en-us/article_attachments/20584654975901), [club policy example](https://www.liverpoolcricketclub.co.uk/membership/club-rules-policies/ecb-photography-filming-and-social-media-broadcast-guidelines/))

---

## 1. Personas

| # | Persona | Where | Plays | Tools today | Main pains | Pays? |
|---|---|---|---|---|---|---|
| P1 | **Arjun, 24: weekend club and turf batter** | Bengaluru, India | Saturday leather-ball club games, weeknight box cricket, nets twice a week | CricHeroes (scoring and stats), WhatsApp group, phone videos in the camera roll | Ads everywhere; his own stats are behind Pro; nobody tells him *why* he keeps getting out; net videos are never looked at again | Small amounts (CricHeroes Pro is ₹399/yr in India) |
| P2 | **Tom, 31: league club batter** | Leeds, UK | Saturday league, Sunday friendlies | Play-Cricket (club stats), a paid coach once a season | Stats live on Play-Cricket, video lives elsewhere; wants to fix one technical flaw before the season | Yes, if it saves coaching time (UK prices around £10–17/month for FullTrack Individual) |
| P3 | **Kabir, 13, and his mum Priya** | Pune, India; or Melbourne (a South Asian family in Australia) | Academy nets 4×/week, U14 matches | Academy's own app or WhatsApp for fees and attendance; mum films nets on her phone | Priya can't tell if Kabir is improving; the coach has 40 kids; videos pile up; she worries about where her child's video goes | Parents pay academy fees already; an add-on must feel safe and useful |
| P4 | **Coach Rahul: runs an academy with about 60 kids** | Delhi, India (similar in UK, AU and US) | Coaches batting | WhatsApp voice notes, generic video apps, maybe a FullTrack or StanceBeam kit | No time to review every clip; parents want proof of progress; tools are priced per delivery or need hardware | Yes, per coach or per academy (competitors charge US$19.99–399/month) |
| P5 | **Sanjay: league organiser and scorer** | New Jersey, USA (also corporate leagues in Hyderabad) | Runs a 16-team T20 league | CricClubs (league site and scoring) or CricHeroes | App crashes or logs out mid-match; fixing a wrong bowler means editing every ball on the website; results disputes | The league pays (CricClubs has a free tier; its per-player pricing is **unverified**) |
| P6 | **Spectators: Arjun's parents, Kabir's grandparents abroad, teammates** | Anywhere | Watch | CricHeroes links, PlayCricket app, WhatsApp score updates | Live scores stall or need a refresh; they have to install an app or log in just to follow | No; they are the growth loop |

---

## 2. Top jobs-to-be-done per segment

| Segment | Jobs (in priority order) |
|---|---|
| **Club and academy batters** (P1, P2) | 1. "Show me *why* I got out, not just that I did." 2. Keep my career stats accurate and **mine** (free, no ads, exportable). 3. Turn a net session into one thing to fix and a drill. 4. Share a good innings (scorecard card, clip) to WhatsApp or Instagram. |
| **Juniors and parents** (P3) | 1. See progress over a season in plain language. 2. Know the child's video is safe, private and deletable. 3. Get the coach's feedback without chasing it. 4. Keep the kid practising (drills, streaks). |
| **Coaches and academies** (P4) | 1. Review many players' clips fast and send feedback (voice or drawing). 2. Give parents a progress report without extra work. 3. Assign drills and see if they were done. 4. Avoid per-delivery or hardware costs. |
| **League organisers and scorers** (P5) | 1. Score a whole match without losing data or getting logged out, even offline. 2. Fix mistakes easily, including after the match. 3. Publish results, tables and stats automatically. 4. Stop fake or duplicate players polluting stats. |
| **Spectators** (P6) | 1. Follow a live local match with no app install and no login. 2. Get the score on the lock screen. 3. Watch the key moments afterwards. |

---

## 3. Competitor feature matrix

Legend: **Yes** = offered · **Part** = limited or paid add-on · **No** = not offered · **?** = not confirmed from public pages.

| App (home market) | Ball-by-ball scoring | Offline scoring | Easy edits after the fact | Live follow for fans | Live stream / highlights | League admin | Career stats | Ball tracking / pitch map | Pose / technique | Coach tools | Links technique video to match stats | Hardware | Ads in free tier |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| **CricHeroes** (India, global) | Yes | Yes (reviewers still ask for better) | Part (live edit; post-match edits requested) | Yes, incl. Live Activity (iOS, matches under 30 overs) | Yes: phone streaming; AI highlights **paid** and need a stream | Yes | Yes (deeper insights are Pro) | No | No | No | No | None | Yes, heavy |
| **CricClubs** (USA, 57+ countries) | Yes | ? | Part (reviewers say fixes need the website) | Yes | Part | **Yes, core** | Yes | No | No | No | No | None | ? |
| **Stumps** (India) | Yes | Yes | Yes (edit scorecard) | Yes | No | Yes (tournaments) | Yes | No | No | No | No | None | ? (iOS listing shows free, no IAP) |
| **Play-Cricket Scorer / PCS Pro** (UK, ECB) | Yes | Yes | Part (reviewers find wicket undo hard) | Yes (Play-Cricket Live) | No (LED scoreboard links in Pro) | Yes (via Play-Cricket) | Yes | Part (pitch maps in PCS Pro) | No | No | No | Laptop for Pro | No |
| **PlayCricket / PlayHQ** (Australia) | Yes | ? | ? | Yes | Yes (streaming, replays) | Yes | Part (stats gaps reported) | No | No | No | No | None | ? |
| **Simple offline scorers** (CricScorer, Offline Cricket ScoreBook, CricScore, Gully Crix) | Yes | **Yes, core** | Part | No | No | No | Part | No | No | No | No | None | Mixed; several are ad-free |
| **FullTrack AI** (global; pros to clubs) | Part (Fulltrack Match) | ? | n/a | No | Auto-clipped ball-by-ball video | No | Part | **Yes** (pitch map, speed, swing, spin, DRS) | No | Yes (Coach, Coach+) | No | Phone plus tripod behind the stumps; records on iPhone/iPad | No (paid tiers, metered deliveries) |
| **Matcha** (Singapore, India) | No | ? | n/a | No | 4-second auto clips | No | No | Yes (speed, trajectory, spin) | Part (bowling mechanics; batting balance) | Yes (Coach tier) | No | Phone plus tripod | No (metered deliveries) |
| **CricVision** (academies) | No | ? | n/a | No | No | Academy admin | No | Part (claims ball path and speed) | Yes (claims bat path, head, footwork) | Yes, white-label | No | Phone | No (academy subscription) |
| **PitchVision** (academies) | No | n/a | n/a | No | No | No | No | Yes | No | Yes | No | **Two cameras, sensor, laptop** | n/a |
| **StanceBeam** (India) | No | n/a | n/a | No | 4-second swing clips | No | No | No | Bat swing metrics from a sensor | Yes (Premium coach) | No | **Bat sensor** (₹5,299) | No |
| **OnForm** (generic video coaching) | No | n/a | n/a | No | No | No | No | No | Manual (slow-mo, drawing, side by side) | **Yes, core** | No | None | No |
| **Crick Routes today** | Yes (event-sourced) | Yes (local-first) | Part (undo only) | Part (view-only snapshot; Firebase live planned) | No | Part (teams) | Yes | Simulated | Simulated (real pose next) | No | **Part** (video player linked to analysis, m12) | None | **No** |

Where the gap is: every column to the right of "Career stats" is split across different apps. **No product found does scoring, career stats and technique video in one profile.**

---

## 4. Common complaints and unmet needs

| # | Complaint theme | Who says it | Evidence | What it means for us |
|---|---|---|---|---|
| C1 | **Too many ads; basic personal stats behind a paywall** | CricHeroes users (P1, P5) | Review analysis names ads and paywalled stats as top complaints; one reviewer calls it "Adheroes not cricheroes" ([mwm.ai](https://mwm.ai/apps/cricheroes-cricket-scoring-app/1222844050), [justuseapp](https://justuseapp.com/en/app/1222844050/cricheroes-cricket-scoring-app/reviews)); a vendor rival builds its pitch on "no ads, no login" ([Gully Crix](https://www.gullycrix.com/best-cricket-scoring-app)) | Keep personal stats free and ad-free, and say so loudly |
| C2 | **Paying twice**: stream, then highlights, then Pro doesn't include them | CricHeroes users | App Store review and blog comments ([App Store CA](https://apps.apple.com/ca/app/cricheroes-cricket-scoring-app/id1222844050?see-all=reviews), [CricHeroes blog](https://blog.cricheroes.com/why-ai-highlights-are-a-paid-feature-on-cricheroes/)) | Don't stack micro-payments; one clear plan |
| C3 | **Lost or deleted matches; no auto-save; blank overs after sync** | Play-Cricket Scorer and CricHeroes users (P5) | [Play-Cricket Scorer App Store](https://apps.apple.com/gb/app/play-cricket-scorer/id1213190783), [CricHeroes App Store CA](https://apps.apple.com/ca/app/cricheroes-cricket-scoring-app/id1222844050?see-all=reviews) | Our event log is a natural "never lose a ball" story; add backup and export |
| C4 | **Hard to fix mistakes** (wrong bowler for an over, wicket undo after play moves on, post-match player fixes) | CricClubs, Play-Cricket, CricHeroes users | [justuseapp CricClubs](https://justuseapp.com/en/app/978682715/cricclubs/reviews), [Play-Cricket Scorer](https://apps.apple.com/gb/app/play-cricket-scorer/id1213190783), [CricHeroes CA](https://apps.apple.com/ca/app/cricheroes-cricket-scoring-app/id1222844050?see-all=reviews) | Edit any past ball in the event log and replay it; the engine is built for this |
| C5 | **Crashes, slow loads, logouts mid-scoring, Wi-Fi-only behaviour** | CricClubs users; Stumps (freezes, heat) | [justuseapp CricClubs](https://justuseapp.com/en/app/978682715/cricclubs/reviews), [Stumps App Store](https://apps.apple.com/us/app/stumps-the-cricket-scorer/id1487782108) | Scoring must never depend on a session or network |
| C6 | **Live scores stall; fans must refresh; login loops** | PlayCricket (AU) users (P6) | [PlayCricket App Store AU](https://apps.apple.com/au/app/playcricket/id446007847) | Live following has to be dependable and needs no login to watch |
| C7 | **Stats gaps after platform changes** (no season leaderboards or averages) | Australian clubs moving to PlayHQ | [Cricket Australia current issues](https://playcricketsupport.cricket.com.au/hc/en-us/p/CA_Current_Issues_Systems), [NZ Herald](https://www.nzherald.co.nz/sport/community-cricket-lashes-out-over-nz-crickets-new-scoring-system/SA23CV75YLUURCZQA2QZECONA4/) | Personal career stats that the player owns are a selling point; import and export matter |
| C8 | **Fake or illogical matches; people added to teams without consent; duplicate grounds and players** | CricHeroes users | [App Store IN](https://apps.apple.com/in/app/cricheroes-cricket-scoring-app/id1222844050), [App Store CA](https://apps.apple.com/ca/app/cricheroes-cricket-scoring-app/id1222844050?see-all=reviews) | Consent before stats count; verified matches; merge duplicates |
| C9 | **Ball-tracking is metered and pricey for casual players** (75 free deliveries a month; 300 on the cheap tier goes in under an hour of nets) | FullTrack users (P1, P2) | [FullTrack App Store US](https://apps.apple.com/us/app/fulltrack-ai/id1568524044), [mwm.ai FullTrack](https://mwm.ai/apps/fulltrack-ai/1568524044) | On-device analysis has no per-delivery server cost, so we can offer unlimited deliveries |
| C10 | **Accuracy doubts** (speed readings vary; a study found FullTrack overestimates speed versus a radar gun, though line and length agreed well with 3D capture) | FullTrack users; sports-science papers | [App Store UK](https://apps.apple.com/gb/app/fulltrack-ai/id1568524044), [SAGE study](https://journals.sagepub.com/doi/full/10.1177/17479541241284714), [T&F study](https://www.tandfonline.com/doi/full/10.1080/14763141.2024.2381108) | Our "honest analytics with confidence" rule is a real differentiator; never show uncalibrated speed |
| C11 | **Can't delete my account / data-security worries** | CricHeroes users; parents (P3) | [justuseapp CricHeroes](https://justuseapp.com/en/app/1222844050/cricheroes-cricket-scoring-app/reviews), [App Store CA](https://apps.apple.com/ca/app/cricheroes-cricket-scoring-app/id1222844050?see-all=reviews) | One-tap delete and export; on-device video by default |
| C12 | **Shot-placement friction** (an extra Done tap after every run; a wagon wheel that handles left-handers badly; a manual RH/LH toggle) *(added 2026-10-13)* | Play-Cricket Scorer users (P5) | [Play-Cricket Scorer App Store GB](https://apps.apple.com/gb/app/play-cricket-scorer/id1213190783); ECB help text on the wagon-wheel flow (page blocked direct fetching; see [teardown §2.2](COMPETITOR_TEARDOWN.md#22-ecb-play-cricket-scorer-phonetablet-and-pcs-pro-windows)) | One-tap placement that closes itself, auto-skip, automatic mirroring for left-handers |
| C13 | **Analytics overwhelm new users; the new UI's fonts are too big, or there is no text-size control** *(added 2026-10-13)* | CricHeroes and ESPNcricinfo users | [CricHeroes App Store IN](https://apps.apple.com/in/app/cricheroes-cricket-scoring-app/id1222844050), [mwm.ai CricHeroes](https://mwm.ai/apps/cricheroes-cricket-scoring-app/1222844050), [Cricinfo App Store](https://apps.apple.com/app/417408017) | One insight at a time with a text equivalent; respect Dynamic Type rather than fixed sizes |

**Unmet needs (no competitor found meeting them)**
1. Technique video joined to match outcomes ("how you get out" plus the clip evidence).
2. Unlimited free technique analysis on a normal phone with no hardware (competitors meter it or need sensors or cameras).
3. A junior-safe mode: parental consent, private-by-default video, and delete on request (ECB guidance and India's DPDP both point here).
4. A parent-friendly progress story that combines nets, drills and matches.

---

## 5. Gaps Crick Routes can own

| Gap | Why we can win it | Evidence it's open |
|---|---|---|
| **G1. Technique ↔ match in one profile** | We already have both halves: event-sourced scoring with shot placement, and video analysis with a Review Deck, in one app and one player model. | No app in the matrix links the two. |
| **G2. Honest analytics** | House rules already require sample sizes, confidence and "not measurable" rather than guesses, and no single overall score. | Accuracy complaints and studies on the market leader (C10). |
| **G3. On-device pose, no metering, private by default** | Apple Vision body pose runs on the phone, so there's no per-delivery cloud cost and video doesn't leave the device unless the user shares it. | FullTrack gives 75 free deliveries a month, Matcha 100 (C9); parents' privacy worries (C11). |
| **G4. Scoring you can trust** | The event log gives full undo, replay and audit, and local-first means it works offline. | C3, C4, C5 are the loudest scoring complaints. |
| **G5. Clean, no-ads free tier** | We're early and can set that expectation from day one. | C1 is the most common complaint about the market leader. |

What we should **not** try to own yet: league administration (CricClubs and CricHeroes are deep here), live streaming (heavy on bandwidth and cost), and pro-grade ball tracking (FullTrack has years of lead and research validation).

---

## 6. Prioritised backlog

**Scoring:** Impact 1–5 (how many target users it helps, and how much). Effort 1–5 (5 = several weeks or a new platform). **Priority = Impact × (6 − Effort)**, so 25 is best.
"Strategic" marks items that score low only because they're big, but that define the product.

### 6a. Candidate ideas from NEXT.md §4: validated or rejected

| Idea | Verdict | Why | Impact | Effort | Priority |
|---|---|---|---|---|---|
| **Technique ↔ match insight** | **Validate: core (strategic)** | The only gap nobody fills (G1). It depends on the real pose engine (stream N) and enough matches, so ship it in stages: first a manual "dismissal log + linked net clip", then automated patterns with confidence labels. | 5 | 4 | 10 |
| **Coach review links** | **Validate** | Coaches already pay for this (OnForm, StanceBeam Premium, CricVision). A share link to one clip with voice or text feedback, which works without the coach installing the app. | 4 | 3 | 12 |
| **Drill streaks and reminders** | **Validate (juniors)** | Cheap, and it helps juniors and parents keep practising. Keep it gentle: no guilt notifications for kids. | 3 | 2 | 12 |
| **Live Activity / Dynamic Island** | **Validate, but it's table stakes** | CricHeroes has had it since 2023 (matches under 30 overs). Build it straight after live following (stream M). It won't make us stand out. | 3 | 2 | 12 |
| **Auto highlight reel** | **Validate later** | CricHeroes charges for it and it needs a live stream. Our version would cut from the user's own recorded clips, matched to scored events, on the device, for free. Needs video timestamps aligned to balls. | 4 | 4 | 8 |
| **Home Screen widgets** | **Low priority** | Nice to have, and no complaint asks for it. Do it after Live Activity, reusing the same data. | 2 | 2 | 8 |
| **Voice scoring** | **Experiment only** | No competitor found offers voice *input* for scoring; they only have voice *commentary* output (Stumps, CricRun). Risks: noisy grounds, accents and Hinglish, and wrong entries. Prototype with Apple's on-device speech, keep a confirm step, then test with 3–5 scorers before committing. | 3 | 3 | 9 |
| **Apple Watch scoring** | **Reject for now** | Plenty of cheap umpire-counter watch apps already exist, and CricHeroes' watch app is for viewing. Low demand signal and small audience; revisit as an umpire ball-counter that syncs to the scorer. | 2 | 3 | 6 |

### 6b. Full backlog (candidates plus new items), ranked

| Rank | Item | Use case | Persona | Evidence | I | E | P |
|---|---|---|---|---|---|---|---|
| 1 | **No-ads promise and free personal stats forever** (a product and pricing rule, stated on the paywall and store page) | "I can always see my own runs and averages, free, without ads." | P1, P2, P3 | C1 | 5 | 1 | **25** |
| 2 | **Edit any past ball** (change bowler for an over, fix a dismissal, swap a player after the match), with the change log visible | Scorer notices in the 14th over that overs 6–8 went to the wrong bowler, and fixes it in one screen. | P5, P1 | C4 | 5 | 2 | **20** |
| 3 | **Never lose a match**: automatic local backups, a crash-safe event journal, and export to PDF or CSV scorecard | Phone dies at the innings break; the match is intact on relaunch, and the scorer exports the card for the league. | P5 | C3, C5, C7 | 5 | 2 | **20** |
| 4 | **Share cards**: scorecard, innings and "best knock" images sized for WhatsApp and Instagram | Arjun posts his 62* card to the team WhatsApp group straight after the match. | P1, P6 | Stumps exports image cards; sharing drives growth | 4 | 1 | **20** |
| 5 | **Consent and junior-safe mode**: players accept before they're added to a team; parental consent for under-18 video; private video by default; delete on request | Priya approves Kabir's profile; his net videos stay on the device unless she shares them. | P3, P4 | C8, C11; DPDP; ECB guidance | 4 | 2 | **16** |
| 6 | **Box cricket and house-rule formats** (last man standing, custom balls per over, overs per bowler, runs for walls or roof, short formats) | Office team scores a 6-over turf match with their own rules and still gets career stats. | P1, P5 (India) | Box cricket growth; Gully Crix offers built-in house rules. The engine supports balls per over but no house rules today. | 4 | 2 | **16** |
| 7 | **Live following that just works** (Firebase listeners) with a **no-install web link** for fans | Kabir's grandparents in Leeds open a link and watch his U14 match ball by ball. | P6, P3 | C6; stream M already planned | 5 | 3 | **15** |
| 8 | **Honest-metric guardrails in the UI**: confidence badge on every number; no speed or pitch-map number without calibration | Tom sees "head stability: medium confidence, 18 balls", not a fake precise score. | P2, P4 | C10 | 3 | 1 | **15** |
| 9 | **Coach review links** (from 6a) | Rahul records a voice note on one of Kabir's clips; Priya and Kabir get it in the app. | P4, P3 | OnForm, StanceBeam and CricVision coach tiers | 4 | 3 | 12 |
| 10 | **Parent progress report** (monthly: matches, nets, drills done, one thing improving, with confidence) | Priya gets a one-page report she actually understands. | P3, P4 | Indian academy apps sell parent reports ([SportStr](https://www.sportstr.co/cricket-academy-management-software/), [Athlory](https://myathlory.com/)) | 4 | 3 | 12 |
| 11 | **Drill streaks and reminders** (from 6a) | Kabir keeps a 5-day drill streak before trials. | P3, P1 | — | 3 | 2 | 12 |
| 12 | **Live Activity / Dynamic Island** (from 6a, after item 7) | Teammate at work sees the chase on the lock screen. | P6 | CricHeroes parity | 3 | 2 | 12 |
| 13 | **Import my old stats** from a user-supplied CSV or scorecard (never by scraping other apps) | Tom brings five seasons of Play-Cricket stats with him. | P2, P1 | C7; lowers switching cost | 4 | 3 | 12 |
| 14 | **Unlimited on-device pose net sessions** (stream N phase 1) | Arjun films 120 balls at nets, free, and gets stride, head and balance trends. | P1, P2, P3 | C9; G3 | 5 | 4 | 10 (strategic) |
| 15 | **Technique ↔ match insight** (from 6a) | "7 of your last 10 dismissals were caught behind or in the slips to full balls outside off; here are 3 net clips where your head falls across." | P1, P2, P4 | G1 | 5 | 4 | 10 (strategic) |
| 16 | **Verified matches and duplicate-player merge** (both captains confirm; merge "Arjun K" and "Arjun Kumar") | League stats stay clean; leaderboards are trusted. | P5, P1 | C8 | 3 | 3 | 9 |
| 17 | **Voice scoring experiment** (from 6a) | Umpire says "four", the scorer's phone asks to confirm. | P5 | No competitor offers it | 3 | 3 | 9 |
| 18 | **Auto highlight reel** from own clips plus scored events (from 6a) | Arjun gets a 40-second reel of his boundaries without live streaming. | P1, P6 | CricHeroes charges for it (C2) | 4 | 4 | 8 |
| 19 | **Coach or academy squad dashboard** (many players, drill assignment, bulk review) | Rahul reviews 12 players' flagged clips in 10 minutes. | P4 | CricVision, Matcha Coach, OnForm | 4 | 4 | 8 |
| 20 | **Home Screen widgets** (from 6a) | Latest session and next match on the home screen. | P1 | — | 2 | 2 | 8 |
| 21 | **League admin** (fixtures, points table, NRR) | Organiser runs a season. | P5 | CricClubs and CricHeroes are strong here | 3 | 4 | 6 |
| 22 | **DLS for rain-shortened games** | UK Saturday league game cut by rain. | P2, P5 (UK) | Play-Cricket Scorer and PCS Pro have it; **check the licensing terms first** | 2 | 3 | 6 |
| 23 | **Apple Watch umpire counter** (from 6a) | Umpire counts balls on the wrist, synced to the scorer. | P5 | Many existing counter apps | 2 | 3 | 6 |
| 24 | **Android app** | Most Indian players are on Android (market share **not checked in this research**). | All (India) | Already planned | 5 | 5 | 5 (strategic) |

**Suggested order for stream O and friends**
- **Now (quick trust wins, stream O):** 1, 2, 3, 4, 8, then 5 and 6.
- **With stream M (Firebase):** 7, then 12 and 9; 13 once export (3) and consent (5) exist.
- **With stream N (pose):** 14, then 15 (staged), 10, then 18 and 19.
- **Later or only if demand shows up:** 11, 16, 17, 20, 21, 22, 23.
- **Android (24)** is strategic for India and is scheduled separately.
- Also fold in the known small gaps from NEXT.md §4 (Review Deck at the largest text size, changing the batter after an analysis, VoiceOver, dense team QR, the metrics config being loaded twice, chart x-axes using even spacing). They're hygiene, not market-driven, and cheap.

---

## 7. Pricing and monetisation

### What competitors charge (seen 2026-09-30 unless stated)

| Product | Price | Region / store | Notes |
|---|---|---|---|
| CricHeroes Pro | ₹399 per year (also ₹199 for 90 days; a ₹200 one-year offer; a ₹999 "Monthly" item) | App Store **India** | Extras: player highlight ₹29, match highlight ₹49, live stream ₹99 (1st match) to ₹199 (full 50-over match) |
| CricHeroes Pro | US$24.99 per year, US$9.99 monthly, Pro Infinity US$69.99 | App Store **US** | Extras: player highlight US$3.00, live stream US$2.49–4.99 |
| FullTrack AI | Individual £16.99 and £59.99 to £107.99; Individual + Yearly £300; Coach+ £149; Coach £359.99; Club £79.99 and £719.99 | App Store **UK** | Store items don't state periods, so the monthly-vs-yearly split is **unverified**. The free tier is 75 deliveries a month and the cheapest paid tier 300 (from reviews). |
| FullTrack AI | Individual US$19.99 to US$300/yr; Coach+ US$149; Coach US$479.99 | App Store **US** | Same caveat on periods |
| Matcha | Free (100 deliveries/month); Individual S$10/month (500); Coach S$90/month (5,000, up to 10 trainees); Enterprise S$600+/month | Vendor site, **SGD** | Metered by deliveries |
| CricVision | Basic US$199/month (3 coaches, 30 players); Pro US$399/month (5 coaches, 75 players) | Vendor site, **USD** | White-label for academies |
| OnForm (generic coaching video) | Coach US$19.99, 39.99 or 59.99/month; athlete US$9.99 or 14.99/month (yearly US$99.99 or 149.99) | Vendor site, **USD** | Athletes are free when their coach is on Standard or Pro |
| StanceBeam Striker | ₹5,299 one-time, no subscription | Vendor site, **India** | Needs the bat-sensor hardware |
| PitchVision | Hardware kits about ₹3.5–6.5 lakh (from an older news article); one academy resells online analysis at A$5 a week | **India / Australia** | **Unverified and possibly outdated**: pitchvision.com did not resolve during research |
| CricClubs | Free tier; paid "from US$1 per player per month" | Aggregator listing | **Unverified**: the vendor pricing page blocked access |
| Play-Cricket Scorer / PCS Pro | Free (ECB-funded) | **UK** | Hard to compete on price for UK club scoring |
| Stumps | Free, no in-app purchases listed | App Store **US** | — |

### Options for Crick Routes

| Option | Fit | Notes |
|---|---|---|
| **A. Free core, no ads** (scoring, career stats, basic pose analysis with no limits, sharing) | **Recommended** | Answers complaint C1 and keeps the growth loop (spectators, teammates) open. On-device analysis keeps our cost per user near zero. |
| **B. Player "Pro" subscription** | **Recommended, priced regionally** | Covers technique ↔ match insights, full history and trends, the highlight reel and advanced drills. Price anchors: CricHeroes ₹399/yr (India), US$24.99/yr (US), FullTrack from about £17 (UK). A proposal to test, not a decision: **₹499/yr in India and about £/US$/A$ 4.99/month or 39.99/yr in the UK, US and AU.** One plan, no stacked micro-payments (C2). |
| **C. Coach / academy seats** | **Recommended (later, after items 9, 10, 19)** | Anchors: OnForm US$19.99–59.99 per coach per month; CricVision US$199–399/month; Matcha S$90/month. Charge per coach with players free (the OnForm model), since parents are wary of paying twice. |
| **D. Family plan** | Worth testing | One parent account covering 2–3 junior profiles, with the consent flow built in (item 5). |
| **E. Pay-per-event** (per highlight, per stream) | **Avoid** | It's exactly what CricHeroes users complain about (C2). |
| **F. Ads** | **Avoid** | The top complaint in the category (C1). |
| **G. League / organiser plan** | Later | Only if we build league admin (item 22). CricClubs and CricHeroes are entrenched. |
| **H. Hardware or brand partnerships** (bat sensors, academies, turf operators in India) | Opportunistic | A turf-operator partnership could seed box-cricket users (item 6). |

---

## 8. Sources

All accessed 2026-09-30. Sources for the 2026-10-13 update (accessed that day) are listed in [COMPETITOR_TEARDOWN.md](COMPETITOR_TEARDOWN.md#sources).

**Scoring apps**
- CricHeroes: [App Store India](https://apps.apple.com/in/app/cricheroes-cricket-scoring-app/id1222844050) · [App Store US](https://apps.apple.com/us/app/cricheroes-cricket-scoring-app/id1222844050) · [App Store Canada reviews](https://apps.apple.com/ca/app/cricheroes-cricket-scoring-app/id1222844050?see-all=reviews) · [What is CricHeroes PRO (blog, Jan 2025)](https://blog.cricheroes.com/what-is-cricheroes-pro/) · [$1M funding post (Aug 2024)](https://blog.cricheroes.com/cricheroes-raises-1m-for-global-expansion/) · [Why AI highlights are paid](https://blog.cricheroes.com/why-ai-highlights-are-a-paid-feature-on-cricheroes/) · [AI-powered highlights](https://blog.cricheroes.com/ai-powered-cricket-highlights/) · [Live Activities (Oct 2023)](https://blog.cricheroes.com/cricheroes-dynamic-live-scores-keeping-you-in-the-game-anywhere-anytime/) · [Watch app](https://blog.cricheroes.com/cricheroes-watch-app-for-apple-watch/) · [Live stream](https://cricheroes.com/live-stream-page) · [CricHeroes vs CricClubs (vendor-written)](https://blog.cricheroes.com/cricheroes-vs-cricclubs/) · [Adapty paywall library](https://adapty.io/paywall-library/cricheroes-cricket-scoring-app/) · [mwm.ai review analysis](https://mwm.ai/apps/cricheroes-cricket-scoring-app/1222844050) · [justuseapp reviews](https://justuseapp.com/en/app/1222844050/cricheroes-cricket-scoring-app/reviews)
- CricClubs: [Features](https://cricclubs.com/features.do) · [League management](https://cricclubs.com/leagueManagement.do) · [justuseapp reviews](https://justuseapp.com/en/app/978682715/cricclubs/reviews) · [FitGap listing (pricing claim)](https://us.fitgap.com/products/032790/cricclubs) · [G2 listing](https://www.g2.com/products/cricclubs/reviews)
- Stumps: [Features](https://stumpsapp.com/features) · [App Store US](https://apps.apple.com/us/app/stumps-the-cricket-scorer/id1487782108)
- ECB Play-Cricket: [Play-Cricket Scorer, App Store UK](https://apps.apple.com/gb/app/play-cricket-scorer/id1213190783) · [ECB: scoring goes digital](https://www.ecb.co.uk/news/349407) · [PCS Pro features](https://slhcc.play-cricket.com/features-playcricketscorerpro)
- Australia: [PlayCricket, App Store AU](https://apps.apple.com/au/app/playcricket/id446007847) · [CA current issues](https://playcricketsupport.cricket.com.au/hc/en-us/p/CA_Current_Issues_Systems) · [NZ Herald on PlayHQ](https://www.nzherald.co.nz/sport/community-cricket-lashes-out-over-nz-crickets-new-scoring-system/SA23CV75YLUURCZQA2QZECONA4/)
- Simple scorers: [CricScorer (Google Play)](https://play.google.com/store/apps/details?id=com.g12.cric.scorer&hl=en-US) · [Offline Cricket ScoreBook](https://apps.apple.com/in/app/offline-cricket-scorebook/id6757622243) · [CricScore](https://apps.apple.com/us/app/cricscore-cricket-scoring-app/id1589666513) · [Gully Crix comparison (vendor-written)](https://www.gullycrix.com/best-cricket-scoring-app) · [CricRun Counter, voice score](https://play.google.com/store/apps/details?id=com.cricrun.counter)
- Watch counters: [My Cricket Umpire Counter](https://apps.apple.com/us/app/my-cricket-umpire-counter/id1493331930) · [Cric Counter](https://apps.apple.com/us/app/cric-counter/id1069117271)

**Ball-tracking, AI and coaching**
- FullTrack AI: [Site](https://www.fulltrack.ai/) · [Pricing page](https://www.fulltrack.ai/pricing) · [FAQ](https://www.fulltrack.ai/faq) · [App Store US](https://apps.apple.com/us/app/fulltrack-ai/id1568524044) · [App Store UK](https://apps.apple.com/gb/app/fulltrack-ai/id1568524044) · [mwm.ai](https://mwm.ai/apps/fulltrack-ai/1568524044) · [Wisden (Oct 2024)](https://www.wisden.com/cricket-news/curious-about-ai-in-cricket-coaching) · [Speed vs radar study (SAGE)](https://journals.sagepub.com/doi/full/10.1177/17479541241284714) · [Line and length vs 3D study (T&F)](https://www.tandfonline.com/doi/full/10.1080/14763141.2024.2381108)
- [Matcha](https://matchasports.ai/) · [CricVision](https://cricvision.ai/) · [CricketCoach.ai](https://cricketcoach.ai/)
- PitchVision: [Digit feature](https://www.digit.in/features/general/sports-tech-meet-pitchvision-your-techie-cricket-coach-29540.html) · [The Hills Cricket Academy](https://www.thehillscricketacademy.com.au/PitchVision)
- StanceBeam: [Coaching app](https://www.stancebeam.com/stancebeam-cricket-coaching-app) · [Striker sensor](https://www.stancebeam.com/striker-cricket-bat-sensor) · [App Store US](https://apps.apple.com/us/app/stancebeam/id1435907313)
- OnForm: [Pricing](https://onform.com/pricing/)
- Academy software (India): [SportStr](https://www.sportstr.co/cricket-academy-management-software/) · [Athlory](https://myathlory.com/) · [Spyn Pro](https://pro.spyn.co/cricket-academy-app/)

**Market and regulation**
- [Cricket Yorkshire on ECB strategy 2025–28](https://cricketyorkshire.com/how-does-the-new-ecb-strategy-for-2025-to-2028-affect-recreational-cricket/) · [Tribune India: Cricket Australia census 2024-25](https://www.tribuneindia.com/news/australia/cricket-australia-reports-south-asian-cricket-participation-surpasses-target-two-years-early) · [cricket.com.au census](https://www.cricket.com.au/news/3646243/cricket-census-reveals-cricket-participation-continues-to-grow) · [Morgan Lewis on US cricket](https://www.morganlewis.com/pubs/2025/05/antitrust-considerations-amid-the-rapid-expansion-of-cricket-in-the-us) · [Tribune: box cricket in urban India](https://www.tribuneindia.com/news/delhi/no-grounds-no-problem-box-cricket-redefines-game-for-urban-india/)
- [MediaNama: DPDP draft rules and children (Jan 2025)](https://www.medianama.com/2025/01/223-data-protection-rules-2025-children-data-india/) · [MediaNama: final DPDP Rules (Nov 2025)](https://www.medianama.com/2025/11/223-dpdp-rules-real-time-child-tracking-without-consent/) · [ECB photo, video and live-streaming guidance](https://play-cricket.ecb.co.uk/hc/en-us/article_attachments/20584654975901) · [Liverpool CC: ECB filming guidelines](https://www.liverpoolcricketclub.co.uk/membership/club-rules-policies/ecb-photography-filming-and-social-media-broadcast-guidelines/)

---

### Next research step (recommended)
Desk research can't replace talking to users. Before building items 14–15, run **8–10 short interviews** (3 Indian club or turf batters, 2 UK club batters, 2 academy coaches, 2 parents) and a **5-question in-app survey** once Firebase is live. Check three things: whether technique ↔ match insight is the top pull; willingness to pay at ₹499/yr and £4.99/month; and whether parents accept on-device video.
