import {
  beginPhoneSignIn,
  deleteCloudAccount,
  signInGoogle,
} from "./firebaseAuth";
import { beforeEach, it, expect, vi } from "vitest";
const f = vi.hoisted(() => ({
  current: "local",
  enabled: true,
  uid: "cloud",
  signOut: vi.fn(),
  link: vi.fn(),
  signIn: vi.fn(),
  google: vi.fn(),
  confirm: vi.fn(),
  reauth: vi.fn(),
  deleteData: vi.fn(),
  lastSignIn: new Date().toISOString() as string | undefined,
  providers: ["google.com"],
}));
vi.mock("expo-constants", () => ({
  default: {
    get expoConfig() {
      return {
        extra: {
          cloudEnabled: f.enabled,
          googleWebClientId: "test.apps.googleusercontent.com",
        },
      };
    },
  },
}));
vi.mock("./auth", () => ({
  auth: {
    get: async () => ({
      currentId: f.current,
      accounts: [{ id: "local", firebaseUID: f.uid }],
    }),
    link: f.link,
    remove: vi.fn(),
  },
}));
vi.mock("@react-native-firebase/auth", () => ({
  getAuth: () => ({
    currentUser: {
      uid: f.uid,
      metadata: { lastSignInTime: f.lastSignIn },
      providerData: f.providers.map((providerId) => ({ providerId })),
    },
  }),
  reauthenticateWithCredential: f.reauth,
  deleteUser: vi.fn(),
  signOut: f.signOut,
  signInWithPhoneNumber: async () => ({ confirm: f.confirm }),
  GoogleAuthProvider: { credential: (token: string) => token },
  signInWithCredential: f.signIn,
}));
vi.mock("@react-native-google-signin/google-signin", () => ({
  GoogleSignin: {
    configure: vi.fn(),
    hasPlayServices: vi.fn(),
    signOut: vi.fn(),
    signIn: f.google,
  },
}));
vi.mock("./database", () => ({
  database: async () => ({
    sync: {
      markDeleting: vi.fn(),
      clearQueue: vi.fn(),
      markDeleted: vi.fn(),
    },
  }),
}));
vi.mock("./cloudDeletion", () => ({ deleteCloudData: f.deleteData }));
vi.mock("./cloudFirestore", () => ({ deleteOwnedCloudDocuments: vi.fn() }));
vi.mock("./syncEngine", () => ({ waitForSyncUser: vi.fn() }));
beforeEach(() => {
  vi.clearAllMocks();
  f.lastSignIn = new Date().toISOString();
  f.providers = ["google.com"];
  f.reauth.mockResolvedValue({ user: { uid: "cloud" } });
  f.enabled = true;
  f.current = "local";
  f.confirm.mockResolvedValue({ user: { uid: "cloud" } });
  f.google.mockResolvedValue({
    type: "success",
    data: { idToken: "private-token" },
  });
  f.signIn.mockResolvedValue({ user: { uid: "cloud" } });
});
it("does not start cloud auth in local-only builds", async () => {
  f.enabled = false;
  await expect(beginPhoneSignIn("local", "+919123456789")).rejects.toThrow(
    "configured",
  );
  expect(f.signOut).not.toHaveBeenCalled();
});
it("rejects verification after account changes", async () => {
  const confirm = await beginPhoneSignIn("local", "+919123456789");
  f.current = "other";
  await expect(confirm("123456")).rejects.toThrow("account");
  expect(f.confirm).not.toHaveBeenCalled();
  expect(f.link).not.toHaveBeenCalled();
});
it("does not link a cancelled Google sign in", async () => {
  f.google.mockResolvedValue({ type: "cancelled" });
  await expect(signInGoogle("local")).resolves.toBe(false);
  expect(f.signIn).not.toHaveBeenCalled();
  expect(f.link).not.toHaveBeenCalled();
});
it("signs out a result if the local account changed in flight", async () => {
  f.signIn.mockImplementation(async () => {
    f.current = "other";
    return { user: { uid: "cloud" } };
  });
  await expect(signInGoogle("local")).rejects.toThrow("account");
  expect(f.link).not.toHaveBeenCalled();
  expect(f.signOut).toHaveBeenCalledTimes(2);
});
it("links successful Google sign in to the active local profile", async () => {
  expect(await signInGoogle("local")).toBe(true);
  expect(f.link).toHaveBeenCalledWith("local", "cloud");
});
const minutesAgo = (m: number) =>
  new Date(Date.now() - m * 60 * 1000).toISOString();
it("deletes straight away after a recent sign-in", async () => {
  f.lastSignIn = minutesAgo(1);
  await deleteCloudAccount("local");
  expect(f.google).not.toHaveBeenCalled();
  expect(f.reauth).not.toHaveBeenCalled();
  expect(f.deleteData).toHaveBeenCalledTimes(1);
});
it("reauthenticates an old Google sign-in before deleting anything", async () => {
  f.lastSignIn = minutesAgo(30);
  f.reauth.mockImplementation(async () => {
    expect(f.deleteData).not.toHaveBeenCalled();
    return { user: { uid: "cloud" } };
  });
  await deleteCloudAccount("local");
  expect(f.google).toHaveBeenCalledTimes(1);
  expect(f.reauth).toHaveBeenCalledWith(
    expect.objectContaining({ uid: "cloud" }),
    "private-token",
  );
  expect(f.deleteData).toHaveBeenCalledTimes(1);
});
it("deletes nothing when the Google reauthentication is cancelled", async () => {
  f.lastSignIn = minutesAgo(30);
  f.google.mockResolvedValue({ type: "cancelled" });
  await expect(deleteCloudAccount("local")).rejects.toThrow(
    "Nothing has been deleted",
  );
  expect(f.deleteData).not.toHaveBeenCalled();
});
it("deletes nothing when a different Google account is picked", async () => {
  f.lastSignIn = minutesAgo(30);
  f.reauth.mockRejectedValue(
    Object.assign(new Error("user-mismatch"), { code: "auth/user-mismatch" }),
  );
  await expect(deleteCloudAccount("local")).rejects.toThrow("user-mismatch");
  expect(f.deleteData).not.toHaveBeenCalled();
});
it("asks a phone user to verify again, before deleting anything", async () => {
  f.lastSignIn = minutesAgo(30);
  f.providers = ["phone"];
  await expect(deleteCloudAccount("local")).rejects.toThrow(
    "verify your phone number again",
  );
  expect(f.google).not.toHaveBeenCalled();
  expect(f.deleteData).not.toHaveBeenCalled();
});
it("treats a missing or future sign-in time as not recent", async () => {
  f.providers = ["phone"];
  for (const value of [undefined, "not a date", minutesAgo(-10)]) {
    f.lastSignIn = value;
    await expect(deleteCloudAccount("local")).rejects.toThrow("verify");
  }
  expect(f.deleteData).not.toHaveBeenCalled();
});
