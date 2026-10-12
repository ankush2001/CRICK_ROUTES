# Team and contribution workflow

Updated **2026-10-12**. [COMPANY.md](COMPANY.md) retains the named-team model and historical responsibilities. Current work develops one Expo app and shared TypeScript core. Assign ownership explicitly when people or agents collaborate; historical stream names do not imply active work or permission to delegate.

| Area | Current ownership boundary |
|---|---|
| Screens/navigation | `mobile/src/app/`, `mobile/src/features/`, `mobile/src/components/` |
| Scoring/domain/configuration | `packages/core/`, `contract/` |
| Persistence/cloud | `mobile/src/data/`, `firebase/` |
| Native camera/analysis/export | `mobile/modules/cr-analysis/`, reused Swift engine sources in `ios/Packages/CRCore/` |
| Design/evidence/documentation | `design/`, `docs/`, `ml/`; marketing remains draft material |
| Preserved clients | `ios/CrickRoutes/`, root `android/`; compatibility/reference work unless explicitly requested. `ios/Packages/CRCore` is also an active Expo iOS engine dependency, not disposable legacy code. |

## Branches and review

PR #44 consolidated the migration into `main`. All 29 redundant audited branch references were removed after ancestry checks; their histories remain in main. Start new feature/testing work on a short-lived branch targeting `main`. The former `android` and `camera-link` branches are not current PR destinations.

Keep each change reviewable and coordinate shared-file edits. Prefer reusing a suitable checkout; use an isolated worktree when the task needs it. Avoid hard-coded workstation paths, simulator identifiers or signing identities in shared instructions. Keep credentials and downloaded Firebase files untracked.

## Verification

Run the shared type, test, rendered-screen and lint checks in [TESTING.md](TESTING.md). Native adapter changes need relevant Swift/Android checks and honest hardware limits. Contract changes must preserve or intentionally version cross-language compatibility; do not rewrite golden expectations to hide a regression.

GitHub Actions is currently blocked by account billing. The owner authorized source consolidation using reported local verification; do not describe blocked checks as passing. The current iPhone native-build deferral does not waive release acceptance or legacy-data continuity requirements.

## Implementation rules

Edit Expo configuration/plugins and maintained `mobile/modules/` sources, not generated `mobile/android/` or `mobile/ios/` output. Root Makefile app commands concern the original SwiftUI client. Preserve real/simulated provenance, confidence, sample sizes, account boundaries and original data. Finish with a report of behavior, verification and remaining limits; current task scope and user instructions govern integration and delegation.
