# Existing native-app data and Expo migration

Automatic in-place import of the original native app’s full local store is **not implemented**. The original clients and source remain available. The Expo app has a separate bundle/container; it cannot discover another app’s private sandbox. No credential/Keychain scanning or implied Firebase session transfer is performed.

The source of truth for the original iOS locations is `ios/CrickRoutes/Data/DataLocation.swift`: `Application Support/CrickRoutes` inside that app’s own container. Its relevant data is:

| Path relative to that root | Meaning and migration requirement |
| --- | --- |
| `Accounts/directory.json` | Original local account IDs and profile directory. Preserve these IDs when mapping ownership. |
| `Accounts/cloud-links.json` | Local account ID to Firebase UID/provider linkage. A UID is identity metadata; restoring it must not claim authentication or replace fresh provider sign-in. |
| `Accounts/<account-id>/` and `Me/` | Account-scoped and older profile data. Preserve unrecognised files until an explicit versioned mapping is validated. |
| `Accounts/identity-fallback.json` | Fallback local identity state. Do not import it as an authenticated cloud session. The primary original identity is in the old app’s Keychain service. |
| `Sessions/<session-id>.json` | SessionRecord: id, createdAt, setup, video metadata/name, stage, optional result/accountID/camera. Pending/failed records and unknown fields need preservation, not silent dropping. |
| `Videos/<videoFileName>` | Original private video. Transfer explicitly; preserve the original until the Expo copy and corresponding session transaction succeed. |
| `Live/` | Calibration segments, live readings and speed-gun spell logs associated with sessions. |
| `Scoring/roster.json`, `Scoring/Matches/*.json` | Players, teams and match snapshots. |
| `Scoring/Journal/*.jsonl` | Append-before-snapshot recovery journal. Original `ScoringFiles` and `MatchJournal` replay rules must determine the latest valid match, rather than copying an older snapshot over newer events. |
| `Scoring/Unreadable/` and `Scoring/Backups/` | Preserved damaged originals and rolling backups. Never delete these during migration. |

The implemented portable import supports original **CRBK/LZFSE `.crbackup` scoring backups**, bounded and checksum verified, as well as supported JSON/CSV workflows. A scoring backup does not contain the entire account/session/video/live store. This distinction must remain visible in release notes.

For existing installations, the remaining full-store migration should be an explicit versioned export from the original client plus a previewed, transactional import in Expo. It must preserve local IDs, account/UID links, session IDs, match revision/journal history, calibration/source provenance and video references; require provider reauthentication; report conflicts; keep unknown/original files; and prove restart/crash recovery before changing the old bundle or retiring its export path. A narrowly bounded same-container reader could help only if a future release intentionally retains the original app identity and sandbox.

For this migration the user deferred iPhone build/device validation. Neither iPhone runtime acceptance nor automatic legacy-store migration is claimed.
