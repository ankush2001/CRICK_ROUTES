# Firebase: setup, sync, live links, what's stored where, costs

Stream M (Platform: Zara, Leo). Rules and the data model: [firebase/README.md](../firebase/README.md).

## How it switches on

Firebase is **optional**. The app looks for `ios/CrickRoutes/GoogleService-Info.plist` (it's
copied into the app automatically when present):

| | Without the plist (today, CI, fresh clones, all tests) | With the plist |
|---|---|---|
| Accounts | `LocalAuthService`, exactly as before | `FirebaseAuthService` (wraps the same local accounts) |
| Sync | `NoSyncService`: nothing leaves the phone | `CloudSyncService` on Firestore, once signed in with Google |
| Firebase SDK | never started, no network calls | started at launch |
| Onboarding and Me › Account | "Cloud sign-in isn't set up yet" and "Cloud backup isn't set up yet" rows | "Continue with Google", then "Synced 2 min ago" |
| Share live link / Matches › Follow | explain that the cloud isn't set up in this build | work |
| Google sign-in URL type | not added | added at build time from the plist (`REVERSED_CLIENT_ID`) |

Test launches (`-uiTesting`, the unit-test host) always stay local-only, even on a Mac that has
the plist. If the plist is missing a key (for example it was downloaded before Google sign-in was
enabled), the app stays local-only and says the setup is incomplete.

DEBUG builds also have `-fakeCloud`: sync and live following against an in-memory cloud on the
phone (no network). UI tests use it (`LiveFollowUITests`); it's never in release builds.

The plist is gitignored (`.gitignore`: `GoogleService-Info.plist`). **Never commit it.**

## Founder steps (about 20 minutes, all on the free Spark plan)

