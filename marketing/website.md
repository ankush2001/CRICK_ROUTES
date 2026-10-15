# Website: landing page review and crickroutes.com steps (draft)

**Status (2026-10-15): built, not deployed, not public.** The page is `firebase/hosting/index.html`
(plus `privacy.html`, `404.html` and `assets/`) on `feature/backend-landing` (PR #54). It replaces
the earlier copy-only draft in this file, which described a waitlist and the old SwiftUI app.
Owner of the copy: Lena. Honesty and privacy review: Maya. Hosting and headers: Zara.

**Nothing here is published, bought or configured.** Deploying, going public, the domain and a
contact address each need the founder's yes, separately.

## Site rules (these keep the promise true)

- No ads, no analytics, no cookies, no third-party scripts or fonts. `firebase/tests/site.test.js`
  enforces this, along with the strict CSP.
- `noindex` everywhere (header, meta tag, `robots.txt`) until the founder approves going public.
- No store, TestFlight, email or form links until they exist. The page says "Coming soon".
- Feature sections describe only what the Expo app on `main` does. Anything with code but no
  device or accuracy acceptance goes under **Coming next**, labelled.
- Words to avoid: `promise.md` §4. No accuracy figures. Beta stays beta.

## Copy review (Phase B, 2026-10-15)

I checked Zara's page against `promise.md`, `docs/migration/parity.md`, the app source in
`mobile/src/features/` and `docs/COMPETITOR_TEARDOWN.md`. It was already honest and on-palette.
Changes, each as its own commit on `feature/backend-landing`:

| Change | Why |
|---|---|
| Pitch placement and ball speed moved from the "Net sessions" feature list to **Coming next**, tagged "In testing". | Both have beta code in the Expo app (calibration taps, ranged speed, "not validated against a radar gun" note), but parity.md lists device and accuracy acceptance as open, the iPhone native camera linkage is still unverified, and `marketing/README.md` says to publish only what's verified in a release build. |
| New tick under Net sessions: **From the match back to the nets** (link a practice clip to a scored dismissal; "You choose the clip"). | It ships (`features/dismissals`), and the teardown's summary point 4 says nobody joins match data to nets video for the same player. Worded so it doesn't suggest automatic matching. |
| **No account needed** added to the hero small print and the scoring list. | Teardown summary point 5: NV Play, Play-Cricket and CricClubs gate on an account; CricHeroes uses phone sign-in. Ours scores with no account. |
| Features heading "Three jobs, done properly." became "Score it. Study it. Follow it live." | "Done properly" oversells a beta. The new line names the three things plainly. |
| Phones: shorter hero pitch illustration, and `scroll-padding-top` so `#features` / `#faq` don't land under the sticky bar. | At 375 px the decorative pitch pushed the features about a full screen down. |

Kept as is: "Fix any ball, even after the match" (the teardown's most-repeated rival complaint),
the promise block, the "What we won't claim" box, the FAQ, and the live-follow section. Live follow
is real code, but it needs Firebase deployed for production users, which is part of "coming soon".

Positioning notes for later (not on the page yet): Manhattan and worm charts are table stakes
for rivals and we don't have them, so don't invite a feature-by-feature comparison. Don't name
competitors in public copy.

## Screenshots for the site (planned, not captured)

The page has no app screenshots on purpose: the old ones showed the SwiftUI app. Add them once
the new UI (PR #48, `feature/expo-ui-recovery`) is on `main`, in this order:

1. Scoring pad mid-over, with Undo visible. Caption strip: "Example match".
2. Edit a past ball, with the "Edited" mark.
3. Net session analysis with a confidence badge and a "not measurable" row. Founder's own clip
   only, on a real phone, never the simulated example sessions.
4. Dismissals list with a linked practice clip.

Rules: as in `screenshots-plan.md` (example data labelled, no identifiable minors, dark
"Floodlit" appearance). On the site: WebP, under 120 KB each, `loading="lazy"`, `width`/`height`
set and real `alt` text. `site.test.js` already checks the size budget and alt text.

## crickroutes.com: steps (prepared, not done)

**Ownership check (2026-10-15):** `whois` at the .com registry returns *No match for
"CRICKROUTES.COM"*, so it isn't registered, and the founder doesn't own it yet. Registering it costs money, so
it's the founder's call. Check availability again on the day, since this can change.

If the founder registers it (any registrar), these are the steps. Each runs only after a yes.

1. **Pick the Firebase project.** Hosting is set up on `crick-routes-dev` today. A public domain
   would normally point at a production project, not the dev one. *Founder/Dev decision.*
2. **Deploy the site** to that project: `firebase deploy --only hosting` from `firebase/`
   (the coordinator does this; Lena doesn't deploy).
3. **Add the custom domain:** Firebase console › Hosting › *Add custom domain* › `crickroutes.com`,
   and tick *redirect* for `www.crickroutes.com` → `crickroutes.com`.
4. **Verify ownership:** add the **TXT** record the console shows at the registrar's DNS.
5. **Point the domain:** add the **A** records (and any other records) the console shows, exactly
   as shown. Don't copy IP addresses from old docs. Remove any registrar parking records for
   `@` and `www`.
6. **Wait for the certificate.** Firebase issues the HTTPS certificate itself, which can take up
   to a day. Check `https://crickroutes.com/` and `https://crickroutes.com/follow?m=test`.
7. **Point the app's follow links at it** (optional): set `EXPO_PUBLIC_FOLLOW_BASE_URL=https://crickroutes.com`
   for the next build (`mobile/app.config.ts`). Links already shared on `*.web.app` keep working,
   because both hosts serve the same site.
8. **Update the site tests on purpose:** `site.test.js` forbids `crickroutes.com` and a canonical
   URL in the pages while the domain is unconfirmed. Once it's live, add `<link rel="canonical">`
   and `og:url` and change that test in the same PR.

Not needed: Firebase Auth "authorized domains". The website has no sign-in; the follow page
reads public match data without signing in.

**Email** (`hello@crickroutes.com` or similar) needs a mail provider for the domain, which may
cost money. Until there's a confirmed, monitored address, the site and the privacy page carry no
contact address.

## Going public: checklist (founder's yes first)

1. Founder approves the copy on the deployed dev URL, on a phone and on a desktop.
2. Maya reviews the privacy page; the founder approves it and adds a contact address.
3. Remove `noindex`: the `**` `X-Robots-Tag` header and the landing-page entries in
   `firebase.json`, the robots meta tags in `index.html`/`privacy.html`, and `Disallow: /` in
   `robots.txt`. **Keep** `noindex` on `/follow`, `/follow.html` and `/m/**`. Update the
   noindex test in `site.test.js` in the same PR.
4. Add a sitemap with `/` and `/privacy` only.
5. When the app is in a store, replace "Coming soon" with the official store badge and link,
   and update the "no store links" test.
