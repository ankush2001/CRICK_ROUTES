# Firebase users on the iPhone: founder checklist

Written 2026-10-15 by Zara (Platform) for `feature/backend-landing`. Use it on an iPhone development build with cloud on (`mobile/.env.local` exported before `pod install`, project `crick-routes-dev`), after the coordinator deploys this branch's Hosting, rules and indexes. Allow about 20 minutes. Write down anything that differs from the "Expect" lines.

You'll need a second device (another phone or a laptop browser) for step 4.

## 0. Console steps only you can do (once)

Firebase Console → project **crick-routes-dev**:

1. **Authentication → Sign-in method → Phone → Phone numbers for testing.** Add a made-up number, for example `+91 99999 00001`, with code `123456`. A test number never sends a real SMS and costs nothing. Real SMS can need billing (the Blaze plan); don't turn that on without deciding it first.
2. **Authentication → Sign-in method → Google.** Check that it's enabled and that the **project support email** is set (Google sign-in won't work without it).
3. **Google Cloud Console → APIs & Services → OAuth consent screen** (same project). Set the app name "Crick Routes" and your support email, so the Google sheet doesn't show the raw project id.
4. **Project settings → Your apps → Crick Routes Expo Android.** Add the SHA-1 and SHA-256 of the key that signs the Android build you test (debug keystore or EAS). Without them, Google and phone sign-in fail on Android. iPhone doesn't need this.
5. **iPhone phone sign-in:** without an APNs key (which needs the paid Apple Developer membership), Firebase checks the app with a reCAPTCHA page in Safari. That's expected; don't upload anything for this test.
6. **Authentication → Settings → Authorized domains:** nothing to change now. The follow page doesn't sign anyone in. Add `crickroutes.com` here only if a web sign-in is ever added on that domain.

## 1. Sign in with Google

1. Me → create a local profile called "Test Google" (or select it).
2. Tap **Sign in with Google** and pick your Google account.
   - Expect: "Google account connected." The Cloud sign-in card says "This profile has a cloud identity link."
3. Me → **Cloud sync, collaboration & follow**.
   - Expect: the top card shows "Test Google · <a long id>". That id is your Firebase uid.
4. Tap **Back up roster & profile**.
   - Expect: no error. In Console → Firestore, `users/<uid>` exists with `displayName`, `initials` and `localAccountID`, and **no phone number**. `players/*` hold names and initials, never a phone number.

## 2. Sign in with the test phone number

Use a **separate** local profile. A profile linked to Google now refuses to be relinked to a different cloud account, because its synced matches would disappear from it. Google and phone sign-ins create separate Firebase accounts; they aren't merged.

1. Me → create a local profile "Test Phone". Selecting it signs the Google account out of the cloud.
2. Cloud sign-in card: enter `+919999900001`, then tap **Send verification SMS**. Complete the reCAPTCHA page if Safari opens it.
   - Expect: "Verification code sent." No real SMS arrives.
3. Enter `123456`, then tap **Verify phone**.
   - Expect: "Phone verified." Console → Authentication shows a user with that phone number. Firestore holds no phone number anywhere.
4. Optional check: on "Test Phone", tap **Sign in with Google**.
   - Expect: an error saying the profile is linked to a different cloud account. Nothing changes.

## 3. Score a match with cloud on

1. Select "Test Google" again, then tap **Sign in with Google** again. Switching profiles signs you out of the cloud, which is a known gap.
2. Create a short match (2 overs, two small teams with junior players) and score a few balls.
3. Me → Cloud & following → on the match card, tap **Enable cloud backup for this match**.
   - Expect: "synced · N confirmed cloud operations".
4. Turn on aeroplane mode. Score two more balls, undo one, then correct a past ball. Turn aeroplane mode off and tap **Sync latest saved score**.
   - Expect: synced, with no error. The count goes up.
5. Kill the app while it's offline with unsent balls. Reopen it, go online, then open Cloud & following and tap **Sync latest saved score**.
   - Expect: nothing is lost.

## 4. Open the follow link on another device

1. On the synced match, tap **Share 6-day live link** and send it to your other device.
   - Expect: the link looks like `https://crick-routes-dev.web.app/follow?m=<code>`.
2. Open it on the other device.
   - Expect: the live score, with every player shown by **initials only**.
3. Score a ball on the iPhone and sync it.
   - Expect: the other device updates within a few seconds.
4. Open an **old-style** link `https://crick-routes-dev.web.app/?m=<same code>`.
   - Expect: it forwards to `/follow?m=…` and shows the same match.
5. Open `https://crick-routes-dev.web.app/`.
   - Expect: the landing page ("Coming soon", no store or email links).
6. In the app, tap **Turn off live link**, then refresh the other device.
   - Expect: "Link expired".
7. On the other device, turn on aeroplane mode and open the link.
   - Expect: "Waiting for a connection…", not "Link expired".

## 5. Sign out and back in

1. Me → **Continue as guest**.
   - Expect: no profile is selected, and Cloud & following says "Sign in from Me to sync."
2. Select "Test Google", then tap **Sign in with Google**.
   - Expect: the match card shows its earlier synced state. Tap **Refresh cloud matches** and the match is listed.

## 6. Delete the test accounts

1. Wait **at least 5 minutes** after the last Google sign-in. This tests the recent-sign-in fix.
2. On "Test Google", go to Me → **Delete account and data** → **Delete**.
   - Expect: Google's account sheet appears first. **Cancel it once.** Expect "Deletion cancelled. Nothing has been deleted." and the match still in Firestore.
3. Delete again and pick the same Google account.
   - Expect: "Account deleted." In Console, `users/<uid>`, the owned match and its line-up, and the teams and players are gone. The user is gone from Authentication. The follow link shows "Link expired". The match's events stay in Firestore but nobody can read them; erasing them needs an admin clean-up (board decision).
4. On "Test Phone", more than 4 minutes after verifying, tap **Delete account and data**.
   - Expect: "verify your phone number again… Nothing has been deleted."
5. Verify the phone again (step 2.2 and 2.3), then delete within 4 minutes.
   - Expect: "Account deleted", and the phone user is gone from Authentication.
6. If anything fails mid-way, the profile stays paused ("Account deletion is pending"). Note the exact message, and remove leftovers in Console by hand.

## Known user-flow gaps (not fixed in this branch)

| Severity | Gap |
|---|---|
| Medium | **Auth-deletion recovery** (firebase/EXPO_SETUP.md): if the app dies after Firebase deletes the sign-in but before the phone records it, the profile stays "deleting" and can't sign in to that account again. It needs a recovery design. Deleting the local profile still needs a cloud sign-in. |
| Medium | **Google and phone are separate cloud accounts.** There's no "add phone to my Google account" (Firebase account linking). The relink guard prevents silent data loss, but users need a second profile. This is a product decision. |
| Medium | **Switching local profiles signs out of the cloud.** Coming back to a profile needs the Google sheet or SMS again. |
| Medium | **Adding a scorer means pasting their Firebase uid.** There's no invite or QR for scorers yet. |
| Low | The cloud profile `users/{uid}` is only written by **Back up roster & profile**, not at sign-in. |
| Low | There's no sign-in step in first run (Google first, then a local profile, then guest), and no separate "Sign out of cloud" button. **Continue as guest** does both. |
| Low | The live link is always 6 days; there's no 3 h, 24 h or 3-day choice yet. In-app following doesn't say when it's showing an offline score. |
| Low | After account deletion, the uid stays in other owners' `scorerAccountIDs`, and events of deleted matches stay unreadable until an admin clean-up. |
