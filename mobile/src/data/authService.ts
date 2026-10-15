export interface Account {
  id: string;
  displayName: string;
  createdAt: string;
  firebaseUID?: string;
  playerId?: string;
}
export interface AccountBook {
  version: 1;
  currentId: string | null;
  accounts: Account[];
}
export interface IdentityStore {
  get(): Promise<string | null>;
  set(value: string): Promise<void>;
}
export function authService(store: IdentityStore) {
  let pending: Promise<unknown> = Promise.resolve();
  async function get(): Promise<AccountBook> {
    const value = await store.get();
    if (value === null) return { version: 1, currentId: null, accounts: [] };
    const book = JSON.parse(value) as AccountBook;
    if (
      book.version !== 1 ||
      !Array.isArray(book.accounts) ||
      new Set(book.accounts.map((a) => a.id)).size !== book.accounts.length ||
      book.accounts.some(
        (a) =>
          typeof a.id !== "string" ||
          !a.id ||
          typeof a.displayName !== "string" ||
          !Number.isFinite(Date.parse(a.createdAt)),
      ) ||
      (book.currentId !== null &&
        !book.accounts.some((a) => a.id === book.currentId))
    )
      throw new Error(
        "Account storage is unreadable. Preserve this device’s data before recovering it.",
      );
    return book;
  }
  function update(change: (book: AccountBook) => void): Promise<AccountBook> {
    const job = pending.then(async () => {
      const book = await get();
      change(book);
      await store.set(JSON.stringify(book));
      return book;
    });
    pending = job.catch(() => undefined);
    return job;
  }
  return {
    get,
    create: (a: Account) =>
      update((book) => {
        const displayName = a.displayName.trim().replace(/\s+/g, " ");
        if (
          !displayName ||
          displayName.length > 80 ||
          !a.id ||
          book.accounts.some((p) => p.id === a.id) ||
          !Number.isFinite(Date.parse(a.createdAt))
        )
          throw new Error(
            "Enter a unique account and a name up to 80 characters.",
          );
        book.accounts.push({ id: a.id, displayName, createdAt: a.createdAt });
        book.currentId = a.id;
      }),
    select: (id: string) =>
      update((book) => {
        if (!book.accounts.some((a) => a.id === id))
          throw new Error("Account not found.");
        book.currentId = id;
      }),
    signOut: () =>
      update((book) => {
        book.currentId = null;
      }),
    edit: (id: string, values: Pick<Account, "displayName" | "playerId">) =>
      update((book) => {
        const a = book.accounts.find((a) => a.id === id);
        if (!a) throw new Error("Account not found.");
        const name = values.displayName.trim().replace(/\s+/g, " ");
        if (!name || name.length > 80)
          throw new Error("Enter a name up to 80 characters.");
        a.displayName = name;
        a.playerId = values.playerId;
      }),
    link: (id: string, uid: string) =>
      update((book) => {
        const a = book.accounts.find((a) => a.id === id);
        if (!a || !uid) throw new Error("Choose an account first.");
        // Relinking would silently hide everything synced under the old cloud account
        // (sync records are per uid). A different cloud account needs its own local profile.
        if (a.firebaseUID && a.firebaseUID !== uid)
          throw new Error(
            "This profile is linked to a different cloud account. Sign in with that account, or create a new local profile for this one.",
          );
        if (
          book.accounts.some(
            (other) => other.id !== id && other.firebaseUID === uid,
          )
        )
          throw new Error(
            "This cloud account is linked to another local account.",
          );
        a.firebaseUID = uid;
      }),
    remove: (id: string) =>
      update((book) => {
        book.accounts = book.accounts.filter((a) => a.id !== id);
        if (book.currentId === id) book.currentId = null;
      }),
  };
}
