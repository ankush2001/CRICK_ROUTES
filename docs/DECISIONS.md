# Decisions log

Decisions by the owners' board (Aria, Dev, Maya) and the founder. See [COMPANY.md](COMPANY.md) for how votes work.
Newest first. Votes: ✅ approve · 🔁 change · ❌ reject · ⛔ veto.

| Date | Decision | Aria | Dev | Maya | Founder | Notes |
|---|---|---|---|---|---|---|
| 2026-10-02 | D1: build the pitch map (length first, then line) before ball speed | — | — | — | ✅ | docs/BALL_TRACKING.md §10. Speed waits for a tall stand and a radar session |
| 2026-10-02 | D7: ball tracking runs after recording, on the phone, not live | — | — | — | ✅ | docs/BALL_TRACKING.md §10 |
| 2026-10-02 | Ball-tracking research merged (PR #23: BALL_TRACKING.md, HOW_TO_RECORD.md) | — | — | — | — | Docs only; recorded here as merged. Its §10 decisions D2–D6 and D8 are still open (D8 partly done: contract 1.2 in the length PR) |
| 2026-10-01 | Live-follow link: scorers as well as the owner may turn it on or off (still at most 7 days) | — | — | — | ✅ | PR #19 rules as built by Leo |
| 2026-10-01 | Deleting synced data: event documents are cleaned up by a free admin script the founder runs (option a), not a Blaze Cloud Function | — | — | — | ✅ | See docs/FIREBASE.md, "Deleting synced data" |
| 2026-10-01 | Share cards show every player by initials until junior-safe mode (#9) records ages and consent (option a); PDF/CSV exports to follow the same rule | — | — | — | ✅ | PR #20; follow-up: same rule for text/PDF/CSV exports |
| 2026-10-01 | On-device (beta) is the default engine for the user's own videos on a real iPhone; simulated stays for the simulator and tests | — | — | — | ✅ | The simulated engine showed 23 example balls for a 6-ball net video (ses_1790779986_fb09), which misled the founder |
| 2026-09-30 | **Cycle 1 plan**: lane A = Quinn finishes K, then Ravi's pose phase 1. Lane B in order: #10 badge (Mei) → #4 edit any ball (Omar) → #5 never lose a match (Omar) → #14 share cards + export (Priya) → #19 "Why I got out" (Theo) → #13 promise screen (Mei, Lena). Firebase (Zara, Leo) takes lane B's next slot when the plist arrives. | ✅ Trust wins first, then our unique hook | ✅ Max 2 agents, one simulator lock; each item is 1 PR with tests | ✅ Badge lands before real pose numbers | ✅ | Details in IDEAS.md → Cycle 1. Founder approved the plan and started Ravi and Mei; #13 still needs its own yes |
| 2026-09-30 | Idea #1: evaluation set + "How accurate is this?" card | ✅ Answers accuracy doubts (C10) | ✅ Local `make eval`; clips stay out of git | ✅ Show "based on N labelled clips"; below the bar = not measurable | ✅ | Cycle 2. Founder yes (2026-09-30): use the founder's own net clips; labelled, kept outside git |
| 2026-09-30 | Idea #2: consent-to-contribute + licence register | ✅ Starts the data flywheel legally | ✅ Consent flag only; no upload until Firebase Storage | ✅ Off by default; under-18s need a parent; withdraw anytime | pending | Cycle 2. Founder yes before any real collection |
| 2026-09-30 | Idea #3: shot classifier from pose | ✅ Core to the product | 🔁 No labelled data yet | 🔁 Only after the licence register; "not sure" below threshold | pending | Needs changes: revisit after #1 and #2 |
| 2026-09-30 | Idea #4: edit any past ball (+ #16 fuzz tests) | ✅ Top scoring complaint (C4) | ✅ Correction events, never rewrite history; fuzz tests gate merge | ✅ Change log visible to everyone in the match | pending | Cycle 1, Omar |
| 2026-09-30 | Idea #5: never lose a match (+ #17 relaunch test) | ✅ C3, C5, C7 | ✅ Journal per ball; export with ImageRenderer/PDFKit, no new deps | ✅ Export hides junior contact details | pending | Cycle 1, Omar; export by Priya |
| 2026-09-30 | Idea #6: box cricket and house rules | ✅ Fits India turf growth | ✅ Additive contract change + new golden fixtures | ✅ House-rule stats kept apart from career averages | pending | Cycle 2 |
| 2026-09-30 | Idea #7: no-install live-follow web link | ✅ C6; strongest growth loop | ✅ Firebase Hosting on Spark, read-only rules | 🔁 Unlisted, expiring link; juniors shown by initials | ✅ | Part of stream M. Founder yes (2026-09-30) with the proposed defaults: unlisted link, expires, juniors by initials only |
| 2026-09-30 | Idea #8: Live Activity for followers via push | 🔁 Parity only; do a scorer-only version later | ❌ Remote updates need APNs, so a paid Apple account | ✅ No concerns | pending | Rejected for now (1/3). Revisit after #7 or a paid account |
| 2026-09-30 | Idea #9: consent and junior-safe mode | ✅ Our trust story for parents | 🔁 Split: local part (private video, delete, parent gate) now; claim-profile after M | ✅ Parent consent must be verifiable before DPDP (about mid-2027) | pending | Approved 2/3 with Dev's split. Cycle 2 |
| 2026-09-30 | Idea #10: confidence badge everywhere | ✅ Makes honesty visible | ✅ One component in CRDesign | ✅ No bare number for any measured metric | pending | Cycle 1, Mei |
| 2026-09-30 | Idea #11: outdoor scoring mode | 🔁 No direct evidence; ask scorers first | ✅ Small and self-contained | ✅ Contrast and bigger targets help everyone | pending | Approved 2/3, low priority. Cycle 2+ |
| 2026-09-30 | Idea #12: small-gaps sweep | ✅ Cheap hygiene | ✅ One PR per gap | ✅ Accessibility fixes | pending | Cycle 2, Ivy |
| 2026-09-30 | Idea #13: no-ads promise + free personal stats forever | ✅ Number one complaint (C1); priority 25 | ✅ Copy and one screen | ✅ Must be true: no ad or tracking SDKs | ✅ | Cycle 1. Founder yes (2026-09-30) to the promise: no ads, own stats free forever. Store copy is still drafted only; publishing needs its own yes |
| 2026-09-30 | Idea #14: share cards | ✅ Growth loop | ✅ ImageRenderer, no new deps | ✅ User-initiated only; no junior photos | pending | Cycle 1, Priya |
| 2026-09-30 | Idea #15: public player pages for search engines | 🔁 Growth later, with consent | ✅ Buildable on Hosting | ⛔ Veto: publishes players' and juniors' stats without consent (C8, DPDP) | pending | Rejected (Maya veto) |
| 2026-09-30 | Idea #18: pose accuracy check in CI on real clips | 🔁 Useful, but not now | ❌ About 200 CI minutes a month; video bloats the repo | ⛔ Veto: real people's video in git | pending | Rejected. Local `make eval` goes into #1 instead |
| 2026-09-30 | Idea #19: "Why I got out": dismissal evidence (stage 1) | ✅ Gap G1, our unique hook | ✅ Link records in the local store; no engine change | ✅ Manual links and counts only; no automated cause claims | pending | Cycle 1, Theo |
| 2026-09-30 | Idea #20: match-to-nets plan | ✅ Turns a match into one thing to fix | ✅ After #19 | 🔁 Counts with sample size only; never "always" or predictions | pending | Approved 2/3 with Maya's wording rule. Cycle 2 |
| 2026-09-30 | Idea #21: own-clip highlight reel | 🔁 After pose and #19 | 🔁 Needs clip-to-ball time sync; effort 4 | ✅ Private by default | pending | Needs changes: later cycle |
| 2026-09-30 | Merge the market analysis (PR #9) | — | — | — | ✅ | Docs only; CI green |
| 2026-09-30 | Backend is Firebase with Google and phone sign-in | — | — | — | ✅ | See NEXT.md §2 |
| 2026-09-30 | Train only on data we have rights to; no scraping | — | — | — | ✅ | See NEXT.md §3 guardrails |
