# Expo parity ledger

Updated 2026-10-12. Source main baseline 4b31ed3; branch-only inventory in branch-integration.md. The migration remains incomplete and is not yet a verified replacement.

| Area | Implemented in the shared mobile app | Remaining acceptance / source gaps |
|---|---|---|
| Foundation | Expo57, RN0.86, five mobile tabs, native development configuration | Signed iOS/Android builds, rendered device accessibility and end-to-end validation |
| Scoring | Golden16 replay, corrections/undo, free hits, caps, retirements, innings/results, career statistics | Full native regression inventory, device crash/restart and complete setup presets |
| Teams/profiles | SQLite players/teams/editing, memberships, roles/hands/styles, format-separated stats and leaders | Account-scoped records, private contacts/invites, dismissal-to-analysis links |
| Persistence | Revision guards, transactional backup merge, pre-restore archive, journal recovery helpers, durable video drafts | Native compressed backup bridge in progress; legacy account/session migration and native termination tests |
| Accounts/cloud | Secure local profiles, conditional phone/Google adapters, opt-in persisted sync, conflicts/archives, backups, scoring access and expiring live following | Google/Firebase project provisioning and provider sign-in, full account deletion, app-adapter emulator tests and device scenarios |
| Analysis | Contract1.3, metrics/patterns/drills, evidence/review labels/rejections, pitch map, local playback, player-linked real-date progress | Complete speed/gap presentation, links and native-screen accessibility checks |
| Camera/native | Retained camera and imported video, durable pending sessions, setup/calibration/cancel; iOS existing engine bridge | Android MLKit implementation in progress; paired labelled clips, actual native build/camera validation, live capture/HUD |
| Branch work | Shot helpers and interoperable Swift share codes ported | Camera Link full metadata/settings workflow; distinct speed-gun workflow; preserve unique branch history |
| Sharing | Team/match/handover code compatibility, QR scanning/review/import, JSON export and replay-derived PDF | Physical share/scan/PDF checks, CSV/image share cards, complete privacy checks |
| Settings/video | Local backup and explicit conflict behavior; Android backup disabled, iOS video exclusion | Keep-video policy, Photos export, storage usage/cleanup, onboarding/settings parity |

Verified checkpoints are recorded separately in validation.md. Source implementation or a Hermes bundle does not establish native device or analytics accuracy parity. Native clients and unique branches remain preserved until acceptance passes.
