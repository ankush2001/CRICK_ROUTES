# Firebase for the shared Expo app

One Firebase project serves the iOS and Android builds. The shared app uses the existing Firestore rules and event protocol; videos stay on the device. The app is deliberately local-only until both native Firebase configuration files are supplied to an Expo development build.

## Provisioned development project (14 October 2026)

`crick-routes-dev` (owner kushchoudhary2611@gmail.com, Spark plan, no billing) has Firestore in `asia-south1`, the iOS and Android apps `app.crickroutes.migration`, a web app for live follow, and deployed rules, indexes and Hosting at https://crick-routes-dev.web.app. Authentication providers are not enabled yet. Native iOS builds with Firebase: export the variables from `mobile/.env.local` before `pod install` (`react-native.config.js` only links React Native Firebase when `GOOGLE_SERVICES_PLIST` and `GOOGLE_SERVICES_JSON` are set). `mobile/firebase.json` holds React Native Firebase settings so its build script doesn't read the backend `firebase/firebase.json`. The setup script now reruns cleanly: it recognises existing apps by `namespace` and replaces the downloaded config files.

## Earlier state (12 October 2026)

The Firebase CLI is pinned to 15.32.0 in this folder's lockfile. The machine is not authenticated: `firebase projects:list --non-interactive` reports `Failed to authenticate, have you run firebase login?`. No project has been created, configured or deployed during this migration. The existing Firestore rules and web-follow emulator suite passed all 63 tests using an isolated Java 21 runtime. Expo/EAS authentication is a separate step.

## Provision a development backend

From this folder, after installing Node and `npm ci`:

```sh
npx firebase login
node scripts/setup.mjs --project=YOUR_UNIQUE_DEV_PROJECT_ID --location=YOUR_REGION
node scripts/setup.mjs --project=YOUR_UNIQUE_DEV_PROJECT_ID --location=YOUR_REGION --apply --deploy
```

The first setup command only prints the plan. Choose the Firestore region before applying; this location cannot be changed in place. The script checks existing projects/apps/database, creates missing development resources, downloads the matching iOS/Android SDK files, and optionally deploys the checked-in rules, indexes and live-follow Hosting. It never enables billing, Cloud Functions or video Storage. If a command fails, fix that condition and rerun; existing resources are reused. Keep production in a separate project.

In Firebase Console → Authentication, enable the provider(s) you will test. Phone sign-in requires platform setup (iOS APNs/reCAPTCHA, Android SHA fingerprints) and test numbers/codes for initial verification. Real SMS may require paid service configuration; this setup does not enable billing. Never disable app verification in a release build. Google sign-in requires the OAuth client configuration and Android signing fingerprints belonging to the actual EAS build.

The native files are saved to `mobile/firebase/GoogleService-Info.plist` and `mobile/firebase/google-services.json`, both ignored by Git. From `mobile`, set:

```sh
export GOOGLE_SERVICES_PLIST=./firebase/GoogleService-Info.plist
export GOOGLE_SERVICES_JSON=./firebase/google-services.json
```

Set `EXPO_PUBLIC_GOOGLE_WEB_CLIENT_ID` to the Google OAuth web client ID used by native Google sign-in. Set `EXPO_PUBLIC_FOLLOW_BASE_URL` to the deployed live-follow site when enabling shareable web links. These public identifiers/URLs are not secret credentials; they must match the chosen development project.

For EAS, store these as file environment variables named `GOOGLE_SERVICES_PLIST` and `GOOGLE_SERVICES_JSON`. Build a new development client; changing these values cannot enable native Firebase in an already-built local-only app or Expo Go. The migration app IDs are `app.crickroutes.migration`; existing native app IDs/data are preserved until migration acceptance.

## Verify before release

Run `npm test` here using Java 21+, then test two development builds against the development project: sign in; opt a match into cloud from Cloud & following; score/undo/correct offline and retry; kill/reopen during pending writes; switch local accounts during sync; make concurrent scorer edits and resolve each conflict choice; verify both copies are retained; remove a scorer; create/revoke/expire a follow link; confirm junior initials and absence of phone numbers. The hosting page reads the same summary as the mobile scorer.

Automated local tests cover the ported protocol, persisted pending operation IDs, account cancellation and conflict backup. Native network, SMS, Google provider and device lifecycle behavior still require real configured builds; pure tests do not establish those claims.

## References

- [Firebase CLI](https://firebase.google.com/docs/cli)
- [Firebase projects and app registrations](https://firebase.google.com/docs/projects/learn-more)
- [React Native Firebase Firestore](https://rnfirebase.io/firestore/usage)

## Current provisioning and recovery status

The Expo adapters, durable outbox, member/follow UI and account cleanup are implemented. Rules have been checked locally with the Firestore emulator; this does **not** mean a Firebase project exists or rules are deployed. The last CLI account inspection found no Firebase sign-in. Provisioning must finish after the owner signs in, using the setup script above, followed by downloading the platform app configuration and running real-device phone/Google authentication and sync checks. No billing or production deployment was enabled by the migration.

A remaining recovery edge case needs an explicit backend recovery design: if the app process dies after Firebase Auth successfully deletes a user but before SQLite records `deleted`, the local profile can retain a `deleting` marker even though the remote identity no longer exists. The marker safely blocks queued writes and is deliberately not cleared automatically; ordinary reauthentication may be impossible. Do not relink that profile to an unrelated/new UID or claim deletion completed based solely on missing local auth state. A recovery action should verify that the original Firebase UID was deleted before finishing local cleanup. The data-cleanup phase precedes Auth deletion, so this failure window does not re-create the deleted cloud records. Reliable reconciliation of these two stores is still pending.
