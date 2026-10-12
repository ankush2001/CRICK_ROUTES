# Accounts, sharing & shot placement — spec v0.1

> **Current context — 2026-10-12:** This is the original accounts/collaboration design. Current Expo identities, SQLite storage, transfer permissions and Firebase adapters are in `mobile/src/data/` and `packages/core/src/scoring/`. QR payload checksums detect corruption; they are not cryptographic signatures. Cloud provisioning and deletion recovery remain open in [Firebase setup](../firebase/EXPO_SETUP.md).

Brainstorm and decisions for streams **I** (accounts and profile) and **J** (scoring collaboration and shot placement).
Principle: **build what works honestly on one phone now, with the data model ready for a server later.**
Anything that needs a server is behind a protocol, with a local implementation, and is labelled in the UI.

## What needs a server (and what doesn't)

| Feature | Without a server (V1, now) | Needs a backend (later) |
|---|---|---|
| Account, login/logout | Local account on this phone (Keychain), switchable, with sign-out | Cloud accounts, multi-device, password reset |
| Sign in with Apple | Code ready behind `AuthService`; **needs a paid Apple Developer account** (the free team can't use it) | Server verifies Apple identity tokens |
| Phone-number login (OTP) | ❌ Can't verify a phone without an SMS service | OTP service (e.g. Firebase Auth / Twilio) |
| Add a player by mobile number | ✅ Pick from Contacts or type a number; saved on the player locally | Match the number to a registered user |
| Invite to the app | ✅ Share sheet / SMS draft with an app link, **sent by the user** | Deep link + install attribution |
| QR: add a player to a team | ✅ A team QR carries a **checksummed snapshot of the roster**; scanning on another phone imports or merges it | Live shared team |
| QR: join a match | ✅ The match QR shares a **read-only snapshot** (scorecard so far) | Live following while it's scored |
| Only authorised people can score | ✅ Matches have an **owner and a scorer list**; on this phone only the scorer account can record balls; a handover QR transfers scoring | Enforced server-side across devices |

## Stream I — Accounts and profile

- `AuthService` protocol (`currentAccount`, `signIn…`, `signOut`, an `AsyncStream` of state changes) with **`LocalAuthService`** (V1) and a **`AppleAuthService` stub** that isn't enabled until the paid account exists.
- **Account** = `id`, display name, optional email or phone, created date, avatar initials/colour. Stored in the Keychain (identity) plus Application Support (profile).
- **Onboarding:** welcome → "Create your profile" (name, batting hand, role, level) → optional "This is me" link to a roster player (reusing the Me profile). **Skippable**: the app works signed out as a guest.
- **Sign out:** keeps local data on the phone (it belongs to this device), clearly explained. **Delete account and data** is separate and confirmed twice.
- **Account switcher** (two people sharing a phone at nets), a simple list.
- Me tab › Account section: signed-in state, Sign out, Delete, "Sign in with Apple — coming soon (needs developer account)".
- Session persistence across launches; the Me profile migrates into the account on first sign-in.
- Every match, session and roster change is stamped with the `accountID` that created it (additive fields), so a future server can sync ownership.

## Stream J — Scoring collaboration and shot placement

### Shot placement (the scoring-pad upgrade)
- After a scoring key (1, 2, 3, 4, 6, or 0 with contact), an optional **field map sheet** opens: a top-down oval with the pitch in the middle and named regions (fine leg, square leg, mid-wicket, mid-on, straight, mid-off, cover, point, third man…), **mirrored for left-handers**.
- **Tap where the ball went**. The angle and distance (inner ring/outer ring/boundary) are recorded. A second row picks the **shot type** (drive, cut, pull, flick, sweep, defence, edge…), preselected from the region.
- **Skip is always one tap**, and "always ask / ask for boundaries only / never" is a setting. Scoring speed comes first.
- **Contract:** add an optional `shot` to `BallEvent`: `{ angleDeg (0 = straight, + = off side, batter frame), distance: inner|outer|boundary, type }`. It's backward compatible (old JSON decodes), and it's documented in `contract/scoring/README.md` and the schema.
- **Uses:** a wagon wheel on the scorecard (per batter), a player-profile wagon wheel (career scoring zones), and later a comparison with the video analysis's scoring zones.

### Roles and QR
- `MatchConfig` gains optional `ownerAccountID` and `scorerAccountIDs`. The UI shows **"You're scoring"** or **"View only — ask the scorer to hand over"**.
- **Team QR** (Teams › team › Share): encodes a compact, versioned, checksummed roster payload (`crickroutes://team?...` or JSON). **Scan** (Teams › Scan QR, using the camera) shows a preview → import as a new team or merge players (matched by name + phone).
- **Match QR** (scoring screen › Share): a read-only match snapshot. Scanning opens the scorecard as **view only**.
- **Handover QR:** the current scorer shows it; scanning on another phone imports the match with scoring rights. The old device becomes view-only (honest note: V1 can't stop two phones scoring the same match; a server can).
- **Add player by mobile:** in the team editor, "Add from Contacts" (CNContactPicker, which grants only the picked contact and needs no full contacts permission) or type a number. The number is stored locally on the roster player, **never** in match JSON or fixtures (privacy).
- **Invite:** "Invite <name> to Crick Routes" opens an SMS/share draft with a friendly message and a link; the user taps Send. The app never sends messages itself.

### Privacy
Phone numbers stay on this device, are shown only to the account that added them, and are removed when the player is deleted. QR payloads include names and roles, **not** phone numbers.

## Parallel work: the simulator lock
Streams I and J share one simulator. Before installing or launching on it, take the lock:
`until mkdir /tmp/crickroutes-sim.lock 2>/dev/null; do sleep 5; done`. Release it with `rmdir /tmp/crickroutes-sim.lock` as soon as the screenshots are taken. Hold it for at most about 5 minutes at a time.
