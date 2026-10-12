# "Our promise" copy (#13)

> **Current context — 2026-10-12:** Unpublished draft material originally written against the native client. The current product is the shared Expo app for Android and iPhone; Android standalone/emulator checks passed, iPhone testing is deferred, and store release is not established. Recheck every availability/privacy claim against [current parity](../docs/migration/parity.md) and [validation](../docs/migration/validation.md) before publication. Implemented beta analytics is not validated accuracy; Firebase is not provisioned.

**Status: draft, needs the founder's yes before it goes in the app, on the store or on the web.**
The promise itself ("no ads, your own stats free forever") was approved by the founder on
2026-09-30 (DECISIONS.md, idea #13). This file is the wording for Mei's in-app screen, plus
short versions for the store and the website. Owner: Lena. Honesty review: Maya.

Each line below is true of build m22. The note under each point says why, so it can be
re-checked whenever the app changes.

---

## 1. In-app screen (Me › Our promise)

**Headline:** Our promise to you

**Intro (one line):** Crick Routes is built for players, not advertisers.

1. **No ads. Ever.**
   There are no ads in Crick Routes, and no advertising or tracking code inside the app.
   *Why it's true:* no ad, analytics or Crashlytics SDK is linked (m19); the only third-party
   code is Firebase Auth, Firestore and Google Sign-In, and they're off until Firebase is set up.

2. **Your stats, free forever.**
   Scoring your matches, your scorecards and your career stats will always be free.
   *Scope:* scoring, scorecards, edits, backups, export, career stats, leaderboards and share
   cards. If a paid plan comes later (MARKET.md option B), it can only add new things, never put
   any of these behind it.

3. **Your videos stay on your phone.**
   Analysis runs on your iPhone. Your videos leave it only if you choose to share, save or
   export them.
   *Why it's true:* the on-device engine reads the file locally; sync mirrors teams, players and
   matches only; Photos is add-only and only on request. **Watch-out:** the "Upload and analyse"
   step is simulated and should be renamed (app-store-listing.md §10).

4. **Honest numbers.**
   Every measured number shows how sure we are and how many balls it's based on. If we can't
   measure something, we say "not measurable" instead of guessing. Example data is always
   labelled.
   *Why it's true:* confidence badge on every measured number (m17); pitch map, line, length and
   speed show "not measurable" with the on-device engine; "Example" and "Simulated" tags.

5. **Your data, your call.**
   Export your scorecards as PDF or CSV, and delete your account and its data from the app at any
   time.
   *Why it's true:* PDF/CSV export (m20); delete account and data, confirmed twice (m14; cloud
   data too when Firebase is on, m19).

**Footer (small):** Analysis is in beta. We'll tell you here if anything in this promise ever
changes, and the "free forever" part won't.

> Note for Mei: keep points 1–4 if space is tight; point 5 is optional. Don't add an accuracy
> claim to "Honest numbers" until the evaluation set (#1) reports one.

---

## 2. Short version for the App Store

For the promotional text (170 characters) or the top of the description:

> No ads. Your own stats free forever. Your videos stay on your phone unless you share them. Honest numbers that show how sure they are.

(134 characters.)

## 3. Short version for the website

**Our promise**
- **No ads, ever.** Not in the app, not on this site.
- **Your stats, free forever.** Scoring, scorecards and career stats never go behind a paywall.
- **Your videos stay on your phone** unless you choose to share them.
- **Honest numbers.** Every measurement shows how sure it is, and "not measurable" beats a guess.

> "Not on this site" is only true if the website has no ad or tracking scripts. See website.md.

## 4. Words to avoid

| Avoid | Why | Use instead |
|---|---|---|
| "accurate", "precise", "AI-powered insights", "pro-level" | Accuracy isn't validated yet | "measures", "beta", "shows how sure it is" |
| "100% private", "secure" (unqualified) | Overclaims; sync sends match data when on | "Your videos stay on your phone" |
| "ball tracking", "pitch map", "speed gun" as features | Not shipped | Only under "Coming", clearly separate |
| "free" (unqualified) | The promise covers your own stats, not every future feature | "Your stats, free forever" |
| "unlimited analysis" | True in practice, but reads as a pricing promise beyond what was approved | Ask the founder first |
