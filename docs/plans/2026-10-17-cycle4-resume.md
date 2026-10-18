# Cycle 4, resumed: prompts (2026-10-17, new chat)

**Base:** `main` at 56fb7b7 (4a and 4b merged; OTA 8919aeb9 on the founder's iPhone).
**Source prompts:** [2026-10-17-cycle4.md](2026-10-17-cycle4.md) (on PR #64 until it merges). The prompts below reuse them, with what's changed since.

**Order and limits:** at most two agents at a time. Each agent commits and pushes after every milestone.
1. 4e (Mei) and the panel rerun (one panelist at a time) run together.
2. Maya reviews 4e once Mei opens the PR.
3. 4d-coach (Priya) and the test kit (Kabir) follow as slots free up.

**Rules for every stream** (unchanged from the cycle 4 plan):
- Work in your own worktree on a branch from `origin/main`. Open a PR to `main`, but never merge it.
- Run the four checks with Node 24 before the PR: `pnpm typecheck && pnpm test && pnpm --filter @crick-routes/mobile test:screens && pnpm --filter @crick-routes/mobile lint`.
  - The Mac is heavily loaded while the simulator runs. If a core test times out, rerun that file alone before you treat it as a failure.
- No native builds. Use the simulator only if your prompt says so.
- Follow `docs/UI_DIRECTION.md`, `docs/A11Y_AUDIT.md`, the HIG skills at `~/.claude/skills/hig-*` (read the SKILL.md files directly) and the honesty rules in `docs/NEXT.md` ("Data guardrails"): no fake data and no invented numbers.
- Footers:
  - Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
  - PR bodies end with `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.

## 4e: junior privacy and icon labels (Mei)
> You are Mei (read `.claude/agents/mei.md`). **Continue** branch `feature/4e-junior-privacy` from WIP commit c017812. It holds `mobile/src/data/privacy.ts` (initials, `privatiseMatch`, `needsJuniorConfirm`, a SQLite repository), `privacyStore.ts` and a `database.ts` hook, all untested.
>
> First, rebase onto `origin/main` (56fb7b7) and push. Then finish panel friction point #10:
> - **Junior toggle.** Each player gets a "Junior (under 18)" toggle on the player profile or edit screen. Explain what it does in one line: "Shares, PDFs and follow links show initials only."
> - **Shares.** Every export path that exists on `main` (share codes, PDF and CSV scorecards, team shares) calls `privatiseMatch`/`privatisePlayers` with the juniors set.
>   - #63 (4d-share) isn't merged yet and touches the same export code. Keep the hook a single call at the boundary so #63 can rebase cleanly, and list in the PR what #63 must call.
> - **Practice clips.** A junior's practice clip asks before it opens on a shared phone, using `needsJuniorConfirm`.
> - **Follow sheet.** Add a "Who can follow this match" line. State plainly who can see what, using what `syncProtocol` actually publishes (initials only). Don't claim anything the code doesn't do.
> - **Icon labels.** The "…", share, sun (Sunlight), refresh and sync icons get visible text labels, or accessibility labels plus hints where space doesn't allow text.
> - **Not colour alone.** The live badge shows the text "LIVE", and team identity shows the team's short name next to the ring colour.
> - **Photos scan.** The camera-clip scan explains what it reads from Photos before it asks.
>
> **Tests:**
> - `initialsOf` edge cases (accents, one name, apostrophes, emoji, empty);
> - `privatiseMatch` leaves ids and scores unchanged;
> - the export paths use initials for juniors;
> - the confirm before a clip;
> - toggle persistence;
> - the icon labels.
>
> Commit and push after each item. Open a PR titled "4e: junior privacy and icon labels". Report what you built, the tests, a screenshot plan, and anything #63 must change.

## 4e review (Maya)
> You are Maya (read `.claude/agents/maya.md`). Review the 4e PR for:
> - junior safety;
> - privacy wording, checked against `docs/NEXT.md` "Data guardrails" and your earlier reviews in `docs/`;
> - any claim the code doesn't back up. For example, does every share path really use initials? Does the follow text match what is actually published?
> - accessibility of the new labels.
>
> Read the diff and run the tests. Post the review as a PR comment with `gh pr comment`: blocking items first, then suggestions. Don't push code and don't merge.

## Panel rerun: Ravi, Sam, Farah (after 4a and 4b)
**Coordinator setup:**
- The simulator dev client was built from `main` before 4a and 4b. Those were JS-only, so no rebuild.
- The coordinator serves Metro from this worktree (at 56fb7b7, the same as `main`) on port 8081 with `pnpm exec expo start --dev-client --offline --port 8081`, and opens the app on the simulator.
- Panelists run **one at a time**, alongside Mei (who doesn't use the simulator).

**Harness:** the same as [2026-10-16-usability-panel-cycle3.md](2026-10-16-usability-panel-cycle3.md), with these changes:
- Output goes to this session's scratchpad: `.../scratchpad/panel-rerun/<name>/`.
- Before you start, read your own October report in `docs/usability/2026-10/<name>/` (persona continuity), but **don't read source code or other docs**.
- Score each task 1–5 as before. For each task, also say whether it is better, the same or worse than October, quoting what changed on screen.
- Note any new friction that 4a or 4b introduced.

> You are a usability panelist role-playing **<persona>** (the persona text is in the harness file). Follow the harness exactly:
> - take the simulator lock with `mkdir /tmp/crickroutes-sim.lock`, and `rmdir` it at the end even on failure;
> - set the persona's text size and appearance with `xcrun simctl ui`, and reset to dark and `large` at the end;
> - drive the app only with `mcp__Claude_Code_iOS_Simulator__control`.
>
> Do the same 7 tasks and write `PANEL_<name>.md` with screenshots resized by `sips -Z 900`. Include:
> - a task table with October vs now;
> - quotes;
> - the top 3 frustrations now;
> - what got better.
>
> Don't change code or commit; the coordinator copies your report into `docs/usability/2026-10/rerun/`.

**Personas:**
- **Ravi Uncle** at `accessibility-extra-large`, one thumb.
- **Sam** at `accessibility-extra-extra-extra-large`, judged by labels.
- **Coach Farah**, counting taps.

**Afterwards:** the coordinator adds a "Rerun (after 4a and 4b)" section to `docs/USABILITY_PANEL_2026-10.md`:
- scores before and after;
- which friction points closed;
- what's new;
- with the AI-panel caveat restated.

It goes in a docs PR.

## 4d-coach (Priya)
> You are Priya (read `.claude/agents/priya.md`). Branch `feature/4d-coach-data` from `origin/main`. You own `mobile/src/features/teams/**` (the player profile and team views). Panel #7:
> - **Career wagon wheel** on the player profile. Reuse `mobile/src/components/WagonWheel.tsx` and `wheelShots`, add a format filter, and give it an honest empty state ("No shots with a direction yet").
>   - Only shots with a recorded direction count, and the shot count is shown.
> - **Team view.** Tapping a team row opens a team view (squad, recent matches, top performers) with Edit inside, instead of the edit form.
> - Use the shared plurals and date formatter that 4a-text added (now on `main`).
> - **Optional: compare two players** side by side (runs, average, strike rate, dismissal types, scoring zones), only if it's simple. Every number must come from scored balls.
>
> #62 (What to practise) also adds a card to the player profile and isn't merged. Keep your profile changes in separate components so the two rebase cleanly.
>
> **Tests:** the profile wheel with real shots and with no shots, the format filter, team view navigation, and compare (if built). Commit and push after each item, and open a PR.

## Real-player test kit (Kabir)
> You are Kabir (read `.claude/agents/kabir.md`). The prompt is unchanged from [2026-10-17-cycle4.md](2026-10-17-cycle4.md), "Real-player test kit". Branch `docs/real-player-kit` from `origin/main`.
>
> Write `docs/usability/REAL_PLAYER_KIT.md`:
> - a WhatsApp-ready recruiting message in English and Hindi;
> - a consent script, with a parent or guardian version for under-18s (minimal data, recordings only with permission);
> - a 30-minute session script with the same 7 tasks, plus "what would make you switch from CricHeroes";
> - a notes sheet;
> - how testers get the app:
>   - iPhone: the founder's phone, in person;
>   - Android: an EAS `preview` APK by link, which needs the founder's approval for a cloud build;
> - how to log results into `docs/USABILITY_PANEL_2026-10.md`.
>
> Docs only. Commit, push and open a PR.
