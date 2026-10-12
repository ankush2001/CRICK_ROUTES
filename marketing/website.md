# Landing page copy (draft)

> **Current context — 2026-10-12:** Unpublished draft material originally written against the native client. The current product is the shared Expo app for Android and iPhone; Android standalone/emulator checks passed, iPhone testing is deferred, and store release is not established. Recheck every availability/privacy claim against [current parity](../docs/migration/parity.md) and [validation](../docs/migration/validation.md) before publication. Implemented beta analytics is not validated accuracy; Firebase is not provisioned.

**Status: draft, needs the founder's yes.** Copy only: no site is built or published. Publishing
it, the domain, and where waitlist sign-ups are stored are all founder decisions. Owner: Lena.

**Site rules (to keep the promise true):** no ads, no analytics or tracking scripts, no
third-party pixels, no cookie banner needed because there are no cookies. Fonts self-hosted or
system. Example data on the page is labelled. No photos of identifiable children.

---

## Hero

**Headline:** Score your matches. Own your stats. Look back at your nets.

**Sub:** Crick Routes is a cricket app for club, turf and academy players. No ads. Your own stats,
free forever.

**Primary button:** Join the waitlist
**Secondary link:** See what's in the app ↓

**Image idea:** iPhone showing the scoring pad mid-chase, with a small "Example match" label;
beside it, a share card (players by initials). Dark "floodlit" background.

**Small print under the hero:** Android and iPhone app in development. Android test builds are available; iPhone testing and store release are pending.

---

## Features

### Score ball by ball, and trust it
A one-thumb scoring pad with Undo always on screen. Every ball is saved the moment you score it,
so a dead phone doesn't cost you the match. Works without internet.

### Fix any ball, even after the match
Wrong bowler for three overs? Fix it in one place. Every change is logged and marked "Edited"
for everyone in the match.

### Career stats that are yours
Batting and bowling careers, form, wagon wheels and leaderboards. Export any scorecard as a PDF
or CSV.

### Share the knock
Cards for WhatsApp and Instagram: the match, an innings or a best knock. Players are shown by
their initials.

### Look back at your nets (beta)
Record a net session or pick a video. On-device analysis (beta) finds each delivery and measures
your first movement, stride, head stability and balance, and shows how sure it is and how many
balls each number is based on. It's in beta, and it doesn't track the ball yet.

### Your videos stay on your phone
Analysis runs on your iPhone. Videos leave it only if you share, save or export them.

---

## Coming next

*Not in the app yet. We'll only ship each one when it works.*
- **Sign in with Google and sync** your teams and matches between devices.
- **Live score links** your family can open in a browser, no app needed.
- **Ball tracking:** first the pitch map, then line, length and speed, each only after it passes
  our accuracy checks.

---

## Our promise

(From `promise.md` §3.)
- **No ads, ever.** Not in the app, not on this site.
- **Your stats, free forever.** Scoring, scorecards and career stats never go behind a paywall.
- **Your videos stay on your phone** unless you choose to share them.
- **Honest numbers.** Every measurement shows how sure it is, and "not measurable" beats a guess.

---

## FAQ

**Is it free?**
Yes. There are no ads and no in-app purchases today. Scoring, scorecards and your career stats
will always be free. If we add a paid plan one day, it will only add new things.

**Does it work offline?**
Scoring, stats, backups and video analysis all work without internet.

**Is the video analysis accurate?**
It's a beta. Every number shows a confidence level and how many balls it's based on, and we
haven't yet checked it against labelled clips, so we don't quote an accuracy figure. When we do,
we'll publish how we measured it.

**Does it track the ball, show a pitch map or measure speed?**
Not yet. We're working on it, and it will only appear in the app once it passes our accuracy
checks. Until then the app says "not measurable".

**Where do my videos go?**
Nowhere, unless you choose. They stay inside the app on your phone. You can save one to Photos or
export it yourself.

**Can my child use it?**
Children can use it with a parent. Please only record your own child, with their agreement, and
keep videos private. A junior-safe mode with parent consent is planned.

**Android?**
Planned. Join the waitlist and tick "Android" to hear when it's ready.

**Can I delete my data?**
Yes, from inside the app: delete your account and its data at any time.

**Who makes it?**
[Founder's short bio, written by the founder.]

---

## Waitlist call to action

**Headline:** Be first on the beta

**Text:** We're starting with a small group of clubs and players. Leave your email and we'll
invite you when there's a place.

**Fields:** email (required) · city · "I mostly…" (score matches / bat at nets / coach / I'm a
parent) · iPhone or Android
**Consent line (required checkbox):** "Email me about the Crick Routes beta. I can unsubscribe any
time." No pre-ticked boxes.
**Button:** Join the waitlist
**After submit:** "Thanks. We'll be in touch, and only about the beta."
**Footer:** Privacy policy · Support · Contact

**Where sign-ups go (founder decision):** (a) Firestore with the existing Firebase project
(first-party, free on Spark; needs Firebase set up), (b) a plain `mailto:` link (₹0, no data
stored by us), or (c) a form service (adds a third party, so it must be named in the privacy
policy). I recommend (a), or (b) until Firebase exists.

## Page meta
- **Title:** Crick Routes: cricket scoring and net sessions, no ads
- **Description (≤ 155 chars):** Score matches ball by ball, own your career stats and look back
  at your net sessions on your iPhone. No ads. Your own stats free forever.
