# Handoff: current development entrypoint

> **Newest state (2026-10-17):** read [HANDOFF_2026-10-17.md](HANDOFF_2026-10-17.md) first. It covers open PRs, in-flight work, the device and OTA setup, Firebase, and the next steps. The rest of this page is the 2026-10-12 baseline.

Updated **2026-10-12**. Develop the shared React Native + Expo 57 app in `mobile/`, with TypeScript domain code in `packages/core/`. [Mobile setup](../mobile/README.md) is the command reference. Original `ios/CrickRoutes/` and root `android/` clients are preserved reference implementations. `ios/Packages/CRCore` remains an active Expo iOS engine dependency copied into CocoaPods by the module plugin; native Swift/Kotlin analysis and camera adapters remain necessary.

## Start here

1. Read [parity](migration/parity.md), [validation](migration/validation.md) and [next work](NEXT.md).
2. Inspect the current source before treating historical plans as implementation status. [PLAN.md](PLAN.md), [TEAM.md](TEAM.md), dated research and old milestone reports retain original context.
3. Install Node 24 and pnpm 11.25.0, then run `pnpm install --frozen-lockfile` from the root.
4. Run `pnpm typecheck`, `pnpm test`, `pnpm --filter @crick-routes/mobile test:screens` and `pnpm --filter @crick-routes/mobile lint`.
5. Use an Expo development build or the standalone Android APK. **Standard Expo Go is unsupported** because the app needs custom native modules. The owner resumed iOS setup on 2026-10-12. Simulator cloud compilation is submitted; physical iPhone signing/testing needs local Xcode plus a personal Apple ID, or a paid Apple Developer membership for EAS.

## Architecture and source map

| Area | Current source |
|---|---|
| Routes and screens | `mobile/src/app/`, `mobile/src/features/`; Home, Analysis, Matches, Teams, Me |
| Shared business rules | `packages/core/src/`; event-sourced scoring, corrections, stats, QR transfer, analysis/configuration, camera timing and speed |
| Local persistence | `mobile/src/data/`; SQLite WAL with FULL synchronous writes, revision checks, backups, account data and durable video drafts |
| Native processing | `mobile/modules/cr-analysis/`; Swift Apple Vision/AVFoundation and Kotlin ML Kit/MediaCodec/Camera2 adapters, export and legacy compression |
| Contract authority | `contract/`; analysis 1.3, scoring 0.4 and 16 scoring golden fixtures |
| Cloud | `firebase/` and mobile data adapters; optional Auth/Firestore, outbox/conflicts and live following |
| Reference clients | `ios/`, root `android/`; original tests and compatibility sources retained |

## Verified state and limits

PR #44 merged as `96ac357`; the lockfile follow-up is `df6814c`. All 29 audited redundant remote branches were removed after their histories became reachable from `main`. The [audit](migration/branch-integration.md) preserves exact historical tips. Future feature/testing changes target `main` through new branches.

Local evidence: **232 shared/mobile tests, 6 rendered scoring tests, 16 Android JVM + 5 emulator tests, 620 original Swift core tests and 14 host Swift adapter tests**. Typecheck, lint, contract validation, Expo Doctor 21/21, both-platform JS bundles and frozen install passed. A debug-key-signed ARM64 standalone APK launched with Metro stopped; scoring survived restart and undo worked. These checks do not establish high-FPS camera or labelled cricket accuracy.

GitHub Actions did not start because of account billing/spending limits. No passing remote CI is claimed. iPhone UIKit/Expo linkage, signing and device behavior are unverified; host Swift tests do not replace them.

Firebase is not provisioned or deployed by this migration; the CLI was not signed in. Rules/web-follow emulator tests passed 63 cases. Use [Expo Firebase setup](../firebase/EXPO_SETUP.md) after owner sign-in, including its unresolved Auth-deletion/tombstone recovery edge case.

The app uses `app.crickroutes.migration`. CRBK scoring backup import is implemented; full original account/session/video/journal transfer is not. Keep [legacy migration acceptance](migration/legacy-local-data.md) visible before changing release identity.

## Working conventions

Use the current checkout or an appropriate isolated branch; do not infer an active workstream from a historical branch name. Do not modify generated Expo native projects as the source of truth: edit `mobile/modules/`, config plugins and app configuration. Retain contract compatibility and original data. Report implemented behavior, executed checks and unavailable acceptance separately. [COMPANY.md](COMPANY.md) describes the historical named-team model; it does not require automatic delegation.
