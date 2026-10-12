import { DatabaseSync } from "node:sqlite";
import { beforeEach, afterEach, it, expect } from "vitest";
import fixture from "../../../contract/scoring/fixtures/correction-ball-edit.json";
import { decodeMatch } from "@crick-routes/core/src/scoring/match";
import { syncRepository } from "./syncRepository";
import { drainSync } from "./syncEngine";
let db: DatabaseSync;
let repo: ReturnType<typeof syncRepository>;
beforeEach(async () => {
  db = new DatabaseSync(":memory:");
  repo = syncRepository({
    async run(s, ...p) {
      return db.prepare(s).run(...p);
    },
    async all<T>(s: string, ...p: (string | number)[]) {
      return db.prepare(s).all(...p) as T[];
    },
  });
  await repo.initialize();
});
afterEach(() => db.close());
const match = decodeMatch(fixture.match);
it("isolates queues by user and stores accepted work before upload", async () => {
  await repo.enqueue("a", match, "abcdefghijklmnopqrst");
  expect((await repo.list("a"))[0].desired).toEqual(match);
  expect(await repo.list("b")).toEqual([]);
});
it("persists one in-flight event before sending and retries same client ID after a lost response", async () => {
  await repo.enqueue("a", match, "abcdefghijklmnopqrst");
  let fail = true;
  const ids: string[] = [];
  const remote = {
    async ensure() {},
    async details() {},
    async append(_id: string, p: { clientEventID: string }) {
      ids.push(p.clientEventID);
      if (fail) {
        fail = false;
        throw new Error("lost response");
      }
    },
  };
  await expect(
    drainSync(repo, "a", match.config.id, remote, async () => true),
  ).rejects.toThrow("lost response");
  const pending = (await repo.get("a", match.config.id))!.pending;
  expect(pending).not.toBeNull();
  await drainSync(repo, "a", match.config.id, remote, async () => true);
  expect(ids[1]).toBe(ids[0]);
  expect((await repo.get("a", match.config.id))!.seq).toBe(match.events.length);
});
it("does not send queued work after local account changes", async () => {
  await repo.enqueue("a", match, "abcdefghijklmnopqrst");
  let sent = 0;
  const remote = {
    async ensure() {
      sent++;
    },
    async details() {
      sent++;
    },
    async append() {
      sent++;
    },
  };
  await expect(
    drainSync(repo, "a", match.config.id, remote, async () => false),
  ).rejects.toThrow("account");
  expect(sent).toBe(0);
});
it("preserves unsent local edits when another scorer wins sequence", async () => {
  await repo.enqueue("a", match, "abcdefghijklmnopqrst");
  const remote = {
    async ensure() {},
    async details() {},
    async append() {
      throw new Error("sync-conflict");
    },
  };
  await expect(
    drainSync(repo, "a", match.config.id, remote, async () => true),
  ).rejects.toThrow("sync-conflict");
  const state = (await repo.get("a", match.config.id))!;
  expect(state.status).toBe("conflict");
  expect(state.desired).toEqual(match);
  expect(state.seq).toBe(0);
});
it("archives both copies before accepting conflict resolution", async () => {
  await repo.enqueue("a", match, "abcdefghijklmnopqrst");
  await repo.resolve(
    "a",
    match.config.id,
    { ...match, events: [] },
    0,
    "phone",
  );
  expect(await repo.backups("a", match.config.id)).toHaveLength(1);
  expect((await repo.get("a", match.config.id))!.desired.events).toEqual(
    match.events,
  );
});
it("detects remote advances even when this phone has no new events", async () => {
  const r = await repo.enqueue("a", match, "abcdefghijklmnopqrst");
  await repo.write({
    ...r,
    remoteEvents: match.events,
    seq: match.events.length,
  });
  const remote = {
    async ensure() {},
    async details() {},
    async append() {},
    async verify() {
      throw new Error("sync-conflict: remote advanced");
    },
  };
  await expect(
    drainSync(repo, "a", match.config.id, remote, async () => true),
  ).rejects.toThrow("sync-conflict");
  expect((await repo.get("a", match.config.id))!.status).toBe("conflict");
});
it("durably prevents queued saves from recreating data after account deletion starts", async () => {
  await repo.enqueue("deleted", match, "abcdefghijklmnopqrst");
  await repo.markDeleting("deleted");
  await expect(
    repo.enqueue("deleted", match, "abcdefghijklmnopqrst"),
  ).rejects.toThrow("deletion");
  await repo.clearQueue("deleted");
  await repo.markDeleted("deleted");
  expect(await repo.list("deleted")).toEqual([]);
  expect(await repo.isSuspended("deleted")).toBe(true);
  await expect(
    repo.enqueue("deleted", match, "abcdefghijklmnopqrst"),
  ).rejects.toThrow("deletion");
});
