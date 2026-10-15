# firebase/: Firestore data model, security rules and the website

Current shared Expo setup is in [EXPO_SETUP.md](EXPO_SETUP.md). The development project `crick-routes-dev` is provisioned there; real-device sign-in and sync checks are in [docs/qa/FIREBASE_USER_CHECKLIST.md](../docs/qa/FIREBASE_USER_CHECKLIST.md). Remote CI is billing-blocked, so run the suite locally. [docs/FIREBASE.md](../docs/FIREBASE.md) retains original iOS implementation context.

| File | What |
|---|---|
| `firestore.rules` | Security rules. Anything not named here is denied. |
| `firestore.indexes.json` | No composite indexes (every query uses one field), plus field overrides that exempt big, unqueried maps from indexing. See "Indexes" below. |
| `firebase.json` | Points the CLI and the emulator at the files above, and Hosting at `hosting/` (routes, security headers, caching). |
| `hosting/` | The website. **Landing page** at `/` (`index.html`, `privacy.html` (draft), `404.html`, `assets/`: `site.css`, `site.js`, `boot.js`, icons). **Live follow page** (decision #7) at `/follow` and `/m/<code>`: `follow.html`, `follow.js` (Firebase calls), `follow-core.js` (the logic, no browser code), `style.css`. |
| `tests/*.test.js` | Rules tests against the Firestore emulator (`node:test` + `@firebase/rules-unit-testing`); `web.test.js` (`follow-core.js`), `site.test.js` (the website's files, copy and headers), `headers.test.js` (Hosting headers and caching) and `indexes.test.js` (indexes vs the queries in `mobile/src/data/`) in plain Node; `hosting.test.js` (routes and headers against the Hosting emulator). |
| `load/run.js` | Load test on the emulator: concurrent scorers and live followers (`npm run load`). Emulator numbers are not production numbers. |

## Website

| URL | Serves | Search engines | CSP |
|---|---|---|---|
| `/`, `/privacy` | Landing page, privacy policy (draft) | **noindex for now** (header, meta, `robots.txt`) | strict: `default-src 'none'`, self-hosted files only |
| `/?m=<code>` | Landing page, whose first script (`assets/boot.js`) forwards to `/follow?m=<code>` | noindex | strict |
| `/follow?m=<code>`, `/m/<code>` | Live follow page | noindex (header and meta), always | allows `www.gstatic.com` (Firebase library) and Firestore |
| anything else | `404.html` | noindex (meta) | strict (meta) |

**Follow links.** The Expo app shares `<EXPO_PUBLIC_FOLLOW_BASE_URL>/follow?m=<code>` (default `https://<project>.web.app`, see `followLink` in `mobile/src/data/syncProtocol.ts`). Links sent before this change point at `/?m=<code>`; Hosting can't redirect on a query string, so `/` stays the landing page and a tiny blocking script forwards any visit with `?m=` to `/follow`. The app's own "Follow" box accepts all three forms (`/?m=`, `/follow?m=`, `/m/<code>`).

**Going public is the founder's decision.** Until then the whole site sends `X-Robots-Tag: noindex, nofollow`, the landing pages carry a robots meta tag, `robots.txt` disallows everything and there's no sitemap, canonical URL, contact address or store link (the domain and the email address aren't confirmed). `site.test.js` enforces this; going public means changing it there on purpose.

**Rules for the website:** no inline scripts or styles (the CSP forbids them), no third-party files, no analytics or cookies, every image has alt text, nothing that isn't in the Expo app on `main` is described as a feature, and copy follows `marketing/promise.md` §4. Colours are the Floodlit and Day tokens in `docs/UI_DIRECTION.md` §2.1.

## Indexes

Every query the clients run uses one field, so Firestore's automatic single-field indexes serve them all:

| Query | Where |
|---|---|
| `matches` where `ownerAccountID ==` | `listMatches`, `deleteOwnedCloudDocuments` |
| `matches` where `scorerAccountIDs array-contains` | `listMatches` |
| `teams`, `players` where `ownerAccountID ==` | `restoreRoster`, `deleteOwnedCloudDocuments` |
| `matches/{id}/events` ordered by `seq` | `downloadCloudMatch` |

`events.payload`, `matches.summary`, `matches.config` and `matches.teams` are exempt from single-field indexing: none is queried, `summary` is rewritten with every ball, and a long `reset` payload could otherwise pass Firestore's 40,000 index entries per document. Deploying this file doesn't remove the two old composite indexes from an existing project unless the deploy prompt is confirmed (or `--force`); they're harmless but cost a write per match.

## Running the tests

Needs Node 22+ and Java 21+ (the emulator is a Java program).

```
cd firebase
npm ci
npm test        # starts the Firestore and Hosting emulators, runs tests/*.test.js, stops them
```

The tests use a `demo-` project id, so they never touch a real Firebase project. CI runs them in
the **Firestore rules (emulator)** job on Ubuntu (cheaper than macOS minutes). The emulator jar is
cached in `~/.cache/firebase/emulators` (about 60 MB).

## Data model

Account ids in Firestore are **Firebase Auth uids**. The app keeps its local `acc_…` ids; a
cloud sign-in links the local account to a uid (Expo persistence is under `mobile/src/data/`; the original iOS client used `Accounts/cloud-links.json`), and
sync writes uids into `ownerAccountID` / `scorerAccountIDs` (docs/FIREBASE.md "Sync").

```
users/{uid}                      owner only. displayName, initials, localAccountID, isJunior, createdAt, updatedAt
users/{uid}/private/{doc}        owner only. The only place a phone number may go (sync: private/contact { phone })
teams/{uid}_{localId}            owner + memberAccountIDs read; owner writes. name, shortName, colorHex, playerIDs, localID. No contact details
players/{uid}_{localId}          owner only. displayName, initials, isJunior (required), localID, role, battingHand. No phone numbers
matches/{matchId}                owner + scorers; anyone with the id while the follow link is live. Id: 20 random characters
matches/{matchId}/events/{seq}   append-only ball-by-ball log (see below)
matches/{matchId}/lineup/{pid}   what a follow link shows for each player: publicName, isJunior, nameConsent, teamID
```

### Match documents
Allowed fields: `ownerAccountID`, `scorerAccountIDs`, `lastSeq`, `follow`, `title`, `status`,
`config`, `teamNames`, `teams`, `summary`, `schemaVersion`, `createdAt`, `updatedAt`. The match
document is readable through a follow link, so it never holds player names or contact details
(`config` is the contract's `MatchConfig` without its account ids, which has none). **Adding a
field is a deliberate rules change** with a test, reviewed by Maya.

- `teams`: the squads, at most 4: `{ id, name, shortName, colorHex, playerIDs }`. Player *ids*.
- `summary`: the live score for the web page, worked out by CRScoring on the scorer's phone and
  written with every event: `v, seq, status, result, oversPerInnings, ballsPerOver, innings,
  striker, nonStriker, bowler, thisOver` (nothing else), player ids only, at most 4 innings, and
  `summary.seq` must equal `lastSeq`, so it never describes a stale count.
- Created by its owner with `lastSeq == 0` and the follow link off.
- The owner edits details, the scorer list and the follow link. `ownerAccountID` can't change.
- Scorers can change only (a) the `lastSeq` bump (with `summary`) that goes with an event, and
  (b) the follow link on its own (`follow`, `updatedAt`), within the same 7-day limit.

### Events: append-only
- Document id = the sequence number as a string (`"1"`, `"2"`, …).
- Fields: `seq` (int ≥ 1), `type` (any string, 1–40 chars), `payload` (map, no contact keys),
  `authorAccountID` (must be the writer), `createdAt` (must be `serverTimestamp()`),
  optional `clientEventID`.
- Only the owner or a listed scorer can append, and only the **next** event: the event and
  `matches/{id}.lastSeq = seq` go in **one batch**; the rules check `lastSeq` was `seq - 1`
  before and is `seq` after. No gaps, no duplicates, no two phones writing the same number.
- **No updates or deletes**, for anyone. A correction is a new event (CRScoring's correction
  events work as they are, since any `type` is accepted).
- Sync's types: a `MatchEvent` type (`ball`, `correction`, …) appends it; `undo` removes the last
  event; `reset` (payload `{ events: [...] }`) replaces the list. Replaying in `seq` order gives
  the phone's events. Correction payloads carry the corrector's initials, not their name.

```js
const batch = writeBatch(db);
batch.set(doc(db, 'matches', id, 'events', String(seq)),
  { seq, type: 'ball', payload, authorAccountID: uid, createdAt: serverTimestamp() });
batch.update(doc(db, 'matches', id), { lastSeq: seq, updatedAt: serverTimestamp() });
await batch.commit();   // a conflicting writer gets permission-denied: re-read lastSeq and retry
```

### Follow links (decision #7) and juniors (decisions #7, #9)
- `follow: { enabled, expiresAt }`. Off by default; the owner or a scorer turns it on, for **at
  most 7 days** (the app offers 3 h, 24 h by default, 3 days or 7 days). While live, anyone (signed in or not) can **get** that match, its events and its
  line-up by id. Nobody can **list** or search matches they aren't a member of, so the link
  stays unlisted.
- Line-up names: a junior's `publicName` must be initials (`^[A-Z][A-Z. ]{0,5}$`), always. An
  adult's is initials too unless `nameConsent: true` (off by default). Full names live only in
  the owner-only `players` collection.

## Deleting data
- The app's "Delete account and data" deletes `users/{uid}/private/*`, `users/{uid}` and the
  Firebase Auth user (rules allow the owner to do this).
- With sync, it first deletes the matches the user owns (line-up, then the match document), their
  teams and players (`SyncCloudCleanup`). **Events can't be deleted through the rules**
  (append-only); once their match is gone nobody can read them. Erasing them needs admin access:
  an admin script run by the founder (`firebase firestore:delete --recursive matches/<id>`) or a
  Cloud Function (Blaze plan). That's a decision for the board (docs/FIREBASE.md "Deleting
  synced data").

## Deploying
Use the pinned CLI and development provisioning/deployment steps in [EXPO_SETUP.md](EXPO_SETUP.md). Provisioning, provider verification and the documented Auth-deletion recovery edge case remain open; emulator success is not evidence of deployed services.
