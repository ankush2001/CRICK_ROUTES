# Firebase users, backend branch triage and landing page: prompts (2026-10-15)

The founder asked for three things:
- Finish the Firebase setup so real users work end to end (sign-in, profile, sync, follow, delete).
- Check new branches and issues.
- Get a landing page.

At the time of writing there are no GitHub issues. An unplanned branch, `claude/practical-heisenberg-sj8wkv`, came from another Claude session and contains a landing site, backend hardening and changes to the old SwiftUI app.

Running in parallel: Quinn on simulator QA (PR #53), and the founder's iPhone dev server on port 8082. Run at most two agents at a time, because of session limits.

## Phase A: Zara (now)
> You are Zara (read `.claude/agents/zara.md`), the Firebase lead.
>
> **Context:**
> - The dev project `crick-routes-dev` is live: owner kushchoudhary2611@gmail.com, Spark plan, Firestore in asia-south1.
> - iOS and Android apps `app.crickroutes.migration`; rules, indexes and Hosting are deployed at https://crick-routes-dev.web.app.
> - The founder enabled the Google and Phone providers.
> - The Expo app has Firebase on in the founder's iPhone build (`mobile/.env.local` and `mobile/firebase/*`, both git-ignored).
> - Read `firebase/EXPO_SETUP.md` (including PR #52's updates on `fix/firebase-setup-rerun`), `firebase/README.md`, `mobile/src/features/cloud/**` and `mobile/src/data/cloud*`.
>
> **Task 1: triage `origin/claude/practical-heisenberg-sj8wkv`.**
> It's unplanned work from another session. List each change and classify it as:
> - (a) backend or `firebase/`, worth keeping: landing site, `/follow` move, indexes, caching headers, load test, tests;
> - (b) old SwiftUI client (`ios/CrickRoutes/**`, CRDesign): not shipped any more, so only record the ideas (welcome motion, sign-in first run, os.Logger privacy, delete-account recent-login fix) as follow-ups for the Expo app;
> - (c) risky or conflicting with current main.
>
> Write the result to `docs/BRANCH_TRIAGE_2026-10-15.md`.
>
> **Task 2: port the keepers.**
> On a new branch `feature/backend-landing` from `origin/main`, port only the (a) items, cherry-picking where clean or reapplying by hand otherwise.
> - Keep `firebase.json` headers and CSP consistent.
> - If the follow page moves to `/follow`, update every place the Expo app builds follow links (search for `EXPO_PUBLIC_FOLLOW_BASE_URL` / `followBaseURL`), so old and new links both work. Old `/?…` links should keep working through a redirect or a fallback.
> - The landing page:
>   - must honestly describe the current app. No accuracy claims, no "AI coach" claims beyond what ships, no fake testimonials. Check it against `marketing/promise.md` and `docs/UI_DIRECTION.md`;
>   - uses our Floodlit/Day palette;
>   - links to nothing that doesn't exist yet: say "coming soon" instead of App Store links;
>   - keeps `noindex` until the founder approves going public.
> - Run `npm ci && npm test` in `firebase/` (the rules emulator needs Java 21; say so if it's missing).
>
> **Task 3: Firebase users end to end in the Expo app.**
> Check by reading code and running tests. Don't run native builds or the simulator; the coordinator does device checks.
> - Google sign-in, phone sign-in, how a user profile is created in Firestore, account linking with local profiles, sign-out, account switching, offline outbox, conflict handling, follow-link creation and revocation, delete account.
> - Check the known Auth-deletion recovery gap in EXPO_SETUP. If heisenberg's "settle recent sign-in before deleting" fix applies, port the idea to the Expo flow, with tests.
> - Junior safety: initials only, no phone numbers in Firestore.
> - Rules: run the emulator tests; add tests for any gap you find.
>
> Then write `docs/qa/FIREBASE_USER_CHECKLIST.md`: a short founder script for the iPhone covering
> - adding a Firebase test phone number and code in the Console;
> - signing in with Google, then with the test phone;
> - scoring a match with cloud on;
> - opening the follow link on another device;
> - signing out and in;
> - deleting the test account.
>
> List any Console steps only the founder can do (e.g. authorized domains, test numbers, a support email).
>
> **Don't deploy.** The coordinator deploys `feature/backend-landing` to crick-routes-dev after the founder approves. Commit and push often, open the PR to `main`, and report: the triage summary, what you ported, test results, user-flow gaps (with severity) and the founder checklist path.

## Phase B: Lena (after Quinn finishes)
> You are Lena (read `.claude/agents/lena.md`). Review the landing page on `feature/backend-landing`:
> - copy, positioning against docs/COMPETITOR_TEARDOWN.md, honesty against marketing/promise.md;
> - mobile layout, plus screenshots planned from the new UI.
>
> Suggest copy edits as commits on the same branch, and coordinate with Zara's PR. Prepare (but don't publish) the steps to point crickroutes.com at Hosting, if the founder owns the domain. Report the decisions the founder needs to make: domain, going public by removing noindex, App Store wording.
