import { it, expect } from "vitest";
import { contactStore } from "./cloudContacts";
function setup() {
  let value: string | null = null;
  return contactStore({
    get: async () => value,
    set: async (v) => {
      value = v;
    },
  });
}
it("isolates phone numbers by the local account who added them", async () => {
  const store = setup();
  await store.set("a", "p", "+91 91234 56789");
  expect(await store.list("a")).toEqual([
    { playerId: "p", phone: "+919123456789" },
  ]);
  expect(await store.list("b")).toEqual([]);
});
it("validates phones and removes only the deleting account contacts", async () => {
  const store = setup();
  await expect(store.set("a", "p", "abc")).rejects.toThrow("country");
  await store.set("a", "p", "+919123456789");
  await store.set("b", "p", "+919123456780");
  await store.removeFor("a");
  expect(await store.list("a")).toEqual([]);
  expect(await store.list("b")).toHaveLength(1);
});
it("serializes simultaneous contact edits without losing one", async () => {
  const store = setup();
  await Promise.all([
    store.set("a", "p1", "+919123456789"),
    store.set("a", "p2", "+919123456780"),
  ]);
  expect(await store.list("a")).toHaveLength(2);
});
