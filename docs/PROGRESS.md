# Progress log

> **Current context — 2026-10-12:** The dated rows below are historical native-client progress. Current source consolidation is merged into main: 232 TypeScript tests, 6 screen tests and a standalone Android emulator smoke passed; iPhone validation is deferred and remote CI is billing-blocked. Full evidence and remaining acceptance are in [validation](migration/validation.md).

The team lead (Claude) checks in every hour. It merges finished workstreams, runs the tests,
relaunches the app on the iPhone 18 Pro simulator, starts the next workstream, and writes one
line here. Newest first. For milestone summaries see [CHANGELOG.md](../CHANGELOG.md); for who
owns what see [TEAM.md](TEAM.md).

| When | What happened | Tests | App relaunched |
|---|---|---|---|
| 2026-09-30 17:05 | App tests merged (PR #12): 112 unit + 6 UI tests, sandbox, account-deletion fix. Next streams planned in docs/NEXT.md. | 403 ✅ CI ✅ | yes |
| 2026-09-30 06:30 | Accounts (PR #7) and scoring collaboration + shot map (PR #8) merged after CI; a sheet-presentation bug from onboarding found and fixed during integration. Installed on the iPhone. | 290 ✅ CI ✅ | yes |
| 2026-09-29 20:45 | Live-match card merged (PR #3). Me tab (stream F) built, checked on simulator, PR #4 open. | 202 ✅ CI ✅ | yes |
| 2026-09-29 16:00 | Stream D (teams & stats) merged via PR #2 (CI green + local check). Hourly check-ins stopped at the user's request. | 189 ✅ CI ✅ | yes |
| 2026-09-29 15:25 | Stream C (match scoring) merged via PR #1 — CI green + local check (scored a ball, undo). Stream D (teams & stats) starting. | 189 ✅ CI ✅ | yes |
| 2026-09-29 15:00 | Simulators cleaned to a single iPhone 17 Pro; 11 GB free. Stream C (match scoring UI) restarted; stream D queued after it. | 189 ✅ | yes |
| 2026-09-29 14:35 | Disk full (102 MB free) — streams C and D stopped before their first commit; project build caches cleared. Check-ins now wait for ≥ 8 GB free. | 189 ✅ | yes |
| 2026-09-29 14:20 | Stream A (batting analytics) merged as m7 — Skills, drills, Review Deck. Streams C (scoring UI) and D (teams & stats UI) started. | 189 ✅ | yes |
| 2026-09-29 08:45 | Stream B (scoring engine) merged as m6. Stream A paused at usage limit — resumes next check-in. | 148 ✅ | no |
| 2026-09-29 08:25 | Hourly check-ins scheduled. Streams A (batting analytics) and B (scoring engine) running. | 59 ✅ | yes |
