# firebase/: Firestore data model and security rules

Stream M (Platform: Zara, Leo). The founder's console setup is in [docs/FIREBASE.md](../docs/FIREBASE.md).

| File | What |
|---|---|
| `firestore.rules` | Security rules. Anything not named here is denied. |
| `firestore.indexes.json` | No composite indexes (every query uses one field); field overrides exempting big, unqueried maps from indexing. Each query and its index: docs/FIREBASE.md "Indexes". |
| `firebase.json` | Points the CLI and the emulator at the files above, and Hosting at `hosting/` (with its security headers). |
| `hosting/` | The website. **Landing page** at `/` (`index.html`, `privacy.html`, `404.html`, `assets/`: `site.css`, `site.js`, `boot.js`, optimised images; Growth, Lena). **Live follow page** (decision #7) at `/follow` and `/m/<code>`: `follow.html`, `follow.js` (Firebase calls), `follow-core.js` (the logic, no browser code), `style.css`. |
| `tests/*.test.js` | Rules tests against the Firestore emulator (`node:test` + `@firebase/rules-unit-testing`), `web.test.js` for `follow-core.js` (plain Node), `site.test.js` (the website's files and headers, plain Node), `indexes.test.js` (indexes vs the queries in the code), `headers.test.js` (Hosting headers and caching in `firebase.json`, plain Node) and `hosting.test.js` (routes and headers against the Hosting emulator). |
| `load/run.js` | Load test on the emulator: concurrent scorers and live followers (`npm run load`; docs/FIREBASE.md "Load test"). |

## Website layout

| URL | Serves | Search engines | CSP |
|---|---|---|---|
| `/`, `/privacy` | Landing page, privacy policy | indexed | strict: `default-src 'none'`, self-hosted files only |
| `/?m=<code>` | Landing page, whose first script (`assets/boot.js`) forwards to `/follow?m=<code>` | — | strict |
| `/follow?m=<code>`, `/m/<code>` | Live follow page | `noindex` (header and meta) | allows `www.gstatic.com` (Firebase library) and Firestore |
| anything else | `404.html` | `noindex` (meta) | strict (meta) |

**Why the follow page moved:** the app shares `https://<project>.web.app/?m=<code>` (`LiveLink.url`
in `ios/CrickRoutes/Data/SyncService.swift`), so links already sent point at `/`. Hosting rewrites
and redirects can't match a query string, so `/` stays the landing page and a tiny blocking
script forwards any visit with `?m=` to `/follow`. New links can point at `/follow?m=` directly
(a one-line app change: append `follow` to `followBaseURL`); both keep working.

**Rules for the website:** no inline scripts or styles (the CSP forbids them), no third-party
files, no analytics or cookies, every image has alt text, example data is labelled, and copy
follows `marketing/promise.md` §4. `site.test.js` checks these.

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
cloud sign-in links the local account to a uid (`Accounts/cloud-links.json` on the phone), and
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
`npx firebase-tools deploy --only hosting,firestore:rules,firestore:indexes` from this folder,
after `npx firebase-tools use <project-id>`. The founder deploys; see docs/FIREBASE.md.
