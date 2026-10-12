# App Store listing (draft)

> **Current context — 2026-10-12:** Unpublished draft material originally written against the native client. The current product is the shared Expo app for Android and iPhone; Android standalone/emulator checks passed, iPhone testing is deferred, and store release is not established. Recheck every availability/privacy claim against [current parity](../docs/migration/parity.md) and [validation](../docs/migration/validation.md) before publication. Implemented beta analytics is not validated accuracy; Firebase is not provisioned.

**Status: draft, needs the founder's yes.** Nothing here is submitted. Submitting needs the paid
Apple Developer account, and the founder must approve the name and the copy first.
Owner: Lena (Growth). Reviewer for honesty: Maya. Written 2026-10-02 against build **m22**
(`m22-keep-videos-speed`, version 0.1, build 1).

**Honesty rules used here**
- Only what the m22 build does is described as available.
- On-device analysis is called **beta** every time, with no accuracy figures.
- Ball tracking, the pitch map and speed are listed under "Coming", apart from everything else.
- Google sign-in, sync and live links need Firebase, which isn't set up, so they're "Coming" too.
- No competitor is named in any public copy. (Comparisons stay in `docs/MARKET.md`.)

---

## 1. App name

App Store limit: **30 characters** for the name, **30** for the subtitle. The name and subtitle
are both indexed for search, so words used there don't need repeating in the keywords.

| # | Option | Store name (chars) | Clash check (web search, 2026-10-02) | For | Against |
|---|---|---|---|---|---|
| **1** | **Crick Routes** (recommended) | `Crick Routes: Cricket Scorer` (28) | No app or product found under "Crick Routes", "CrickRoutes" or "CricRoute". | Already the brand, bundle id `app.crickroutes.ios`, docs and share cards. Distinctive, so easy to find once heard. | "Routes" doesn't say what the app does, so the subtitle has to. |
| 2 | **Nets to Middle** | `Nets to Middle: Cricket` (23) | No app found with this name. | Says the unique idea (technique at nets → match record) in words every club player uses. | A rename: icon, share cards, docs. "Middle" may confuse non-cricket people (fine for us). |
| 3 | **Knock** | `Knock: Cricket Scorer & Stats` (29) | No cricket app found with this name. | Short; "a good knock" is how players talk. | A common English word: very likely used by apps in other categories and hard to trademark. |
| ✗ | Crease | — | **Clash:** a cricket scorer called "Crease" is on Google Play. | — | Rejected. |
| ✗ | Stance | — | **Too close** to StanceBeam, an existing cricket coaching app and bat sensor. | — | Rejected. |
| ✗ | NetBook / CricBook | — | **Too close** to "Cricbook" and "CricketBook" listings, some of them betting apps. | — | Rejected: we don't want to be confused with betting. |

**What I couldn't verify** (all options): whether the exact name is free in App Store Connect
(only reserving it there tells us; that needs the paid account), trademark registers (IP India,
UKIPO, IP Australia, USPTO), domain names, and Instagram handles. Web search only covers what
search engines index, so "no app found" isn't proof that no app exists. **Before choosing, the
founder (or a lawyer, for the trademark) should check those four.**

**Recommendation:** keep **Crick Routes**, and let the subtitle explain it.

## 2. Subtitle (30 characters)

| Option | Chars | Notes |
|---|---|---|
| **Score matches, study your nets** (recommended) | 30 | Both halves of the app, in plain words |
| Ad-free scoring & net sessions | 30 | Leads with the promise |
| Scoring, stats & nets. No ads | 29 | Keyword-heavy |

## 3. Promotional text (170 characters; can be changed without a new build)

> No ads. Your own stats, free forever. Score ball by ball, fix any ball later, and look back at your net sessions on your iPhone (beta). Your videos stay on your phone.

(167 characters.)

## 4. Description (4,000 characters max; this draft is 3,157, checked by script)

