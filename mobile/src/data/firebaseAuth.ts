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
