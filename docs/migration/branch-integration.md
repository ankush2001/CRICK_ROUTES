# Branch integration audit

> **Current context — 2026-10-12:** The initial branch inventory and proposed sequence below are historical. Integration and cleanup are complete: PR #44 merged, all 29 redundant audited refs removed, histories preserved on main. See the final consolidation section; do not recreate or target retired branch names.

Audit date: 2026-10-12. Fresh `git fetch origin` completed successfully. Comparison baseline: `origin/main` at `4b31ed3f9aee840834473b0db0154c68592443a5`. This records Git history and source behavior; it does not claim migration parity or native validation. No branch was changed during the initial audit. Root subsequently completed the authorized cleanup below.

Found 30 remote branches (including main), with 22 legacy branch tips already ancestors of main. Seven remote branch names outside main represent three distinct legacy work streams plus the active Expo migration.

## Integration decisions

| Branch | Exact tip SHA | Main-only / branch-only commits | Unique / equivalent non-merge patches vs main | Decision |
|---|---|---:|---:|---|
| `android` | `880c6fdcba11f27163d52f94b2b021bbdec771ce` | 15 / 6 | 5 / 0 | Preserve until source/tests imported; native standalone app is reference, Expo remains product entry point. |
| `camera-lab-research` | `494ca6df0675978eed8b8590e4388610a5ddf557` | 16 / 3 | 3 / 0 | Contained in camera-link; delete only after camera-link integration is preserved. |
| `camera-link` | `04f784cec0d06ae9a5297fa4efa7980d17979042` | 0 / 14 | 9 / 0 | Integrate complete source history and migrate portable behavior plus native adapter. |
| `camera-link-phase1` | `31e527926d45bd81a08b493a8e66e4236d2f76aa` | 13 / 10 | 8 / 0 | Contained in camera-link; delete only after camera-link integration is preserved. |
| `feature/android-scoring-core` | `bf3d09a8918512c911714dfc20fd53fe4a756181` | 16 / 5 | 5 / 0 | Contained in android; delete only after android integration is preserved. |
| `feature/expo-migration` | `af516d8e846324d3b167ea089ed06cab046faf92` | 0 / 2 | 2 / 0 | Active migration; retain until reviewed and merged to main. |
| `feature/speed-gun` | `491f96d37feff17e7d30c2b2c738943b1bce8e94` | 0 / 3 | 3 / 0 | Integrate complete source history and migrate behavior; do not discard. |

`git cherry` finds no patch-equivalent non-merge commits among the non-ancestor tips. Ancestry, rather than matching branch names, proves the integrated branches below are redundant.

## Containment evidence

- `origin/camera-lab-research` is an ancestor of `origin/camera-link` (`git merge-base --is-ancestor` exit 0).
- `origin/camera-link-phase1` is an ancestor of `origin/camera-link` (`git merge-base --is-ancestor` exit 0).
- `origin/feature/android-scoring-core` is an ancestor of `origin/android` (`git merge-base --is-ancestor` exit 0).

## Already integrated: eligible remote cleanup

These branch tips are all ancestors of the baseline main (exit 0). Deleting their branch references cannot remove commits reachable from main. Refresh remote refs and recheck ancestry immediately before deletion; retain a branch if its tip moved. Active new feature/testing work should remain separate.

| Branch | Exact audited SHA |
|---|---|
| `ci/trim-minutes` | `395cba9afd321147057c3b5f63c671c56f8c055d` |
| `design/icon-opening-brainstorm` | `3cd5e10f384b67b53016e13d93fcd9376d6c3c45` |
| `docs/adr-platform-strategy` | `f154274a1d46ee080199068713a25c5a05fc5506` |
| `docs/integration-review` | `ec84ad8e969bdad51da4545032b21bfd08a1c0e3` |
| `feature/accuracy-eval` | `1d381a902c550eac915a2bb9486c7af42341985e` |
| `feature/ball-speed` | `ec8fc6e053b8838912355e59ad6a12c3547d8a55` |
| `feature/ball-tracking-foundation` | `e030b521110efc866199e8ebcf8faaf134f25a45` |
| `feature/ball-tracking-research` | `75ad402eb235d92ee24785fc8678d4047f938b14` |
| `feature/box-cricket` | `ac6d2b38e58bbbca968061381324e6955381e9f7` |
| `feature/cloud-sync` | `55d866f7e84e3c5e01a02ef13183bfc88afafd9b` |
| `feature/how-to-record` | `8a5a0501cd3ca869549fe8176aef638b2b087f89` |
| `feature/icon-and-opening` | `de5212d7ecd4ad40d6f26e4e66fd7c50e6350f78` |
| `feature/live-speed` | `d21cb8c1eaf60d0404b74a2cb32bd07de6187a7a` |
| `feature/marketing-drafts` | `ab32ce290d48903a1516086626e0e8385c2f2df3` |
| `feature/ondevice-default` | `4e6ede75ff677a46dcc34d1db1916b37d64ededa` |
| `feature/pitch-map-length` | `8bcd0a9bcda02d3e0ead2c26ac77757438ca9f5b` |
| `feature/replay-welcome` | `c5395e12857934246dab312057b144c5378abe1e` |
| `feature/save-videos` | `f402056fddce02b803f471a2b3712405312ce775` |
| `feature/share-cards` | `6d7e9579b38537ea00bef8e64bfcb51c65b7fb6c` |
| `feature/speed-prototype` | `4ea2defd7d98ad24b536ceb4cd8f80fb9847239c` |
| `feature/why-i-got-out` | `eb873bcdbd439c0501951f850e9675c54db9b652` |
| `fix/pitch-map-honesty` | `78ece0008d3b4d1b3b05d82a497a6fbb8eb93654` |