```
Crick Routes is a cricket app for club, turf and academy players. Score your matches ball by ball, keep career stats that belong to you, and look back at your net sessions on your own iPhone.

No ads. Your own stats, free forever.

SCORE MATCHES YOU CAN TRUST
• One-thumb scoring pad with Undo always on screen. A wicket takes three taps or fewer.
• Start a quick match, or pick from your saved teams.
• Fix any past ball, even after the match: runs, extras, batter, bowler or dismissal. Every change is logged and marked "Edited" for everyone in the match.
• Every ball is saved the moment you score it. If your phone dies or the app closes, the match is there when you open it again.
• Automatic backups on your phone, with restore in Settings.
• Works without internet.
• Tap the field to record where each shot went, and see wagon wheels on the scorecard.

STATS THAT ARE YOURS
• Teams, players and full scorecards.
• Batting and bowling career stats, recent form and leaderboards.
• Export any scorecard as a PDF or CSV file.
• Share cards for WhatsApp and Instagram: the match, an innings or a best knock, in square and story sizes. Players are shown by their initials.

SHARE WITH YOUR TEAM
• Share a team by QR code, so a teammate can add the whole squad.
• Share a match as a QR snapshot, or hand over scoring to another phone.
• Add players from your contacts. Their numbers stay on your phone.

LOOK BACK AT YOUR NET SESSIONS (BETA)
• Record with a guided camera that picks your iPhone's highest frame rate and shows framing guides, or choose a video you already have.
• On-device analysis (beta) follows the batter's body and finds each delivery. It measures first movement (forward or back), front-foot stride, head stability and balance.
• Every number shows how sure the app is and how many balls it's based on. The analysis is in beta: its accuracy hasn't been checked against labelled clips yet.
• It doesn't track the ball yet, so the pitch map, line and length and ball speed say "not measurable" instead of guessing.
• Step through each delivery with your video, confirm or correct balls in the Review Deck, and open drills from a built-in library.
• Link a session to a player to see their technique next to their match stats.

YOUR VIDEOS STAY ON YOUR PHONE
• Analysis runs on your iPhone. Your videos aren't uploaded.
• Save a video to Photos only when you choose. The app can add videos to Photos but can't see your photos.
• Export a session's video and results whenever you want them.

ACCOUNTS
• Use the app as a guest, or make a profile on this phone.
• Switch between accounts on a shared phone.
• Delete your account and its data from inside the app.

COMING SOON (NOT IN THE APP YET)
• Sign in with Google, and sync your teams and matches between devices.
• Live score links that family and friends can open in a browser.
• Ball tracking: first the pitch map, then line, length and speed, each only once it passes our accuracy checks.

Example teams and example analysis sessions are included so you can look around. They're always labelled "Example" or "Simulated", and you can remove them.

Questions or ideas? [SUPPORT URL]
```

**Notes for Maya's review**
- "Every ball is saved the moment you score it": the per-match journal (m20) appends each event
  before the match file is replaced. True.
- "Works without internet": scoring, stats, analysis and backups are all local. True.
- "Your videos aren't uploaded": the on-device engine reads the file on the phone; sync (when
  Firebase is on) mirrors teams, players and matches only, and the app's own text says "Videos are
  never uploaded". True. **But** the new-analysis flow still has an "Upload and analyse" button and
  an "Uploading video" step, which is simulated. See §10, request 1.
