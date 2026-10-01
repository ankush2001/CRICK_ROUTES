# Firebase: setup, what's stored where, costs

Stream M (Platform: Zara, Leo). Rules and the data model: [firebase/README.md](../firebase/README.md).

## How it switches on

Firebase is **optional**. The app looks for `ios/CrickRoutes/GoogleService-Info.plist` (it's
copied into the app automatically when present):

| | Without the plist (today, CI, fresh clones, all tests) | With the plist |
|---|---|---|
| Accounts | `LocalAuthService`, exactly as before | `FirebaseAuthService` (wraps the same local accounts) |
| Firebase SDK | never started, no network calls | started at launch |
| Onboarding and Me › Account | "Cloud sign-in isn't set up yet" row | "Continue with Google" |
| Google sign-in URL type | not added | added at build time from the plist (`REVERSED_CLIENT_ID`) |

Test launches (`-uiTesting`, the unit-test host) always stay local-only, even on a Mac that has
the plist. If the plist is missing a key (for example it was downloaded before Google sign-in was
enabled), the app stays local-only and says the setup is incomplete.

The plist is gitignored (`.gitignore`: `GoogleService-Info.plist`). **Never commit it.**

## Founder steps (about 15 minutes, all on the free Spark plan)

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
6. Deploy our rules and indexes (needs Node; one-time `npm i -g firebase-tools` or use `npx`):
   ```
   cd firebase
   npx firebase-tools login
   npx firebase-tools use --add          # pick crick-routes
   npx firebase-tools deploy --only firestore:rules,firestore:indexes
   ```
7. `make run-device` (or `make run-ios`). Me › Account now shows **Continue with Google**.

Nothing in these steps asks for a card. If any screen asks you to upgrade to Blaze, stop: we
don't need it yet.

## What's stored where

| What | Where | Who can see it |
|---|---|---|
| Videos, analyses, teams, players, matches, Me profile | This phone only (Application Support), as before | You |
| Players' mobile numbers | This phone only | The account that added them |
| Local accounts and who's signed in | This phone (Keychain + Application Support) | — |
| Link between a local account and its cloud user | This phone (`Accounts/cloud-links.json`) | — |
| Google sign-in session | This phone's Keychain (managed by the Firebase SDK) | — |
| Your cloud identity (uid, Google name and email) | Firebase Authentication | You and the founder (console) |
| Cloud profile (`users/{uid}`), phone numbers (`users/{uid}/private`) | Firestore, Mumbai. **Not written yet**: sync is Leo's next PR | You only (rules) |

This PR uploads nothing except what Google sign-in itself sends to Firebase Authentication.

**Sign out** signs out of Google in the app too; local data stays on the phone.
**Delete account and data** says, before you confirm, what goes from the phone and what goes
from the cloud. It deletes the cloud side first (cloud profile, then the Firebase user); if
Firebase wants a fresh sign-in first, nothing is deleted anywhere and the app says so.

## Costs (checked 2026-10-01; recheck on firebase.google.com/pricing before enabling anything)

| | Spark (free, no card) | Blaze (pay as you go, card) |
|---|---|---|
| Google sign-in | free | free |
| Firestore | 1 GiB stored, 50k reads, 20k writes, 20k deletes per day | same free tier, then per use |
| Phone (SMS) sign-in | very limited or unavailable without billing (check the console) | charged per SMS sent (varies by country) |
| Cloud Functions | not available | free tier, then per use |
| Hosting (live-follow web link) | 10 GB storage, 360 MB/day transfer | same free tier, then per use |

A scored ball is one event write (plus the match `lastSeq` update: two writes), so a 20-over
match is roughly 250 balls, about 500 writes: Spark covers about 40 matches a day.

## What's still off

- **Phone sign-in.** Built (SMS code with the reCAPTCHA fallback, because the free Apple team has
  no push notifications) but behind `CloudSetup.phoneSignInApproved = false`. It needs the
  founder's yes and probably Blaze. DEBUG builds can try it with `-enablePhoneSignIn` once Phone
  is enabled in the console.
- **Sync** of teams, players and matches, and **live following** (snapshot listeners): Leo, next.
- **Web follow link** (decision #7, Firebase Hosting): Leo, after sync.
- **Sign in with Apple:** needs a paid Apple Developer account.
- **Storage** (video upload): not set up.
- **Erasing synced events** of a deleted account needs admin access (see firebase/README.md).

## For developers

- `Data/AuthCloudSetup.swift`: decides local-only vs Firebase (`CloudSetup.current`,
  `makeAuthService()`), and the phone flag.
- `Data/AuthCloud.swift`: cloud user, links, the migration plan (`CloudLinkPlan`), error messages.
- `Data/AuthFirebaseService.swift`: `FirebaseAuthService: AuthService`, tested with a fake backend.
- `Data/AuthFirebaseBackend.swift`: the only file that imports Firebase / GoogleSignIn.
- Packages are pinned in `ios/tools/gen_pbxproj.py` (`remote_packages`: firebase-ios-sdk
  12.19.2 with FirebaseCore, FirebaseAuth, FirebaseFirestore; GoogleSignIn-iOS 10.0.0). The
  Firebase package graph also *resolves* GoogleAppMeasurement and an ads conversion package, but
  neither is linked into the app (no analytics or ad code ships).
- Disk: the cloned packages take about 1.2 GB, plus about 0.5 GB of SwiftPM cache. Use
  `-clonedSourcePackagesDirPath $TMPDIR/cr-<you>/spm` so they're deleted with your build folder.