Local branches: `main` at `4b31ed3f9aee840834473b0db0154c68592443a5`; `feature/expo-migration` at `af516d8e846324d3b167ea089ed06cab046faf92`. Both are required now. No other local branch exists.

## Required branch-only functionality

### Camera Link — priority: correctness of imported video timing

- `origin/camera-link:ios/Packages/CRCore/Sources/CRCamera/CameraRecognition.swift`, `CameraFileName.swift`: recognize GoPro/DJI/Osmo filenames and metadata while keeping uncertain recognition explicit.
- `CaptureRate.swift`, `CameraSource.swift`: distinguish real capture FPS from file playback FPS; resolve conformed slow motion from metadata or an explicit user answer, remember definite answers per camera, preserve provenance. A 30 FPS file recorded at 240 FPS needs 8× time conversion.
- `LensProfile.swift`, `ImportCard.swift`: lens eligibility and wide-lens warnings affect both pitch mapping and speed; never infer precise calibration from camera branding.
- `DeliveryCutPlan.swift` and `ios/CrickRoutes/Data/DeliveryClipExporter.swift`: delivery export windows and conversion back to file time for seeking/cutting.
- `ios/Packages/CRCore/Sources/CREngines/CaptureTiming.swift`: transform analysis times consistently. Contract 1.3 adds `input.capture` fields; camera-link reconciled its capture fields with main speed fields in merge b45adb1, then fixed speed lens warnings in b010299. Integrate the latest camera-link tip, not only phase1.
- `ios/CrickRoutes/Features/CameraLink/*`, `Data/CameraLinkFiles.swift`, `Data/CameraLinkPhotos.swift`: Files/Photos import flow, camera selection, slow motion prompt/change, import information card, settings memory reset. Import-only cameras must not advertise remote control.
- Reusable tests: `CRCameraTests/*`, `CREnginesTests/CaptureTimingTests.swift`, `CrickRoutesTests/CameraLinkTests.swift` (244 lines). Hardware-specific assumptions remain explicitly unverified in CAMERA_LINK.md.

### Speed gun — priority: retain a distinct bowler workflow

- `origin/feature/speed-gun:ios/Packages/CRCore/Sources/CRDomain/SpeedGun.swift`: speed estimate + likely range, six-ball HUD trend, median/fastest with sample sizes, non-overlapping-range comparison, spoken callouts, spell persistence and reconciliation.
- `ios/CrickRoutes/Features/SpeedGun/*`: setup, bowler linkage, live camera HUD, voice style/settings, spell summary, export/share. NewAnalysis and player profile expose entry points.
- Full post-record analysis is authoritative; mark live readings confirmed/updated/afterRecording/notConfirmed, exclude unconfirmed readings from statistics, never reconcile using simulated results. Preserve gap reasons and skipped count.
- Reusable tests: `CRDomainTests/SpeedGunTests.swift`, `CrickRoutesTests/SpeedGunAppTests.swift`, `CrickRoutesUITests/SpeedGunUITests.swift`.

### Android scoring — priority: cross-language compatibility and additional tests

- `origin/android:android/core-scoring` is a substantial Kotlin scoring engine, not the placeholder found in main. Its 16 golden fixtures, correction/error/JSON/journal/stats/replay fuzz tests are useful validation sources. The standalone Compose screen is a diagnostic scaffold, not another complete product UI to retain as the main app.
- Contract notes document unknown stroke -> `other`, unknown batting hand -> `UNKNOWN`; half-away-from-zero shot angle rounding with wrapping to −179…180; optional player field omission; full-second UTC writers. Any intentional TypeScript divergence needs an explicit compatibility decision.
- `Shot.kt` implements placement, mirrored handedness, half-open field regions, placedShots and ShotZones; current TypeScript `Ball.shot` is untyped and does not yet provide these helpers at audit time.
- `Match.kt` includes change log, overs phrases and corrected shot replay; `HouseRules.kt` includes presets and wallBall/header helpers. The reducer currently has rules, but complete UI controls must still expose them.
- `MatchJournal.kt` and `JournalTest.kt`: sequence counts, malformed/torn tail and replay semantics. SQLite durability does not itself prove compatibility with legacy file recovery.
- Share payload warning in `android/docs/CONTRACT_NOTES.md`: Swift compression called `.zlib` emits raw DEFLATE (RFC 1951), so cross-platform decode must use raw inflate. A true iOS-generated interoperability fixture remains necessary.

