# Launch plan (draft)

> **Current context — 2026-10-12:** Unpublished draft material originally written against the native client. The current product is the shared Expo app for Android and iPhone; Android standalone/emulator checks passed, iPhone testing is deferred, and store release is not established. Recheck every availability/privacy claim against [current parity](../docs/migration/parity.md) and [validation](../docs/migration/validation.md) before publication. Implemented beta analytics is not validated accuracy; Firebase is not provisioned.

**Status: draft, needs the founder's yes.** Every step that publishes, posts, messages people
outside the team, or spends money needs its own yes from the founder. Owner: Lena (Growth), with
Kabir (research). Personas are from `docs/MARKET.md` §1.

## The one-line story
**Score your matches, own your stats, and look back at your nets, with no ads.** Lead with
scoring trust and the promise; verify release acceptance before describing either as shipped. Show video analysis as an honest beta.

## Before anything: what blocks a launch

| Blocker | Why | Who decides | Cost |
|---|---|---|---|
| **Paid Apple Developer Program** | Needed for TestFlight, the App Store, Sign in with Apple and push. Without it, the app only runs on the founder's phone via Xcode and expires every 7 days. | Founder | US$99 a year (or the local price Apple shows; check at enrolment) |
| App name | Has to be chosen and reserved in App Store Connect | Founder (see app-store-listing.md §1) | ₹0 |
| Privacy policy + support page | Required for every app | Founder (where to host) | ₹0 on a free host |
| Privacy manifest, encryption flag | Required in the build | Dev | ₹0 |
| Firebase on or off for the first store build | Changes the privacy label and what we can promise (sync, live links) | Founder + Dev | ₹0 on Spark for Google sign-in and Firestore |
| "Upload" wording in the analysis flow | It says "Uploading video" though nothing uploads | Mei/Maya | ₹0 |

**iPhone-only caveat (India):** most Indian players use Android (MARKET backlog item 24). Until
Android exists, the India launch targets players and clubs where someone scores on an iPhone.
Expect slower word of mouth than an Android launch, and don't judge the product on India
download numbers alone.

## Phases

### Phase 0: now, ₹0 (weeks 1–2)
- Founder uses m22 at his own nets and matches; Quinn keeps it installed.
- Run the 8–10 user interviews (`interview-guide.md`). They tell us which message leads.
- Collect 15–30 interested people for the beta list, by personal message from the founder (not
  posts), with their OK to be contacted.
- Finish: name decision, privacy policy, store copy review by Maya.

### Phase 1: friends-and-club beta via TestFlight (weeks 3–5) — **needs the paid account**
- **Internal testing** (up to 100 people added as App Store Connect users) needs no review;
  **external testing** (public link, up to 10,000) needs a light Beta App Review. Start external
  with one club: 20–40 testers.
- Who: the founder's club, one turf/box-cricket group, one academy coach (P4) with **adult**
  players or parents only (no junior video in the beta), 3–5 UK/AU diaspora contacts.
- A testers' WhatsApp group run by the founder (he's the sender, not the app).
- Ask for three things each week: score a match, edit a ball, make a share card; plus one net
  clip of themselves.
- Exit criteria: 10+ real matches scored with no lost data, crash-free sessions ≥ 99% (from
  TestFlight), and at least 5 testers saying they'd tell their team.

### Phase 2: India soft launch (weeks 6–8, then ongoing)
- App Store availability: **India only** at first (set per country in App Store Connect).
- Target 2–3 cities where the founder or testers have clubs (for example Bengaluru, Pune, Delhi
  NCR, Hyderabad).
- Channels below; aim for clubs and turfs, not mass reach.
- Go/no-go for Phase 3: week-4 retention from App Store Connect (opt-in users) holding steady,
  ratings ≥ 4.3, and no unresolved data-loss reports.

