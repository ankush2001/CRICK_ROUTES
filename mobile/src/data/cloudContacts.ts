import type { IdentityStore } from "./authService";
export interface PlayerContact {
  playerId: string;
  phone: string;
}
interface Book {
  version: 1;
  contacts: { accountId: string; playerId: string; phone: string }[];
}
export function contactStore(storage: IdentityStore) {
  let writing: Promise<unknown> = Promise.resolve();
  async function get(): Promise<Book> {
    const value = await storage.get();
    if (!value) return { version: 1, contacts: [] };
    const book = JSON.parse(value) as Book;
    if (
      book.version !== 1 ||
      !Array.isArray(book.contacts) ||
      book.contacts.some(
        (c) =>
          typeof c.accountId !== "string" ||
          typeof c.playerId !== "string" ||
          !/^\+[1-9]\d{7,14}$/.test(c.phone),
      )
    )
      throw new Error(
        "Saved contacts could not be read. Preserve this device data before recovery.",
      );
    return book;
  }
  function change(edit: (b: Book) => void) {
    const job = writing.then(async () => {
      const book = await get();
      edit(book);
      await storage.set(JSON.stringify(book));
    });
    writing = job.catch(() => undefined);
    return job;
  }
  return {
    async list(accountId: string): Promise<PlayerContact[]> {
      return (await get()).contacts
        .filter((c) => c.accountId === accountId)
        .map(({ playerId, phone }) => ({ playerId, phone }));
    },
    set(accountId: string, playerId: string, value: string) {
      const phone = value.replace(/[\s()-]/g, "");
      if (!accountId || !playerId || !/^\+[1-9]\d{7,14}$/.test(phone))
        return Promise.reject(
          new Error("Use a phone number with country code, such as +91…"),
        );
      return change((b) => {
        b.contacts = b.contacts.filter(
          (c) => c.accountId !== accountId || c.playerId !== playerId,
        );
        b.contacts.push({ accountId, playerId, phone });
      });
    },
    remove: (accountId: string, playerId: string) =>
      change((b) => {
        b.contacts = b.contacts.filter(
          (c) => c.accountId !== accountId || c.playerId !== playerId,
        );
      }),
    removeFor: (accountId: string) =>
      change((b) => {
        b.contacts = b.contacts.filter((c) => c.accountId !== accountId);
      }),
    clear: () =>
      change((b) => {
        b.contacts = [];
      }),
  };
}