1. Open <https://console.firebase.google.com>, **Create a project**, name it `crick-routes`.
   Turn Google Analytics **off** (we don't use it; see the no-ads promise, decision #13).
2. **Add app → iOS**. Bundle ID: `app.crickroutes.ios`. App nickname: Crick Routes. Skip the
   App Store ID. Skip the "Add Firebase SDK" and "initialisation code" steps (already done).
3. **Build → Authentication → Get started → Sign-in method → Google → Enable**. Pick your
   support email, save. (Leave **Phone** off for now; see costs.)
4. Back in **Project settings → Your apps → iOS**, download **`GoogleService-Info.plist`**
   (download it *after* step 3, so it contains `CLIENT_ID` and `REVERSED_CLIENT_ID`).
   Save it as `ios/CrickRoutes/GoogleService-Info.plist`. Check `git status` doesn't list it.
5. **Build → Firestore Database → Create database**. Location: **`asia-south1` (Mumbai)** (it
   can't be changed later). Start in **production mode** (everything locked).
6. **Add app → Web** (the `</>` icon). Nickname: `Live follow page`. Leave "Also set up Firebase
   Hosting" unticked and skip the code snippet: the page reads this web config itself from
   Hosting (`/__/firebase/init.json`). Nothing else to copy.
7. Deploy the rules, indexes and the live follow page (needs Node; `npx` fetches the CLI):
   ```
   cd firebase
   npx firebase-tools login
   npx firebase-tools use --add          # pick crick-routes
   npx firebase-tools deploy --only hosting,firestore:rules,firestore:indexes
   ```
   The page is then at `https://crick-routes.web.app` (the project id; Firebase may add a suffix
   if the name is taken: the app builds links from the plist's `PROJECT_ID`, so either works).
8. `make run-device` (or `make run-ios`). Me › Account now shows **Continue with Google**; after
   signing in it shows **Synced …**.

Nothing in these steps asks for a card. If any screen asks you to upgrade to Blaze, stop: we
don't need it. Later rule or page changes are redeployed with the same command (or
`--only hosting,firestore:rules` when indexes didn't change).

## What's stored where

| What | Where | Who can see it |
|---|---|---|
| Videos and analyses | This phone only | You |
| Teams, players, matches, Me profile | This phone (the source of truth). With Google sign-in, also mirrored to Firestore (Mumbai) | You |
| Your cloud profile (`users/{uid}`: name, initials, local account id) | Firestore | You only (rules) |
| Your own mobile number, if you typed one in Me › Account | This phone; with Google sign-in also `users/{uid}/private/contact` | You only (rules) |
| Players' mobile numbers (Teams) | This phone only, never synced | The account that added them |
| Synced teams and players (`teams/`, `players/`) | Firestore. Full names; no phone numbers | You only (rules) |
| Synced matches (`matches/`: details, squads by player id, live summary) | Firestore | You and the match's scorers; anyone with a **live** follow link |
| Match line-up (`matches/{id}/lineup`) | Firestore. Initials only (see below) | Same as the match |
| Ball-by-ball events (`matches/{id}/events`) | Firestore, append-only | Same as the match |
| Sync state and outbox | This phone (`Sync/<uid>/`) | — |
| Matches you follow through a link | This phone (`Sync/following.json`): just the match code and title | — |
| Local accounts, cloud links, Google session | This phone (Keychain, `Accounts/`) | — |
| Your cloud identity (uid, Google name and email) | Firebase Authentication | You and the founder (console) |

**Sign out** signs out of Google in the app too and pauses sync; local data stays on the phone.
**Delete account and data** says, before you confirm, what goes from the phone and what goes
from the cloud (see "Deleting synced data").

## Sync (Leo)

Code: `ios/CrickRoutes/Data/Sync*.swift`. The phone stays the source of truth; sync mirrors it.

- **When.** Signed in with Google (`FirebaseAuthService.isCloudConnected`). It watches
  `ScoringStore` (teams, players, matches) and the account through observation, so scoring
  itself is unchanged (no code in `ScoringStore` or `ScoringSession` calls sync). A ball is
  uploaded about 0.3 s after it's saved; changes also go up on launch, when the app comes back
  to the foreground, when the connection returns, and on **Sync now** in Me › Account.
- **What goes up.** The profile (`users/{uid}`), your mobile number (`private/contact` only),
  every team and player on the phone (`teams/{uid}_{id}`, `players/{uid}_{id}`), and the
  matches the signed-in account owns or that were scored as a guest on this phone (each gets a
  random 20-character **cloud id**: the phone's own match ids are guessable, a follow link must
  not be). Per match: the details, the squads by player id, the line-up, and the events.
  Matches imported from a QR snapshot aren't uploaded (they're someone else's).
- **Events.** Each change to a match's event list becomes the next entry in its cloud log:
  `append` (a ball, a correction…), `undo` (the last event removed) or, rarely, `reset` (the whole
  list, e.g. after a shot placement on an old ball). History is never rewritten; replaying the
  log gives the phone's events. Each entry goes up **in one batch** with the match's `lastSeq`
  and the live `summary`, as the rules require.
- **Outbox.** Changes are queued in a saved outbox (`Sync/<uid>/state.json`, one file per match
  for the event lists) and sent in order. Offline, they wait ("Waiting for connection, 12 changes");
  a closed app resumes where it left off. Each cloud call gives up after 30 s and counts as
  offline. A failure is retried three times, then reported in Me › Account; the data is always
  safe on the phone.
- **Idempotent.** Documents are written whole with stable ids. Events carry a `clientEventID`;
  if a write's answer is lost, the retry is refused (the number is taken), sync re-reads
  `lastSeq`, finds its own event there and moves on. No duplicates.
- **One scorer writes at a time** (Omar's note). Ordering comes from the `seq` given when an
  event is written, so two phones can't both add to a match. If another phone's event is
  already at the number this phone wanted, sync **stops for that match** and Me › Account shows
  a conflict: *Use the cloud's copy* (this phone's copy is backed up first with the local
  backups, then replaced) or *Keep this phone's* (a new log entry makes the cloud match the
  phone; nothing is erased). Nothing is merged silently.
- **Pull.** On sign-in (first sync of a launch) and on Sync now: matches you own or score in the
  cloud that aren't on this phone are rebuilt by replaying their log through CRScoring and saved
  (a new phone gets your matches, teams and players back). A match another phone moved on is
  caught up when this phone has nothing unsent for it, through `save(_:ifRevision:)`, so a
  scoring pad that saved meanwhile is never overwritten.
- **Accounts.** Firestore holds uids; the phone holds `acc_…` ids. Accounts linked on this phone
  map both ways (`SyncAccountMap`); anyone else appears as `cloud:<uid>` in pulled matches. A
  scorer listed by a local account that never linked to Google isn't in the cloud's scorer list.
- **Status** in Me › Account: "Cloud backup isn't set up yet", "Sign in with Google to back up to
  the cloud", "Waiting for connection", "Syncing…", "Synced 2 min ago", or what went wrong.

## Live follow link (decision #7)

- **Share live link** (scoring screen › More) for the owner or a scorer: 3 hours, **24 hours
  (default)**, 3 days or 7 days (the rules' maximum; the app stays 10 minutes under it in case the
  phone's clock is ahead). It sets `follow: { enabled, expiresAt }` and gives a share-sheet URL:
  `https://<project>.web.app/?m=<cloud id>`. **Turn off the link now** stops it immediately.
- **Unlisted**: nobody can list or search matches; only someone with the code can open one.
  The page sends `noindex` and `no-referrer`, so search engines skip it and the code doesn't leak
  to other sites.
- **Juniors by initials**: the app doesn't record ages yet (junior-safe mode is Cycle 2, decision
  #9), so **every player is treated as a junior** and the line-up holds initials only ("RS"). A
  name consent for adults exists in the rules but nothing in the app turns it on. Correction
  events carry the corrector's initials only. The match document never holds names.
- **In the app** (Matches › Follow): paste the link. The live score updates ball by ball through
  snapshot listeners on the match, its events (ordered by `seq`) and its line-up, replayed
  through CRScoring; this replaces the QR snapshot's "as it was when shared". No sign-in needed.
- **On the web** (`firebase/hosting/`, Firebase Hosting on Spark): a small static page. It reads
  the match document (with its `summary`) and the line-up, signed out, and listens for changes.
  The score is the `summary` the scorer's phone writes with every event, worked out by
  CRScoring, so the page has no copy of the scoring rules and can't disagree with the app; it
  only formats it (`follow-core.js`, tested in Node). It shows "Link expired" when the link has
  run out or was turned off (the rules stop the reads), and a clear message for a bad link.
  No analytics, no ads, no cookies; a strict Content-Security-Policy allows only the site,
  Google's Firebase library (`www.gstatic.com`) and Firestore.
- **Reads per viewer** (Spark has 50k a day): opening the page is about 1 + the number of players;
  then one read per ball. A 20-over match watched for its whole length is about 270 reads per
  viewer, so roughly 150 viewer-matches a day on the free plan, alongside scoring's writes.
  Following **in the app** costs about twice that per ball (the match document *and* the new
  event), so about 1 + players + 2 per ball (the load test measures both; see below).
- **Offline**: both followers wait ("Waiting for a connection…" on the page) instead of saying
  the link expired, and the page says when it's showing the last score it received.

## Indexes

Every query the app and the follow page run filters or orders on **one** field, so Firestore's
automatic single-field indexes serve all of them and `firestore.indexes.json` declares **no
composite index**. A composite index costs storage and an extra index write for every document
it covers, so one is added only together with a query that needs it.

| Query | Where | Index |
|---|---|---|
| `matches` where `ownerAccountID == uid` | `SyncEngine.pullRemote`, `SyncCloudCleanup` (delete account) | automatic (single field) |
| `matches` where `scorerAccountIDs` array-contains `uid` | `SyncEngine.pullRemote` | automatic (single field, array) |
| `players` where `ownerAccountID == uid` | `SyncEngine.pullRemote`, `SyncCloudCleanup` | automatic |
| `teams` where `ownerAccountID == uid` | `SyncEngine.pullRemote`, `SyncCloudCleanup` | automatic |
| `matches/{id}/events` ordered by `seq` (get and listen) | `SyncEngine.events(of:)`, `LiveMatchFeed` | automatic |
| `matches/{id}/lineup` (whole collection), `matches/{id}` (one document) | sync, `LiveMatchFeed`, web page | none needed |

**Exempt from indexing** (`fieldOverrides`, so writes don't pay for index entries nobody uses):
`events.payload` (the whole event; a `reset` holds every event, which without this could pass
Firestore's 40,000 index entries per document), `matches.summary` (rewritten with every ball),
`matches.config` and `matches.teams` (nested maps and arrays). No query filters on any of them.

`firebase/tests/indexes.test.js` checks this: it runs the Firebase CLI's own validation of the
file, scans `ios/CrickRoutes/Data/*.swift` and `firebase/hosting/*.js` for query call sites, and
fails if a query appears that isn't in the table above (it may need an index) or filters on an
exempt field. Add the index, a row here and an entry in the test together.

**Deploying this the first time:** earlier versions of the file declared two composite indexes
(`ownerAccountID`/`scorerAccountIDs` + `updatedAt`) that no query used. If they were deployed,
`deploy --only firestore:indexes` lists them as "not present in your indexes file" and asks
whether to delete them: answer **yes** (or add `--force`). Field overrides take a few minutes
to build in the console.

## Caching

- **iOS** (`SyncFirestoreRemote`): Firestore's cache stays **in memory** (the sync outbox is the
  one durable queue, so there's no second on-disk queue that could replay old writes). It uses
  LRU garbage collection up to 16 MB instead of the default eager one, so a followed match
  reopened in the same launch shows at once and its listeners resume with only the changes
  (Firestore bills only those, within 30 minutes). Sync's own reads go to the server
  (`source: .server`), so a cached copy is never taken for the cloud; offline they fail and are
  retried, as before.
- **Web page**: the Firebase SDK's default memory cache, on purpose. A persistent (IndexedDB)
  cache would leave a copy of the match on every viewer's device and save only about
  1 + players reads on a reload; not worth it for an unlisted, expiring page.
- **Hosting** (`firebase.json`): the page (`/` and any `.html`) is `no-cache`, so a deploy shows up
  at once; `.js` and `.css` are cached for 5 minutes, because their names aren't fingerprinted
  (a long or `immutable` cache would keep old code after a deploy). If a build step ever adds
  content-hashed file names, give those `max-age=31536000, immutable`. The security headers and
  the strict CSP apply to every path. `firebase/tests/headers.test.js` checks all of this (one
  `Cache-Control` per path, no `immutable` on unhashed files, CSP present and strict). The
  Firebase library itself comes versioned from `www.gstatic.com`, which caches it.

## Load test

`firebase/load/run.js` runs against the **Firestore emulator** with the real rules:

```
cd firebase
npm run load                                        # 10 scorers, 50 followers, 30 balls, 1 contended match
SCORERS=20 FOLLOWERS=100 BALLS=60 CONTENDED=2 npm run load
PACE_MS=1000 npm run load                           # a ball per second per scorer instead of flat out
JSON=1 npm run load                                 # adds a JSON summary line
FIRESTORE_EMULATOR_HOST=127.0.0.1:18080 npm run load:attach   # an emulator you started (another port)
```

Each match is created by its owner through the rules, gets a 22-player line-up and a live link,
then BALLS events are appended the way sync does (event + `lastSeq` + `summary` in one batch).
Contended matches have two phones racing for each number (the refused one re-reads `lastSeq`;
every refusal there is expected). Followers are signed out; half listen like the web page (match
document + line-up), half like the app (match, events by `seq`, line-up). It reports events/s,
append latency, fan-out latency (from just before the commit to a follower seeing it, in one
process so there's no clock skew), reads per follower, and rule denials, and exits non-zero on an
unexpected denial, an error, a match that doesn't end gap-free at BALLS, or a follower that never
got the last ball.

Results in this container (4 vCPUs, Node 22, firebase-tools 15.32.0, 2026-10-14):

| Run | Events/s | Append p50 / p95 | Web fan-out p50 / p95 | App fan-out p50 / p95 | Reads per follower (web / app) | Denials |
|---|---|---|---|---|---|---|
| defaults, flat out: 10 scorers + 1 contended, 50 followers, 30 balls | 59.5 | 148 / 419 ms | 112 / 350 ms | 1132 / 4500 ms | 53 / 83 | 2 expected, 0 unexpected |
| 20 scorers + 2 contended, 100 followers, 60 balls, flat out | 70.4 | 270 / 578 ms | 264 / 507 ms | 533 / 3511 ms | 83 / 143 | 30 expected, 0 unexpected |
| 20 scorers, 100 followers, 30 balls, 1 ball/s each (`PACE_MS=1000`) | 19.0 | 25 / 80 ms | 24 / 81 ms | 27 / 74 ms | 53 / 83 | 0 |

Every run: all matches ended gap-free at BALLS, every follower got every ball, no unexpected
denials. **These are emulator numbers, not production numbers**: the emulator is one local Java
process with no network, replication, or Firestore's real limits (such as about one sustained
write per second per document, which a match's `lastSeq` bump meets easily at one ball every
~30 s). Use them to compare changes (a rules change that slows every append, a denial where there
should be none). What carries over: reads per follower match the estimate above (web: 1 + 22
line-up + 1 per ball; app: about 2 per ball), and the app's events listener is the heavier one
when the emulator is saturated; paced like real cricket, both stay well under 100 ms.

## Logging

`Data/SyncLogging.swift` (`CloudLog`) is the one place sign-in, sync and following log, on
`os.Logger`, subsystem `app.crickroutes.ios`, categories `cloud-setup`, `auth`, `sync` and
`follow`. Read it in Console.app or `log stream --predicate 'subsystem == "app.crickroutes.ios"'`.

- **Never logged**: phone numbers, emails, display names, tokens, Firebase uids, and cloud match
  ids (the secret part of a follow link). The phone's own match ids are `.private`.
- **Errors** log their domain and code publicly (e.g. `FIRFirestoreErrorDomain 7`) and the full
  description privately, because an SDK error's text can include the user's email.
- **Levels**: routine progress (offline, a cancelled sign-in, an expired link) is `.debug`, which
  a release build doesn't keep; conflicts are `.notice`; failures are `.error` with context
  (which kind of change, which attempt of how many, what sync did about it).
- Other `NSLog` calls in `Data/` (DataLocation, ScoringFiles, ScoringStore) belong to other streams;
  see the integration notes.

## Deleting synced data — decision for the founder

"Delete account and data" now deletes, in the cloud and **before** anything on the phone: every
match you own (its line-up, then the match document; its live link stops working at once), your
teams and players, `users/{uid}/private/*`, `users/{uid}`, and the Firebase sign-in. Sync pauses
during this so nothing is uploaded again behind it, and its state on the phone is then forgotten.
Firebase deletes a sign-in only a few minutes after it was made, so if the sign-in is older, Google's sign-in sheet appears first; cancelling it (or a phone sign-in that's too old) deletes nothing anywhere.

**Event documents can't be deleted through the rules** (append-only is what makes the log
trustworthy). Once their match document is gone **nobody can read them** (every events rule
reads the match), but they still exist. Erasing them needs admin access. Options:

1. **Admin script run by the founder** (free, recommended for now). With the Firebase CLI
   logged in as the project owner:
   `npx firebase-tools firestore:delete --recursive matches/<cloud id> --project crick-routes`
   for each deleted match. A small monthly routine: list `matches/*/events` whose parent match
   document no longer exists (Firestore console, or a short Node script with the Admin SDK and a
   service-account key kept off the repo) and delete them recursively. Same for a deleted
   scorer's events in other people's matches, if they ask.
2. **A Cloud Function** triggered when a match document is deleted, deleting its events. Fully
   automatic, but Cloud Functions need the **Blaze** plan (a card; free tier, then pay as you go).

The confirmation dialog says this honestly: "Ball-by-ball records can't be erased from the app:
they become unreadable, and are erased by an admin clean-up." **The board should pick 1 or 2**
(and how often) before sync is switched on for real users; under DPDP the erasure should happen
within a stated time.

## Costs (checked 2026-10-01; recheck on firebase.google.com/pricing before enabling anything)

| | Spark (free, no card) | Blaze (pay as you go, card) |
|---|---|---|
| Google sign-in | free | free |
| Firestore | 1 GiB stored, 50k reads, 20k writes, 20k deletes per day | same free tier, then per use |
| Phone (SMS) sign-in | very limited or unavailable without billing (check the console) | charged per SMS sent (varies by country) |
| Cloud Functions | not available | free tier, then per use |
| Hosting (live follow page) | 10 GB storage, 360 MB/day transfer | same free tier, then per use |

A scored ball is one batched commit of two document writes (the event, and the match's `lastSeq`
with the live summary), so a 20-over match is roughly 250 balls, about 500 writes: Spark covers
about 40 matches a day. The page itself is about 20 KB (plus Google's Firebase library from its
CDN), so Hosting's free transfer is far more than we need.

## What's still off

- **Phone sign-in.** Built (SMS code with the reCAPTCHA fallback, because the free Apple team has
  no push notifications) but behind `CloudSetup.phoneSignInApproved = false`. It needs the
  founder's yes and probably Blaze. DEBUG builds can try it with `-enablePhoneSignIn` once Phone
  is enabled in the console.
- **Adding a scorer on another phone through the cloud.** A scorer is in the cloud list only if
  their account is linked on the owner's phone. A "scorer invite" (share your cloud id) is next.
- **Ages and name consent** (decision #9, Cycle 2): until then everyone is shown by initials.
- **Opening a link straight into the app**: universal links need a paid Apple account; for now
  followers paste the link into Matches › Follow (or just use the web page).
- **Sign in with Apple:** needs a paid Apple Developer account.
- **Storage** (video upload, cloud copies of the local backups): not set up. Videos never leave
  the phone.
- **Erasing synced events** of a deleted account needs admin access (above).

## For developers

- `Data/AuthCloudSetup.swift`: decides local-only vs Firebase (`CloudSetup.current`,
  `makeAuthService()`), and the phone flag.
- `Data/AuthCloud.swift`: cloud user, links, the migration plan (`CloudLinkPlan`), error messages.
- `Data/AuthFirebaseService.swift`: `FirebaseAuthService: AuthService`, tested with a fake backend.
- `Data/AuthFirebaseBackend.swift` and `Data/SyncFirestoreRemote.swift`: the only files that
  import Firebase / GoogleSignIn.
- `Data/SyncService.swift`: the `SyncService` protocol, `NoSyncService`, status words,
  `SyncSetup.makeSyncService` (the one place that picks the implementation).
- `Data/SyncEngine.swift`: `CloudSyncService` (outbox, drain, conflicts, pull, live links).
- `Data/SyncDocuments.swift`: every document sync writes, initials, the web `summary`, rebuilding a
  match from the cloud. `Data/SyncLog.swift`: the append/undo/reset log (not logging: that's `Data/SyncLogging.swift`, see "Logging"). `Data/SyncState.swift`:
  the saved outbox. `Data/SyncLiveFollow.swift`: `LiveMatchFeed` and the following list.
- `Data/SyncRemote.swift`: the Firestore abstraction, `SyncCloudCleanup` (account deletion) and
  `MemorySyncRemote` (DEBUG: tests and `-fakeCloud`; it enforces the rules sync depends on).
- Views: `Features/Follow/` (sync status row, live link sheet, Follow screens).
- Tests: `CrickRoutesTests/SyncTests.swift`, `CrickRoutesUITests/LiveFollowUITests.swift`,
  `firebase/tests/sync.test.js` (rules) and `firebase/tests/web.test.js` (the page's logic).
- Previewing the web page locally: start the Firestore emulator
  (`npx firebase-tools emulators:start --only firestore --project demo-crick-routes`), seed a match
  with a live link, and serve `firebase/hosting` with a `__/firebase/init.json` of
  `{"projectId":"demo-crick-routes","apiKey":"demo"}`; on `localhost` the page talks to the emulator.
- Packages are pinned in `ios/tools/gen_pbxproj.py` (`remote_packages`: firebase-ios-sdk
  12.19.2 with FirebaseCore, FirebaseAuth, FirebaseFirestore; GoogleSignIn-iOS 10.0.0). The
  Firebase package graph also *resolves* GoogleAppMeasurement and an ads conversion package, but
  neither is linked into the app (no analytics or ad code ships). Firestore's own cache is kept (see "Caching")
  in memory only: the sync outbox is the one durable queue.
- Disk: the cloned packages take about 1.2 GB, plus about 0.5 GB of SwiftPM cache. Use
  `-clonedSourcePackagesDirPath $TMPDIR/cr-<you>/spm` so they're deleted with your build folder.
