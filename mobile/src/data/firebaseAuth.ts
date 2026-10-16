import Constants from "expo-constants";
import { auth } from "./auth";
export const cloudConfigured = () =>
  Constants.expoConfig?.extra?.cloudEnabled === true;
export async function cloudAuth() {
  if (!cloudConfigured())
    throw new Error(
      "Cloud sign-in is not configured in this development build.",
    );
  const sdk = await import("@react-native-firebase/auth");
  return { sdk, instance: sdk.getAuth() };
}
export async function signOutCloud() {
  if (!cloudConfigured()) return;
  const { sdk, instance } = await cloudAuth();
  await sdk.signOut(instance);
}
export async function beginPhoneSignIn(accountId: string, phone: string) {
  if (!/^\+[1-9]\d{7,14}$/.test(phone.replace(/\s/g, "")))
    throw new Error("Enter your number with country code, such as +91…");
  const { sdk, instance } = await cloudAuth();
  if ((await auth.get()).currentId !== accountId)
    throw new Error("The local account changed. Start sign-in again.");
  await sdk.signOut(instance);
  const result = await sdk.signInWithPhoneNumber(
    instance,
    phone.replace(/\s/g, ""),
  );
  return async (code: string) => {
    if ((await auth.get()).currentId !== accountId)
      throw new Error("The local account changed. Start sign-in again.");
    const user = await result.confirm(code);
    if (!user) throw new Error("Verification did not complete.");
    if ((await auth.get()).currentId !== accountId) {
      await sdk.signOut(instance);
      throw new Error("The account changed during verification.");
    }
    try {
      await auth.link(accountId, user.user.uid);
    } catch (e) {
      await sdk.signOut(instance);
      throw e;
    }
  };
}

export async function signInGoogle(accountId: string): Promise<boolean> {
  const { sdk, instance } = await cloudAuth();
  const webClientId = Constants.expoConfig?.extra?.googleWebClientId;
  if (typeof webClientId !== "string" || !webClientId)
    throw new Error(
      "Google sign-in needs the Firebase web OAuth client ID in this build.",
    );
  if ((await auth.get()).currentId !== accountId)
    throw new Error("Choose the local account before signing in.");
  const { GoogleSignin } =
    await import("@react-native-google-signin/google-signin");
  GoogleSignin.configure({ webClientId });
  await sdk.signOut(instance);
  await GoogleSignin.signOut();
  await GoogleSignin.hasPlayServices({ showPlayServicesUpdateDialog: true });
  const response = await GoogleSignin.signIn();
  if (response.type !== "success") return false;
  if ((await auth.get()).currentId !== accountId)
    throw new Error("The local account changed. Start sign-in again.");
  if (!response.data.idToken)
    throw new Error("Google did not return a sign-in token.");
  const result = await sdk.signInWithCredential(
    instance,
    sdk.GoogleAuthProvider.credential(response.data.idToken),
  );
  if ((await auth.get()).currentId !== accountId) {
    await sdk.signOut(instance);
    throw new Error("The account changed during sign-in.");
  }
  try {
    await auth.link(accountId, result.user.uid);
  } catch (error) {
    await sdk.signOut(instance);
    throw error;
  }
  return true;
}
/** Firebase refuses to delete a user whose sign-in is older than about 5 minutes. */
export const RECENT_SIGN_IN_MS = 4 * 60 * 1000;
export class CancelledDeletion extends Error {}
/**
 * Settle Firebase's recent-sign-in rule *before* anything is deleted, so the cloud data is
 * never removed while the sign-in itself can't be (requires-recent-login). Google users are
 * reauthenticated with the same Google account; phone users are asked to verify again first.
 */
async function ensureRecentSignIn(
  sdk: Awaited<ReturnType<typeof cloudAuth>>["sdk"],
  user: NonNullable<
    Awaited<ReturnType<typeof cloudAuth>>["instance"]["currentUser"]
  >,
  accountId: string,
  now = Date.now(),
) {
  const last = Date.parse(user.metadata?.lastSignInTime ?? "");
  if (
    Number.isFinite(last) &&
    now - last >= 0 &&
    now - last < RECENT_SIGN_IN_MS
  )
    return;
  const providers = (user.providerData ?? []).map((p) => p.providerId);
  if (providers.includes("google.com")) {
    const webClientId = Constants.expoConfig?.extra?.googleWebClientId;
    if (typeof webClientId !== "string" || !webClientId)
      throw new Error(
        "Google sign-in needs the Firebase web OAuth client ID in this build. Nothing has been deleted.",
      );
    const { GoogleSignin } =
      await import("@react-native-google-signin/google-signin");
    GoogleSignin.configure({ webClientId });
    await GoogleSignin.signOut();
    const response = await GoogleSignin.signIn();
    if (response.type !== "success" || !response.data.idToken)
      throw new CancelledDeletion(
        "Deletion cancelled. Nothing has been deleted.",
      );
    if ((await auth.get()).currentId !== accountId)
      throw new Error("The account changed. Nothing has been deleted.");
    // Fails (user-mismatch) if a different Google account was picked: nothing is deleted.
    await sdk.reauthenticateWithCredential(
      user,
      sdk.GoogleAuthProvider.credential(response.data.idToken),
    );
    return;
  }
  throw new Error(
    "For your security, verify your phone number again in Cloud sign-in, then delete within 4 minutes. Nothing has been deleted.",
  );
}
/** Deletion requires Firebase's recent-login check; local identity is retained on failure. */
export async function deleteCloudAccount(accountId: string) {
  const book = await auth.get(),
    account = book.accounts.find((a) => a.id === accountId);
  if (book.currentId !== accountId || !account?.firebaseUID)
    throw new Error("Sign in to this cloud account before deleting it.");
  const { sdk, instance } = await cloudAuth();
  const user = instance.currentUser;
  if (!user || user.uid !== account.firebaseUID)
    throw new Error("Sign in to this cloud account before deleting it.");
  await ensureRecentSignIn(sdk, user, accountId);
  const { database } = await import("./database");
  const { deleteCloudData } = await import("./cloudDeletion");
  const { deleteOwnedCloudDocuments } = await import("./cloudFirestore");
  const { waitForSyncUser } = await import("./syncEngine");
  const d = await database();
  await deleteCloudData(user.uid, {
    markDeleting: () => d.sync.markDeleting(user.uid),
    waitForSync: () => waitForSyncUser(user.uid),
    deleteOwnedCloudData: () => deleteOwnedCloudDocuments(user.uid, accountId),
    deleteIdentity: async () => {
      if (
        (await auth.get()).currentId !== accountId ||
        instance.currentUser?.uid !== user.uid
      )
        throw new Error("The account changed during deletion.");
      await sdk.deleteUser(user);
    },
    clearQueue: () => d.sync.clearQueue(user.uid),
    markDeleted: () => d.sync.markDeleted(user.uid),
  });
  // Caller now deletes the local account's data and identity. Keep it if cloud deletion failed.
  return { uid: user.uid };
}
