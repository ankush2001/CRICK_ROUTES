import { beginPhoneSignIn, signInGoogle } from "./firebaseAuth";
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
  getAuth: () => ({ currentUser: { uid: f.uid } }),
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
beforeEach(() => {
  vi.clearAllMocks();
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
