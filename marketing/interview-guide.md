# User interview guide and in-app survey (draft)

> **Current context — 2026-10-12:** Unpublished draft material originally written against the native client. The current product is the shared Expo app for Android and iPhone; Android standalone/emulator checks passed, iPhone testing is deferred, and store release is not established. Recheck every availability/privacy claim against [current parity](../docs/migration/parity.md) and [validation](../docs/migration/validation.md) before publication. Implemented beta analytics is not validated accuracy; Firebase is not provisioned.

**Status: draft, needs the founder's yes before anyone is contacted.** The founder recruits and
runs the interviews (agents don't message people). Based on Kabir's recommendation in
`docs/MARKET.md` ("Next research step"). Owner: Lena, with Kabir. Results go to Kabir for
`docs/MARKET.md`.

## Goals (from MARKET.md)
1. Is **technique ↔ match** ("why I got out", net clips next to match record) the top pull?
2. **Willingness to pay** at about ₹499/yr (India) and £4.99/month (UK) for extras, given that
   scoring and own stats stay free.
3. Do **parents accept on-device video** of their child, and what would make them comfortable?
Plus: which message leads the launch (scoring trust, the promise, or nets).

## Who (8–10 people, 30 minutes each)

| Group | How many | Persona | Where to find them (founder) |
|---|---|---|---|
| Indian club or turf batters | 3 | P1 | Founder's club, a turf group |
| UK club batters | 2 | P2 | Diaspora contacts, friends of friends |
| Academy coaches | 2 | P4 | Local academies |
| Parents of juniors | 2 | P3 | Through coaches; **interview the parent, not the child** |
| (optional) Scorer / league organiser | 1 | P5 | Club scorer |

**Consent and privacy**
- Tell people what it's for and how long it takes; ask before recording; notes are kept by the
  founder, with names replaced by codes (B1, C1, P1…) in anything shared with the team.
- **No under-18s interviewed.** If a child is present, they can listen; questions go to the parent.
- No recording of anyone's screen or contacts. Delete recordings after notes are written.
- Thank-you: early beta access (₹0). Any gift card is spend and needs the founder's yes.

## Recruiting message (founder sends personally)
> Hi [name], I'm building a cricket app for club players: scoring, your stats, and looking back at
> net videos, with no ads. Could I ask you about how you play and practise? 30 minutes, call or
> in person, no selling. You'd get early access to the beta. Happy to fit around your weekend.

## Interview script (30 minutes)

**Warm-up (3 min)**
1. Tell me about your cricket right now: where, how often, what format?

**Matches and scoring (7 min)**
2. Walk me through the last match you played. Who scored it, and how? What happened to the
   scorecard afterwards?
3. When did scoring or stats last annoy you? What did you do about it?
4. Do you look at your own stats? Where? What do you wish you could see?

**Practice and nets (8 min)**
5. Tell me about your last net session. Did anyone film it? What happened to the video?
6. Think of the last time you got out in a match. Do you know why? How did you work it out?
7. If you could link that dismissal to your net videos, what would you want to see?
   *(Listen for the technique ↔ match pull. Don't pitch the feature.)*

**Coaches only**
8c. How do you give feedback on video today? How many players, how much time? What do parents
    ask you for?

**Parents only**
8p. Has your child been filmed at nets? Where did the video go? What would make you comfortable,
    or uncomfortable, with an app analysing it? (Probe: on the phone vs uploaded, who can see it,
    deleting it.)

**Trust and money (7 min)**
9. What do you think of the scoring apps you've used? What would make you switch?
10. Scoring and your own stats would always be free, with no ads. Would you pay for anything
    beyond that? What, and how much would feel fair? *(Only then:)* How does ₹499 a year
    [UK: £4.99 a month] sound for [the thing they named]?
11. If an app said "not measurable" instead of giving a number, how would you feel about it?

**Show the app (optional, 5 min, on the founder's phone)**
12. Show scoring and a share card, then the analysis beta. "What do you expect this to tell you?"
    Note confusion, not compliments.

**Wrap-up**
13. Who else should I talk to? Can I invite you to the beta?

## Notes template (one per interview)

| Field | |
|---|---|
| Code, group, city, date | |
| Plays / practises | |
| Tools today | |
| Biggest pain (their words) | |
| Reaction to technique ↔ match (strong / some / none) | |
| Willing to pay? What for, how much | |
| Parent comfort with on-device video (parents) | |
| Reaction to "not measurable" | |
| Best quote (with permission) | |
| Follow-up / beta invite | |

**Synthesis (Kabir):** after 5 and after 10 interviews, tally the three goals, list the top 3
pains in users' words, and propose the lead message for `launch-plan.md`.

---

## Short in-app survey (5 questions)

**When:** after a tester has used the app for a week (TestFlight beta first), shown once, easy
to dismiss, never during scoring.
**How, without tracking SDKs** (founder/Dev decision):
- (a) **In-app screen** whose answers the user sends themselves through the share sheet or email
  (₹0, nothing collected automatically); or
- (b) once Firebase is live, answers written to Firestore **only after the user taps Send**, with
  no device IDs attached, and named in the privacy policy.
I recommend (a) for the beta.

1. **What do you use Crick Routes for most?** Scoring matches · My stats · Net-session videos ·
   Sharing cards · Just looking
2. **What would you miss most if it disappeared?** (free text, optional)
3. **How much do you trust the numbers in the video analysis (beta)?** Not at all · A little ·
   Mostly · Fully · Haven't tried it
4. **If you could add one thing, what would it be?** Why I got out (dismissals linked to net
   clips) · Live score links for family · Ball tracking / pitch map · Coach feedback on clips ·
   Something else: ___
5. **Would you pay for extras beyond the free scoring and stats?** No · Maybe, up to ₹199/yr ·
   Up to ₹499/yr · More, if it's really useful *(UK/AU/US storefronts: local currency)*

Footer: "Answers are optional and anonymous unless you add your name. Thank you."
