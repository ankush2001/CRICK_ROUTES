# Next: plan for the new chat (from 2026-09-30)

The user's direction on 2026-09-30:
- **Backend: Firebase**, with **Google sign-in** (plus phone-number login);
- **real batting analysis with AI**, using data gathered to train our own models;
- a standing **improvement / uniqueness / UI team**;
- a **market-analysis team** to decide which needs and use cases to add.

Read [HANDOFF.md](HANDOFF.md) first. Same workflow: an agent per stream in its own git worktree → PR → CI green → merge by hand → tag → `make run-device` for the user's iPhone.

## ⏸ Paused on 2026-10-03: resume here
**On main and on the founder's iPhone (tag m23):** app tests (m16), pose engine and confidence badges (m17), edit any past ball (m18), Firebase foundation (m19), never lose a match (m20), on-device engine by default plus cloud sync, live following and share cards (m21), keep your videos plus the speed prototype (m22), "Why I got out" (m23). Also merged: ball-tracking research (#23), marketing drafts (#25).

**Open PRs waiting on the founder (nothing merges without a yes):**
- **#26** Design brainstorm: 4 app icons, 3 opening-screen concepts. Mei recommends icon 2 "The Strip" and opening C "Thumb-first" (following light/dark mode). Founder to pick, and the DECISIONS row recording the name "Crick Routes" is in this PR.
- **#27** How to record (goal picker, setup card, checklist, live chips), the "Our promise" screen and honest "Analyse on this phone" wording. Needs the founder's yes on the promise wording in `marketing/promise.md` before merging.
- **#28** Ball tracking foundation and pitch-map length (Ravi, Kenji): the Swift tracker matches the Python prototype on the founder's clip (same 7 balls), and contract 1.2 adds `ball.lengthM`. It may conflict with #27 in `AppEnvironment.swift`. Dev and Maya need to approve contract 1.2. Length isn't shown in the app until a tap-calibration screen exists.

**Next after the founder's picks:** Mei builds the chosen icon and opening screens (after #27). Then the tap-calibration screen and length-only pitch map display (Mei, Theo, Ravi), then line (D4 coarse zones), then speed (needs a tall tripod and a radar gun).

**Android (decided 2026-10-05):** native Kotlin + Compose app per [ADR 0001](adr/0001-platform-strategy.md), on the long-lived `android` branch (PRs target `android`; merge `main` into it for contract changes). Scoring first; video later; the Pixel test phone and Play Console account come later.

