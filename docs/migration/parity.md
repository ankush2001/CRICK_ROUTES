# Expo migration parity ledger

Updated: 2026-10-12. One React Native/Expo mobile project under `mobile/` targets both platforms. Android runs in an emulator. iPhone verification is deferred by the user. This ledger records implementation separately from acceptance.

| Area | Shared app implementation | Remaining acceptance/gaps |
|---|---|---|
| Foundation | Expo 57/RN 0.86, five mobile destinations, native modules, EAS profiles, Android native build | iPhone build/signing deferred; store release and accessibility validation |
| Scoring | 16 golden fixtures, corrections/undo, retirements, caps, house/wall rules, custom setup, permissions, stats | Full source regression inventory and physical-device scenarios |
| Teams/profiles | SQLite rosters, identities, contacts/invites, format-separated stats, dismissal/practice links | Full multi-profile device validation |
| Persistence | Revision guards, transactions, conflict-preserving restore, pre-restore archives, durable video drafts, CRBK LZFSE importer | Original app account/session/video/journal migration; release identity upgrade |
| Accounts/cloud | Secure profiles, phone/Google adapters, persisted outbox, conflicts, scorer/follow links, cleanup | Firebase provisioning/provider sign-in; documented Auth-deletion recovery gap |
| Analysis | Contract 1.3, metrics/drills/evidence/review, pitch map, local playback, linked progress, shared pose/ball physics | Paired labelled clips and device accuracy/resource evaluation |
| Camera/native | iOS source bridge; Android ML Kit, actual-PTS YUV ball extraction; real native live views, hardware gates | iOS linkage deferred; physical high-fps live and lifecycle validation |
| Camera Link/speed | Metadata/lens/slow-motion workflow, persisted clips/preferences, true ranged-speed spells, reconciliation | Full source-device parity and hardware acceptance |
| Sharing | Swift-compatible codes, QR scanning/import review, snapshot/handover access, JSON/PDF/CSV, native video trim/export | Physical share/scan/Photos and complete export regression checks |
| Settings | Batting hand, Photos preference, storage usage, recovery, file cleanup, guide/privacy | Full onboarding/accessibility polish; remaining source preferences audit |
| Branches | Camera Link, speed-gun and Android histories merged into main; 29 integrated refs removed | New feature/testing work uses separate branches |

`future.md` contains optional future ideas. The acceptance gaps above remain migration work; they are not silently moved into that backlog. See [validation](validation.md) for evidence and limitations.
