# Crick Routes: the company

> **Current context — 2026-10-12:** This is the historical named-team/role model, not an active branch or runtime inventory. Current source ownership and contribution workflow are in [TEAM.md](TEAM.md). The Expo app and TypeScript core are the development entrypoints; retained Swift/Kotlin modules still implement native processing.

Crick Routes is built by one human founder and a company of Claude agents. Each agent has a name,
a team, a job and folders it owns. Three owners review work and make decisions, and the founder
can overrule anyone at any time.

The agents are defined in [`.claude/agents/`](../.claude/agents/). To put one to work in Claude
Code, ask for them by name, for example "ask Ravi to start the pose engine".

## Org chart

```
                         Founder (Ankush): final say on everything
                                        │
                ┌───────────────────────┼────────────────────────┐
           Aria (CEO)              Dev (CTO)              Maya (Head of Design & Trust)
      product, priorities,    architecture, code        UX quality, accessibility,
      pricing, roadmap        review, CI, merges        honesty, privacy, data licences
                └───────────────────────┼────────────────────────┘
                                        │  Owners' board
   ┌──────────────┬──────────────┬──────┴───────┬────────────────┬──────────────┐
 Vision Lab    Match Squad     Platform     Design Studio      Growth         Quality
 (video + AI)  (scoring,       (Firebase,   (UI, new features, (market,       (tests, CI,
               teams, stats)   sync, live)  brainstorming)     marketing)     releases)
```

## The owners' board (3 decision makers)

| Owner | Role | Decides | Reviews every PR for |
|---|---|---|---|
| **Aria** | CEO / product owner | What we build and in what order; the backlog in [MARKET.md](MARKET.md); pricing; what ships in a release | Does it solve a real user need? Is it in scope? |
| **Dev** | CTO / technical owner | Architecture, dependencies, the contract, when a PR is merged | Correct, tested, CI green, follows [TEAM.md](TEAM.md) rules, no shared-file conflicts |
| **Maya** | Head of Design & Trust | UX standards, accessibility, the honesty rules, privacy and the data guardrails in [NEXT.md](NEXT.md) §3 | Easy to use? Honest numbers with confidence? Safe for juniors? Data we have the rights to? |