- "Free forever" is the founder-approved promise (#13), limited to *your own stats*. Future paid
  features (MARKET.md option B) must never include the scoring, scorecards and career stats listed
  above.
- Drills: the library has 9 drills (m7). I left the number out so it doesn't go stale.

## 5. Keywords (100 characters, India first)

```
scoring,scorecard,batting,nets,practice,turf,box,gully,club,league,stats,wagon wheel,drills,T20,T10
```

99 characters. "cricket" and "scorer" are already in the name, so they aren't repeated.

- **India first:** turf, box (box cricket), gully, nets, T10 are how Indian club and corporate
  players search. UK/AU/US localisations later could swap in "village", "league", "club cricket".
- **Never** put competitor names in keywords (App Review guideline 2.3.7 and fair play).
- Which localisations the India storefront indexes (English, and possibly Hindi): **check in App
  Store Connect** before writing a Hindi keyword set.

## 6. "What's new" for the current build

Apple doesn't show "What's New" on an app's **first** version, so m22's text belongs in
TestFlight's **"What to Test"** field (4,000 characters). Draft:

```
Thanks for testing Crick Routes. This build (0.1) includes:

New
• Keep your videos: save a session's video to Photos, turn on auto-save, or export a session (video and results).
• Share cards: share the match, an innings or a best knock to WhatsApp or Instagram. Players are shown by their initials.
• On-device analysis (beta) is now the default for your own videos. It measures first movement, front-foot stride, head stability and balance, and shows how sure it is. It doesn't track the ball yet.

Also in this build
• Fix any past ball, even after the match, with a change log.
• Matches are saved ball by ball and survive the app closing. Automatic backups, and PDF/CSV export.

Please try
1. Score a short match (Matches › New match), then edit a ball from the scorecard.
2. Make a share card from the scorecard and send it to yourself.
3. Record or choose a net-session video of yourself (side-on works best) and tell us whether the deliveries it found match what happened.

Not in this build yet: Google sign-in, sync and live score links (coming soon), and ball tracking (pitch map, speed), which is in development.

Send feedback with TestFlight's screenshot feedback, or reply in the testers' WhatsApp group.
```

**For the first App Store version (1.0),** the "What's New" field is skipped. Template for 1.0.1
onwards: one line per change a user would notice, "New" before "Fixed", no internal names (m23,
stream M), and anything beta stays labelled beta.

## 7. Category and age rating

- **Primary category: Sports.** Secondary: **Health & Fitness** (net practice, drills) is
  optional. Leave it out if App Review asks for health claims; we make none.
- **Not "Made for Kids" / Kids category.** Juniors use it with parents and coaches, but the Kids
  category has strict rules (no external links, parental gates) and the app is built for all ages.
- **Age rating:** Apple's questionnaire (updated in 2025, ratings 4+, 9+, 13+, 16+, 18+) should
  come out at the **lowest rating** for m22: no violence, mature themes, gambling, contests,
  medical claims, web browsing or chat. Questions to answer carefully in App Store Connect:
  - *User-generated content:* match and team data from other people arrives only by QR code, from
    someone you're with. When live links ship (Firebase), followers see match data others scored,
    with players shown by initials. Ask Maya and Dev how to answer then.
  - *Advertising:* **none**, which matches the promise.
  - *Age assurance / parental controls:* none in the app yet. Junior-safe mode (#9) is planned.
- **Export compliance:** the app uses only Apple's standard encryption (HTTPS through Apple's and
  Google's SDKs), which is normally exempt. Dev to confirm and set
  `ITSAppUsesNonExemptEncryption = NO`.

## 8. Privacy "nutrition label" (from the code, 2026-10-02)

What the code does today:

| Area | What happens | Where in the code |
|---|---|---|
| Firebase | **Off unless `GoogleService-Info.plist` is in the app.** Without it the app is local-only (`LocalAuthService`, `NoSyncService`). The SDKs are linked, but only FirebaseAuth, FirebaseFirestore and GoogleSignIn, **no analytics, Crashlytics or ad code** (m19). | `Data/AuthCloudSetup.swift`, `Data/SyncService.swift` |
| Video | Picked with `PhotosPicker` (no Photos permission needed) or recorded with the camera. Analysed on the phone. Stored inside the app (not in iCloud backup). **No audio is recorded** (video input only). | `Features/NewAnalysis/`, `Data/LocalSessionStore.swift` |
| Photos | **Add-only** permission, asked only when the user saves a video. The app can't read the library. | `Features/KeepVideos/PhotoLibrarySaver.swift` (`.addOnly`) |
| Contacts | `CNContactPickerViewController`: the user picks one contact; no Contacts permission. Numbers stay on the phone and never go into match files, QR codes or sync. | `Features/Collab/ContactsAndInvites.swift`, `Data/PlayerContactStore.swift` |
| Camera | Recording and QR scanning. | `NSCameraUsageDescription` |
| Network | Only the Firebase SDKs, only when Firebase is set up. No other network code. | — |

**Label for the store build as it is today (no `GoogleService-Info.plist`):**
- **Data Not Collected.** Nothing leaves the phone except what the user sends with the share
  sheet themselves (share cards, PDFs, exports, invites), which Apple doesn't count as collection.
- **Tracking: No.**

**Label once Firebase is set up** (Google sign-in and sync on). Draft, for Zara and Maya to check:

| Data type | Collected? | Linked to the user? | Used for tracking? | Purpose |
|---|---|---|---|---|
| Contact info: name | Yes (profile display name) | Yes | No | App functionality |
| Contact info: email address | Yes (from Google sign-in) | Yes | No | App functionality |
| Contact info: phone number | Only if phone sign-in is switched on (it's off now). Kept in the owner-only `users/{uid}/private/contact`. | Yes | No | App functionality |
| Identifiers: user ID | Yes (Firebase uid) | Yes | No | App functionality |
| User content: other user content | Yes: teams, players (names), matches and scores | Yes | No | App functionality |
| Photos or videos | **No.** Videos are never uploaded. | — | — | — |
| Usage data, diagnostics, location, contacts, financial, health | **No** | — | — | — |

- **Check before submitting:** Google's published Firebase data-disclosure guidance for the exact
  SDK versions we ship (Firebase may send SDK-level diagnostics). I haven't checked it.
- **Players' names are other people's data.** The privacy policy must say how a player can ask to
  be removed. Share cards and live links already use initials (decision of 2026-10-01).

**Also needed before any submission** (outside `marketing/`, see §10):
- a **privacy policy URL** (required for every app) and a **support URL**;
- a **privacy manifest** (`PrivacyInfo.xcprivacy`): none is in the app target today, and the app
  uses APIs Apple asks to be declared (for example `UserDefaults`);
- if Google sign-in ships to the store, App Review guideline 4.8 (login services) needs an
  equivalent privacy-friendly login option such as **Sign in with Apple**, which itself needs the
  paid account.

## 9. App Review notes (draft)

```
No sign-in is needed: tap "Continue as guest" on the first screen.
To see stats quickly: Teams › Load example teams (labelled "Example").
Example analysis sessions on Home are labelled "Example" and "Simulated".
On-device analysis (beta) runs on a real iPhone with your own video; in the simulator the app uses example data.
The app has no ads, no in-app purchases and no tracking. Videos never leave the device unless the user shares or saves them.
```

## 10. Requests for other owners (not my folders)

1. **Mei / Maya:** the new-analysis flow says "Upload and analyse" and "Uploading video", but
   nothing is uploaded (the step is simulated; Settings says so). Please rename it to something
   like "Analyse on this phone" before screenshots or a store release, or remove the step.
2. **Dev / Zara:** add `PrivacyInfo.xcprivacy` to the app target; set
   `ITSAppUsesNonExemptEncryption`; decide whether the first store build ships with or without
   Firebase (it changes the privacy label above).
3. **Founder:** a privacy policy and support page need a home (see `website.md`).
4. **Mei:** the "Our promise" screen (#13) copy is in `promise.md`.
