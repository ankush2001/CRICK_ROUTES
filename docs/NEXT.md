# Next work

Updated **2026-10-12** after the shared Expo migration merged into `main`. The current app is in [`mobile/`](../mobile/README.md), shared TypeScript in `packages/core/`, with retained Swift/Kotlin native modules. Original clients remain reference sources; `ios/Packages/CRCore` is also an active dependency of the Expo iOS analysis module. Use a new branch from `main`; the old Android, Camera Link and migration branches were integrated and removed.

## User testing now

Use an **Expo development build** or standalone Android APK. Standard Expo Go cannot load the custom camera/analysis, backup and export modules. The verified ARM64 standalone APK runs without Metro and uses a test-only debug signing key. Android emulator scoring, restart persistence and undo passed. The owner resumed iOS setup on 2026-10-12. An iOS Simulator EAS build is submitted. Full Xcode is absent and the owner has no paid Apple Developer membership; install Xcode and use personal Apple ID signing for the free physical-device route.

## Required migration and release acceptance

- Complete and verify full original account/session/video/live/journal import, including IDs, ownership, conflicts and crash recovery. [Legacy-data requirements](migration/legacy-local-data.md) distinguish this from the implemented scoring backup import. Keep the separate migration app identity meanwhile.
- Test physical Android cameras and labelled cricket/radar footage: high-FPS eligibility, codec/orientation, cancellation, heat, movement, low storage, backgrounding and accuracy. Synthetic/emulator checks do not establish field accuracy. See [analytics validation](migration/analytics-validation.md).
- After owner sign-in, provision a development Firebase project using [EXPO_SETUP.md](../firebase/EXPO_SETUP.md), configure provider credentials, and test Google/phone sign-in, offline sync, account switching, conflicts and follow links. Resolve its documented remote-Auth/local-deletion recovery window before claiming robust deletion recovery.
- Finish the remaining source regression inventory and physical sharing, onboarding, large-text and screen-reader acceptance listed in [parity](migration/parity.md).
- Restore remote CI execution when the account billing block is resolved. Local checks passed; blocked Actions is not a green CI result. Store signing and release approval remain separate from the test APK.

Current evidence and exact test totals are in [validation](migration/validation.md). iPhone validation is pending; simulator submission does not count as physical-device validation. Optional product ideas are in [future.md](../future.md); the required work above is not optional backlog.

## Data guardrails (mandatory)

Restored on 2026-10-13 from the 2026-09-30 plan (former "NEXT.md §3", lost in the 2026-10-12 rewrite). Older docs that cite "NEXT.md §3" mean this section. It applies to every model, dataset and analysis feature in the Expo app and the reference clients.

- **OK to use:**
  - the user's own recordings;
  - videos from users who **explicitly opt in** to contributing for training, with a clear consent screen and the ability to withdraw;
  - public datasets whose **licence explicitly permits ML training**, and commercial use if the app will be monetised (record every dataset and its licence in `docs/ML.md`);
  - synthetic or augmented data.
- **Not OK:** scraping YouTube, broadcast footage or other apps' data. That breaks copyright and terms of service, even if the videos are publicly viewable.
- **Evaluation before claims:** report per-metric accuracy on labelled clips in `docs/ML.md` before any accuracy claim, and keep thresholds honest.
- **AI coaching:** Claude writes summaries from **structured facts only**, through a server-side function so API keys never ship in the app. A validator rejects any number not present in the input facts.