### Phase 3: UK, Australia, US (after the India soft launch)
- Add storefronts one at a time. Localise keywords (UK: club cricket, league; AU: club, grade).
- Start with South Asian diaspora clubs and families (MARKET: 103k South Asian Australians
  registered; UK 2.5M active players), and junior-heavy clubs **only after junior-safe mode (#9)**,
  because of ECB safeguarding and DPDP.
- Live links (needs Firebase) are the strongest pitch for grandparents abroad (P6). Market them
  only once they're shipped.

## Channels

| Channel | How (₹0 first) | Persona | Notes and guardrails |
|---|---|---|---|
| **Club outreach** | The founder brings the app to his own club's scorer; a one-page "how to score your next match" PDF; offer to help score the first match | P5, P1 | The scorer is the key person: if they switch, the whole club sees our scorecards |
| **Academies and coaches** | Ask 3–5 coaches to try it with adult players or parents first; show the confidence badge and "not measurable" honesty | P4, P3 | No junior video in marketing. Don't promise coach tools that aren't built (coach review links are backlog item 9) |
| **WhatsApp communities** | Share cards posted by players themselves are the loop; the founder shares in groups he's already in | P1, P6 | No bulk messaging, no buying lists, no auto-messages from the app (the app never sends messages itself) |
| **Instagram** | One account; posts from `social-starter.md`; reels of the founder at nets (himself only) | P1, P2 | No paid boosts without a yes. Example data labelled in every image |
| **Cricket coaches (content)** | Short "one thing to fix" tips from coaches, credited, with their permission | P1, P2 | Their words, their consent; no claims that the app diagnoses technique |
| **Local leagues and turfs** | Offer free scoring help for a weekend turf tournament; QR poster at the turf desk ("score this match free, no ads") | P5, P1 | Posters/flyers cost money (small budget). Get the venue's OK |
| **Store page** | Search: subtitle and keywords; screenshots | All | First-party only (App Store) |

## Rough 8-week calendar

| Week | Product / ops | Marketing | Research | Needs founder yes |
|---|---|---|---|---|
| 1 | Name decision; privacy policy drafted | Finalise these drafts after Maya's review | Recruit interviewees | Name; interviews outreach |
| 2 | Privacy manifest, upload wording fix | Instagram handle checked (not created) | Interviews 1–5 | — |
| 3 | **Enrol in Apple Developer Program**; reserve name; first TestFlight build | Testers' WhatsApp group; "What to Test" text | Interviews 6–10 | **Paid account (US$99/yr)** |
| 4 | Beta fixes | Capture screenshots (plan in `screenshots-plan.md`) | Synthesise interviews; pick lead message | — |
| 5 | Beta fixes; Firebase decision for 1.0 | Website/waitlist live (if approved) | 5-question survey to testers | Publishing the website |
| 6 | Submit 1.0 (India only) | Store listing final; Instagram posts 1–4 | — | **Store submission and copy**; social account + posts |
| 7 | Watch crashes and reviews daily | Club and turf outreach; posts 5–7 | Follow-up calls with 3 active users | Any spend (flyers, Apple Ads test) |
| 8 | 1.0.1 fixes | Posts 8–10; review what worked | KPI review against targets below | Phase 3 timing |

## KPIs (no third-party tracking SDKs)

Everything comes from **App Store Connect** and **TestFlight** (first-party, consistent with the
no-ads promise) plus direct conversations. No analytics SDK, no attribution SDK, no ad pixels, on
the website either.

| KPI | Source | Early target (India soft launch, first 4 weeks) |
|---|---|---|
| Product page views → downloads (conversion rate) | App Store Connect › Analytics | ≥ 25% (we'll learn the real baseline) |
| First-time downloads, by source (search, browse, web referrer) | App Store Connect | 300–500 (directional) |
| Downloads per channel | **App Store campaign links** (`pt`/`ct` tokens on our store link, first-party) for each club, poster and post | Know which 2 channels work |
| Active devices; day-1 / day-7 / day-28 retention | App Store Connect (only users who opt in to share with developers) | Day-7 ≥ 25% |
| Crashes per session | App Store Connect / TestFlight (opt-in) | Crash-free ≥ 99% |
| Ratings and reviews | App Store | ≥ 4.3 average; reply to every review |
| Matches scored | **Not measurable** without telemetry. Ask testers; count share cards we see in groups | Qualitative |
| Beta feedback | TestFlight feedback, WhatsApp group | 20+ pieces of feedback |
| Interview signal | `interview-guide.md` | Clear top job, price reaction, parent comfort with on-device video |

We accept that some numbers are unknowable without tracking. That's part of the promise.

## Budget

**Every rupee needs the founder's yes.** Nothing is booked or bought.

**₹0 plan (default):** founder-led club outreach, WhatsApp groups he's already in, organic
Instagram, the store page, free website hosting (Firebase Hosting Spark or GitHub Pages), free
interviews (thank-you is early access).

**Small-budget options** (pick any, each separately):

| Item | Rough cost | What it buys | Note |
|---|---|---|---|
| Apple Developer Program | US$99/yr | TestFlight + App Store | **Required for any launch**; not optional marketing |
| Domain name | ≈ ₹800–1,500/yr | A clean URL for the privacy policy and waitlist | Optional; free subdomains work |
| QR posters/flyers for 3–5 turfs and clubs | ≈ ₹1,000–3,000 | Local scorer reach | Venue's permission needed |
| Interview thank-yous | ≈ ₹300–500 per person, 10 people | Faster recruiting | Gift cards; or ₹0 with early access |
| Apple Ads (App Store search ads) test | ≈ ₹5,000 over 4 weeks | Learn which keywords convert | First-party Apple ads with no SDK in our app; still "ads", so check the optics with the founder |
| Instagram boost on 1–2 best posts | ≈ ₹2,000–5,000 | Reach in 2 cities | No Meta pixel on our site, ever |
| Radar gun for speed validation | — | Not marketing; belongs to Vision Lab (SPEED.md) | Listed so it isn't double-counted |

Suggested if the founder wants any spend: **developer account + posters (≈ ₹2,000)** first; ads
only after organic channels show which message works.