**Founder decisions open:** icon and opening (#26); promise wording (#27); D4 coarse line zones; D5 validation day; whether clips with other players can be used for evaluation; paid Apple account (TestFlight); Firebase console setup (docs/FIREBASE.md); spend; publishing.

**Working notes:**
- Merge only through PRs. A direct push of merged code to main was blocked by the safety check.
- Two or more agents at once keep hitting the usage limit. Save WIP, then resume with SendMessage.
- Named agent types (`.claude/agents/`) load at session start.
- CI runs about 10–12 min per PR; the UI tests are the slow part.

## 0. Done
- **Stream K, app tests:** merged as `m16-app-tests` (PR #12). Every new stream must add unit and/or UI tests; see [TESTING.md](TESTING.md).

## 1. Stream L: market analysis (research only, no app code) — start first
- **Goal:** decide what to build next based on real needs, not guesses.
- **Scope:**
  - **Competitors:** CricHeroes, CricClubs, Stumps, Cricket Scorer apps, PitchVision, FullTrack AI and similar ball-tracking or AI apps. Cover features, pricing and what reviewers complain about.
  - **Segments:** club and academy batters, junior players and parents, coaches and academies, league organisers, spectators.
  - **Markets:** India first (the user is in IST), then the UK, Australia and the USA.
- **Method:** web research (WebSearch/WebFetch) on public pages and app-store listings. Quote little and summarise. Cite sources as links.
- **Output:** `docs/MARKET.md` covering:
  - personas;
  - top jobs-to-be-done;
  - a competitor feature matrix;
  - gaps we can own;
  - a **prioritised backlog** (impact × effort) with use cases;
  - pricing and monetisation options.
- The PR is docs-only (CI skips docs).

## 2. Stream M: Firebase backend, Google sign-in, sync
**The user must do this first** (Claude can't create accounts):
1. At console.firebase.google.com, create a project (for example `crick-routes`).
2. Add an **iOS app** with bundle id **`app.crickroutes.ios`**. Download **`GoogleService-Info.plist`** and save it at `ios/CrickRoutes/GoogleService-Info.plist`. It's already gitignored; never commit it.
3. **Authentication:**
   - enable **Google**;
   - enable **Phone** (see the cost note below);
   - Apple later, once there's a paid Apple Developer account.
4. **Firestore:** create the database in production mode. Suggested region: `asia-south1` (Mumbai).
5. **Storage:** only when video upload is built.

Build (agent):
- **Dependencies:** SPM `firebase-ios-sdk` (FirebaseCore, FirebaseAuth, FirebaseFirestore; later FirebaseStorage and FirebaseFunctions) and `GoogleSignIn-iOS`.
  - `ios/tools/gen_pbxproj.py` must learn **remote** package references (`XCRemoteSwiftPackageReference`) and a partial Info.plist for the **URL types** Google sign-in needs (the reversed client ID).
  - Regenerate the project; never hand-edit it.
- **Runtime:** Firebase is **optional**. If `GoogleService-Info.plist` is missing (CI, fresh clones, UI tests), the app runs local-only on `LocalAuthService`, exactly as today.
- **Auth:** a `FirebaseAuthService` conforming to the existing `AuthService` protocol, so the UI stays the same.
  - Google sign-in first.
  - Then **phone OTP**. Without push notifications (the free Apple team has no APNs), Firebase falls back to a reCAPTCHA check.
  - Local accounts migrate to the cloud account on first sign-in.
- **Sync:**
  - Local-first stores stay the source of truth on the device.
  - Firestore mirrors users, teams, players and matches.
  - Match `events` are append-only with a sequence number. **Security rules** allow only `ownerAccountID` / `scorerAccountIDs` to append events (the roles already exist in the contract).
  - **Live match following** uses snapshot listeners, which replaces the "view-only snapshot" limitation.
- **Privacy:**
  - Phone numbers live in a private per-user subcollection that the rules don't let other users read.
  - Contact discovery (which contacts already use the app) is a separate, explicit opt-in.
- **Tests:**
  - `firebase/firestore.rules` tested with the Firebase **emulator** in CI (Ubuntu job; needs Java).
  - App tests keep using the sandbox with no Firebase.
- **Cost notes:**
  - The Spark (free) plan covers early Google sign-in and Firestore.
  - **Phone SMS and Cloud Functions may need the Blaze (pay-as-you-go) plan.** Check current Firebase pricing and confirm with the user before enabling them.

## 3. Stream N: real batting analysis (pose + AI), replacing the simulated engine
Phased; each phase ships behind the existing `AnalyticsEngine` protocol and versioned contract, so the UI doesn't change.
1. **On-device pose engine (no training data needed).**
   - Apple Vision `VNDetectHumanBodyPoseRequest` on the user's own videos.
   - Measures delivery segmentation (from motion and the batter's stance), first movement (forward/back), stride, head stability and balance, with honest confidences.
   - Capabilities are `POSE` and `DELIVERY_SEGMENTATION`. **No pitch map yet** (that needs ball tracking), so those metrics say "not measurable" as designed.
   - `engine.isSimulated = false` only for what's truly measured.
2. **Evaluation set before any claims.**
   - Label about 20–50 of the user's own net-session clips with ground truth, using the Review Deck and a small labelling view.
   - Report per-metric accuracy in `docs/ML.md`, and keep thresholds honest.
3. **Data program** (see the guardrails below): opt-in contributions from users, licensed public datasets, synthetic augmentation.
4. **Trained models** (Create ML / PyTorch → Core ML):
   - shot classification from pose sequences (Create ML Action Classifier);
   - then ball detection and tracking on 120/240 fps footage for the pitch map.
5. **AI coaching** (PLAN §7):
   - Claude writes the coaching summary from **structured facts only**, through a **Firebase Cloud Function** so the Anthropic API key stays server-side, never in the app.
   - A validator rejects any number not present in the input facts.

**Data guardrails (mandatory):**
- **OK to use:**
  - the user's own recordings;
  - videos from users who **explicitly opt in** to contributing for training (with a clear consent screen and the ability to withdraw);
  - public datasets whose **licence explicitly permits ML training**, and commercial use if the app will be monetised (record every dataset and its licence in `docs/ML.md`);
  - synthetic or augmented data.
- **Not OK:** scraping YouTube, broadcast footage or other apps' data. That breaks copyright and terms of service, even if the videos are publicly viewable.

## 4. Stream O: continuous improvement, uniqueness and UI
Runs after L's backlog lands; one improvement per PR, each with tests (unit and/or UI).

Candidate ideas to validate against `docs/MARKET.md`:
- **Live Activity / Dynamic Island** showing the live match score.
- **Home Screen widgets:** latest session and live match.
- **Voice scoring:** "four", "dot ball", "wide" for hands-free scoring by umpires.
- **Auto highlight reel:** scored boundaries and wickets matched to video timestamps.
- **Technique ↔ match insight**, for example "you're often out caught behind to good length outside off" with the video evidence.
- **Drill streaks and reminders.**
- **Coach review links.**
- **Apple Watch scoring.**

Also fix the known small gaps:
- the Review Deck is cramped at the largest text size;
- the batter can't be changed after an analysis;
- VoiceOver hasn't been checked with sound on;
- the team QR is dense;
- the metrics config is loaded twice (move it to `env.metrics`);
- chart x-axes use even spacing, not true dates.

## Suggested order and parallelism
1. **L** (research) in parallel with **M**'s setup, since the user creates the Firebase project meanwhile.
2. **M** and **N** in parallel: different folders, sharing the one simulator via the lock in [SOCIAL.md](SOCIAL.md).
3. **O** continuously, from L's backlog.

At most two agents use the simulator at a time. Keep an eye on disk space (about 16 GB free; each stream's `$TMPDIR/cr-*` build folder is deleted when it merges).