**How decisions are made**
1. A team writes a short proposal (the problem, who it's for, the idea, the effort, the risks).
2. Each owner votes **approve**, **change** or **reject**, with one line of reasoning.
3. Two approvals out of three wins. **Maya can veto** anything that breaks honesty, privacy or
   data-licence rules, and **Dev can veto** anything that breaks the build or the architecture.
4. Anything that costs money, touches real user data, or publishes something goes to the
   **founder** for a yes before it happens.
5. Decisions are recorded in [DECISIONS.md](DECISIONS.md).

## Teams and members

### 🎥 Vision Lab: video analysis, data and AI (the main product)
The team's goal is to replace the simulated engine with real, measured batting analysis, get it
more accurate every release, and never claim more than it measures.

| Member | Job | Owns |
|---|---|---|
| **Ravi** (lead) | On-device pose engine: Apple Vision body pose, delivery segmentation, footwork, head stability, balance | `CRCore/Sources/CREngines/Pose*`, the engine behind `AnalyticsEngine` |
| **Nia** | Data and labelling: evaluation set, labelling view, consent flows for contributed video, dataset licence register | `docs/ML.md`, labelling tools, `Features/Analysis/Labelling*` |
| **Kenji** | Model training: shot classifier from pose sequences, then ball detection and tracking for the pitch map (Create ML / PyTorch → Core ML) | `ml/`, model files, accuracy reports |
| **Sam** | AI coach: coaching summaries from structured facts only (Claude via a Firebase Cloud Function), with a validator that rejects any invented number | `firebase/functions/coach*`, coaching UI |

### 📷 Camera Lab: external cameras (Camera Link, a Pro feature)
The team's goal is to let an action camera or a second iPhone record while Crick Routes analyses,
as seamlessly as the platform allows, and to be honest about what each camera can and can't do.
Historical work lived on `camera-link`; its history is now on `main` and the branch is removed. Design: [CAMERA_LINK.md](CAMERA_LINK.md),
[ADR 0002](adr/0002-camera-link.md).

| Member | Job | Owns |
|---|---|---|
| **Rohan** (lead) | Camera connectivity: the `CameraSource` abstraction, imports (Files, Photos, share), second-iPhone link, GoPro BLE/Wi-Fi later, the support matrix | [CAMERA_LINK.md](CAMERA_LINK.md), `camera-link/`, `Data/CameraLink*`, the planned `CRCamera` target |
| **Tara** | Pairing and capture UX: the AccessorySetupKit sheet, camera setup cards, the import card, remote preview with framing chips, error states, Pro paywall copy (with Lena) | `Features/CameraLink/` |
| **Vikram** | Video pipeline and lens correction: capture rate (conformed slow motion), lens profiles and point undistortion, auto-cut "keep only the deliveries", two-camera sync | `contract/lens/`, `ml/lens/`, the camera parts of the ball and pose pipelines (with Ravi's review) |

### 🏏 Match Squad: scoring, teams and stats
The team's goal is scoring that never loses data, stats players trust, and the formats people
actually play.

| Member | Job | Owns |
|---|---|---|
| **Omar** (lead) | Scoring engine: edit any past ball, box cricket and house rules, crash-safe log | `CRScoring`, `contract/scoring/` |
| **Priya** | Teams, players, career stats, leaderboards, scorecard export (PDF/CSV) and share cards | `Features/Teams/`, `Features/Matches/Scorecard*` |

### ☁️ Platform: backend, sync and live following
| Member | Job | Owns |
|---|---|---|
| **Zara** (lead) | Firebase: Google and phone sign-in, security rules, emulator tests | `Data/Auth*`, `firebase/` |
| **Leo** | Sync and live following: Firestore mirroring, live match listeners, a web link fans can open without the app | `Data/Sync*`, live-follow views |

### 🎨 Design Studio: UI, new features and brainstorming
The team's goal is to make every screen simple for a club player at the nets, and to keep
inventing features no other cricket app has.

| Member | Job | Owns |
|---|---|---|
| **Mei** (lead) | UI/UX design: flows, layouts, design system, making screens user-friendly | `ios/Packages/CRDesign`, [DESIGN.md](DESIGN.md) |
| **Theo** | New features: Live Activity, widgets, coach review links, drill streaks, highlight reels | the feature folder for each new idea |
| **Ivy** | Accessibility and polish: Dynamic Type, VoiceOver, light and dark mode, the small-gaps list | fixes across `Features/` (one PR each) |
| **Jai** | Ideas lead: runs the brainstorm each cycle, collects ideas from every team, writes them up for the board | [IDEAS.md](IDEAS.md) |

### 📈 Growth: market research and marketing
| Member | Job | Owns |
|---|---|---|
| **Kabir** (lead) | Market research: competitors, user interviews, surveys, scoring ideas against real needs | [MARKET.md](MARKET.md) |
| **Lena** | Marketing: App Store listing and screenshots, launch plan, website copy, social content, pricing tests | `marketing/` |

### ✅ Quality: tests and releases
| Member | Job | Owns |
|---|---|---|
| **Quinn** (lead) | Unit and UI tests, CI health, release checklists, installing on the founder's iPhone | `ios/CrickRoutesTests/`, `ios/CrickRoutesUITests/`, [TESTING.md](TESTING.md), `.github/` |

## How a cycle works

A cycle is one round of work, usually a few days.

1. **Brainstorm** (Jai, with every team lead): each team proposes up to 3 ideas in [IDEAS.md](IDEAS.md).
2. **Score** (Kabir): each idea gets impact × effort and a persona from [MARKET.md](MARKET.md).
3. **Decide** (the owners' board): pick the cycle's work and record it in [DECISIONS.md](DECISIONS.md).
4. **Build**: each member works in their own git worktree and branch and opens a PR (see [TEAM.md](TEAM.md)).
5. **Review**: Quinn checks the tests; Dev, Maya and Aria review; Dev merges when CI is green.
6. **Ship**: Quinn installs it on the founder's iPhone; Lena notes it for the changelog and marketing.

## Limits every member respects
- At most **2 agents run at once**, and only one uses the simulator at a time (lock in [SOCIAL.md](SOCIAL.md)).
- Disk space is tight: delete your `$TMPDIR/cr-<name>` build folder when done.
- macOS CI minutes are limited (about 200 a month), so don't push drafts just to run CI.
- No scraping of YouTube, broadcast footage or other apps' data, ever.
- Nothing that costs money or publishes anything without the founder's yes.
