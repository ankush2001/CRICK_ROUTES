# firebase/: Firestore data model and security rules

Stream M (Platform: Zara, Leo). The founder's console setup is in [docs/FIREBASE.md](../docs/FIREBASE.md).

| File | What |
|---|---|
| `firestore.rules` | Security rules. Anything not named here is denied. |
| `firestore.indexes.json` | Composite indexes for "my matches" queries. |
| `firebase.json` | Points the CLI and the emulator at the two files above. |
| `tests/*.test.js` | Rules tests against the Firestore emulator (`node:test` + `@firebase/rules-unit-testing`). |

## Running the tests

Needs Node 22+ and Java 21+ (the emulator is a Java program).

```
cd firebase
npm ci
npm test        # starts the emulator, runs tests/*.test.js, stops it
```

The tests use a `demo-` project id, so they never touch a real Firebase project. CI runs them in
the **Firestore rules (emulator)** job on Ubuntu (cheaper than macOS minutes). The emulator jar is
cached in `~/.cache/firebase/emulators` (about 60 MB).

## Data model

Account ids in Firestore are **Firebase Auth uids**. The app keeps its local `acc_…` ids; a
cloud sign-in links the local account to a uid (`Accounts/cloud-links.json` on the phone), and
sync (Leo) writes uids into `ownerAccountID` / `scorerAccountIDs`.

```
users/{uid}                      owner only. displayName, initials, localAccountID, isJunior, createdAt, updatedAt
users/{uid}/private/{doc}        owner only. The only place a phone number may go (e.g. private/contact)
teams/{teamId}                   owner + memberAccountIDs read; owner writes. No contact details
players/{playerId}               owner only. displayName, initials, isJunior (required). No phone numbers
matches/{matchId}                owner + scorers; anyone with the id while the follow link is live
matches/{matchId}/events/{seq}   append-only ball-by-ball log (see below)
matches/{matchId}/lineup/{pid}   what a follow link shows for each player: publicName, isJunior, nameConsent, teamID
```

### Match documents
Allowed fields: `ownerAccountID`, `scorerAccountIDs`, `lastSeq`, `follow`, `title`, `status`,
`config`, `teamNames`, `schemaVersion`, `createdAt`, `updatedAt`. The match document is readable
through a follow link, so it never holds player names or contact details (`config` is the
contract's `MatchConfig`, which has none). **Adding a field is a deliberate rules change** with
a test, reviewed by Maya.

- Created by its owner with `lastSeq == 0` and the follow link off.
- The owner edits details, the scorer list and the follow link. `ownerAccountID` can't change.
- Scorers can change nothing except the `lastSeq` bump that goes with an event.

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

```js
const batch = writeBatch(db);
batch.set(doc(db, 'matches', id, 'events', String(seq)),
  { seq, type: 'ball', payload, authorAccountID: uid, createdAt: serverTimestamp() });
batch.update(doc(db, 'matches', id), { lastSeq: seq, updatedAt: serverTimestamp() });
await batch.commit();   // a conflicting writer gets permission-denied: re-read lastSeq and retry
```

### Follow links (decision #7) and juniors (decisions #7, #9)
- `follow: { enabled, expiresAt }`. Off by default; only the owner turns it on, for **at most
  7 days**. While live, anyone (signed in or not) can **get** that match, its events and its
  line-up by id. Nobody can **list** or search matches they aren't a member of, so the link
  stays unlisted.
- Line-up names: a junior's `publicName` must be initials (`^[A-Z][A-Z. ]{0,5}$`), always. An
  adult's is initials too unless `nameConsent: true` (off by default). Full names live only in
  the owner-only `players` collection.

## Deleting data
- The app's "Delete account and data" deletes `users/{uid}/private/*`, `users/{uid}` and the
  Firebase Auth user (rules allow the owner to do this).
- Teams, players and matches aren't synced yet. Once they are, the owner can delete their team,
  player and match documents, but **events can't be deleted through the rules** (append-only).
  Erasing a deleted account's events needs admin access: a Cloud Function (Blaze plan) or an
  admin script run by the founder (`firebase firestore:delete --recursive matches/<id>`). That's
  a decision for the board before sync ships.

## Deploying
`firebase deploy --only firestore:rules` (and `--only firestore:indexes`) from this folder, after
`firebase use <project-id>`. See docs/FIREBASE.md.