## Main-source features hidden by broad ledger rows

The older parity ledger predates active implementation and must be refreshed by feature owners. These are concrete source behaviors to keep in the acceptance checklist:

- Scoring: complete event corrections (ball, over bowler, roster swap), change log, retired hurt/return, wall/roof rules and custom presets, per-ball shot placement and wagon wheel, PDF/JSON/CSV/share-card exports.
- Teams/profiles: player identity and roles, batting/bowling style, format-separated career statistics and leaderboards, linked technique sessions and dismissal-to-net-clip links (`Features/Dismissals/*`, `CRDomain/SessionLinks.swift`).
- Analysis: complete delivery review including rejection, confidence and evidence, pitch calibration and length display, speed intervals/gaps, metrics, pattern cards and drills, progress history, recording guidance and promise/accuracy cards.
- Storage/video: keep-video choice, Photos save, session export, storage usage/delete controls, account-scoped records, backup import/recovery and interrupted job handling.
- Collaboration/cloud: scoring roles/ownership, contacts/invites, QR/share import, stable identity mapping, live follow with expiration/revocation, sync status and conflict recovery, junior privacy, account deletion.
- Capture: live speed mode and interruptions/thermal/backpressure handling are native requirements, alongside branch-only speed gun and Camera Link. A successfully generated Expo bundle alone does not validate them.

## Integration and cleanup sequence

1. Finish source inventory and preserve the three legacy work streams in reviewable commits/history. Avoid a blind merge in the dirty shared migration checkout.
2. Port their user-visible behavior into Expo/shared TypeScript or supported local native modules; preserve original tests as references and run cross-platform fixtures.
3. Verify shared test/type/lint/bundle gates and native build/device gates where available. Report unavailable hardware/account validation explicitly.
4. Merge the reviewed migration to main under the user’s existing authorization, then refresh refs. Do not mark replacement parity complete while requirements are unimplemented.
5. Delete only audited ancestor branches whose SHAs still match, plus integrated stream branches after ancestry to new main is proven. Keep active new feature/testing branches. Never force-delete a branch containing unpreserved unique work.

## Portable helpers delivered from this audit

- `packages/core/src/scoring/shots.ts`: typed placements, Swift-compatible angle normalization, handedness reflection, named field regions, corrected-match shot attribution and wagon-wheel totals. `tests/shots.test.ts`: four behavioral cases pass.
- `packages/core/src/scoring/transfer.ts`: team/match/handover QR/link format, compact events including corrections/house rules/shots, raw DEFLATE, CRC32, bounded decompression, private-field filtering, and identity-preserving team import planning. `tests/transfer.test.ts`: seven cases pass, including all sixteen golden match source records.
- `packages/core/tests/fixtures/swift-match-share.txt` was generated by the real baseline Swift `CRScoring.ShareCode.encode(.match(...), maxLength: nil)` from `contract/scoring/fixtures/correction-ball-edit.json` on 2026-10-12. The TypeScript decoder reads it. The inverse was also checked locally: a TypeScript-encoded correction match decoded successfully in Swift and restored all fourteen events. CRC32 detects corruption and is not an authorization/signature mechanism.
- Verification after helper implementation: full `pnpm test` passed **79 shared-core + 57 mobile tests**; shared-core `tsc --noEmit` passed. These numbers are a checkpoint in a concurrently changing workspace, not a final release claim. No native UI/device parity is implied.

## Cleanup completed

On 2026-10-12, root fetched origin and rechecked all 22 audited SHAs against live remote refs and origin/main ancestry. One atomic push with an explicit force-with-lease for each exact ref deleted the 22 integrated branches above. All unique-work refs remain preserved. No main code was changed by this cleanup.

## Final consolidation

PR #44 merged normally into main as `96ac357702e0f02f4f5fee3c329a86a69302f1f5`. The migration branch tree matched merged main, and232 shared/mobile tests passed again there. After fresh remote-SHA checks and ancestry proofs, an atomic leased deletion removed the remaining 7 integrated refs: android, camera-lab-research, camera-link, camera-link-phase1, feature/android-scoring-core, feature/expo-migration and feature/speed-gun. Together with the earlier 22,29 redundant refs were removed; main contains their preserved histories. The local checkout is on main. Future feature/testing work should use new branches.
