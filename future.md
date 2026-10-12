# Future improvements — reference only

Updated: 2026-10-12

These are ideas for later evaluation, not commitments or automatic implementation instructions. The current priority is the approved Expo mobile migration with verified feature and data parity. Re-check the code before starting an idea: some workflows already exist on iOS.

## Improvements included in the migration

- **Visible save/sync status:** distinguish saved on this phone, pending cloud sync, and sync conflicts. Existing SyncStatus already provides a useful model; preserve it on both platforms.
- **Reliable recovery:** carry forward the existing journal/backup guarantees into transactional mobile storage; show actionable recovery messages rather than silently dropping unreadable records.
- **Capability-aware analysis:** explain which measurements the current device/video supports and why others are unavailable. Keep real and simulated output visibly distinct.
- **Reusable shared rules:** load versioned zone, metric, pattern and drill configuration once per app environment; keep scoring state derived from events.
- **Accessible mobile layouts:** accommodate large text in the Review Deck, expose spoken chart summaries, keep scoring usable with screen readers, and plot progress on actual dates.

These are focused migration requirements, not claims that the current app lacks every capability listed.

## Future candidates

| Priority | Idea | Benefit | Evidence or prerequisites | Acceptance before release |
|---|---|---|---|---|
| P1 | Published per-metric accuracy report | Helps players judge which feedback to trust | Representative, permissioned labelled footage across cameras, lighting, handedness and devices; inspect existing evaluation work first | Report sample counts and error distribution by segment; no aggregate accuracy claim hiding unsupported cases |
| P1 | Consent-based diagnostics | Faster investigation of processing and sync failures | Data-minimization design; opt-in; no video, names or tokens in logs | Test redaction, offline queuing, retention and withdrawal |
| P1 | Guided recording feedback | Fewer unusable sessions | Extend existing Capture Coach/HowToRecord; benchmark live checks for heat and battery | Correct framing/light/stability prompts on both platforms; no unsupported high-FPS guarantee |
| P2 | Coach review workspace | Lets coaches review evidence and assign drills | Explicit sharing roles, revocation, expiry, junior consent and access-rule tests | Revoked access stops working; every recommendation links to actual delivery evidence |
| P2 | Drill adherence and reminders | Connects recommendations to practice | Extend existing drills/progress; opt-in notifications and time-zone behavior | No duplicate reminders; users can stop them; progress reflects sufficient samples |
| P2 | Evidence-linked coaching text | More understandable explanations | Server-side secrets; structured facts only; cost budget and factual validation | Reject invented statistics; graceful fallback when unavailable; evaluate quality before marketing |
| P2 | Match highlights | Saves time finding useful clips | Reliable timestamp alignment and existing dismissal/session links; footage permission | Correct boundaries and wickets linked to clips; preview before export |
| P2 | Voice scoring | Helps when hands are occupied | Noisy-ground evaluation, language support, confirmation and undo interaction | Never silently commits ambiguous commands; reliable fallback to touch |
| P2 | Action-camera import | Higher-quality footage with less friction | Review camera-link branch and existing research; supported-device matrix | Import interruption recovery, correct timing and orientation; no assumed universal camera support |
| P3 | Widgets and live activities | Quick access to scores and recent sessions | Platform-specific lifecycle support and junior-safe public display | No stale or private score content after logout/revocation |
| P3 | Tournament/academy administration | Extends value beyond individual players | User research, tenancy/roles, scheduling and pricing decisions | Cross-tenant isolation, role audit and usable bulk operations |
| P3 | Cloud video analysis | Could broaden capability on weaker devices | Explicit upload consent, deletion design, bandwidth/latency/cost study and trained-model evaluation | Agreed cost envelope, reliable deletion and measurable advantage over on-device processing |

## How to use this reference

Select an idea only after observing a real need. For each selected item, write a small design with an owner, success measure, privacy/data requirements, dependency list and tests. Promote it into an implementation plan explicitly; leave other ideas here. Avoid paid services or public accuracy claims without evidence and an agreed release decision.

## Implementation observations (2026-10-12)

- Keep a reproducible mobile toolchain/CI environment. The current machine lacks full Xcode and an Android SDK; a successful JavaScript export is not native-device validation.
- High frame rate alone does not establish measurement accuracy. The migrated quality copy now explicitly mentions calibration and visibility instead of promising a precise pitch map.
