import { DatabaseSync } from "node:sqlite";
import { it, expect, beforeEach, afterEach } from "vitest";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import fixture from "../../../contract/scoring/fixtures/correction-ball-edit.json";
import { decodeMatch, record } from "@crick-routes/core/src/scoring/match";
import { matchRepository } from "./matchRepository";
let db: DatabaseSync, folder: string;
let repo: ReturnType<typeof matchRepository>;
function connect() {
  db = new DatabaseSync(join(folder, "test.db"));
  repo = matchRepository({
    async run(sql, ...p) {
      return db.prepare(sql).run(...p);
    },
    async all<T>(sql: string, ...p: (string | number)[]) {
      return db.prepare(sql).all(...p) as T[];
    },
  });
}
beforeEach(async () => {
  folder = mkdtempSync(join(tmpdir(), "cr-match-"));
  connect();
  await repo.initialize();
});
afterEach(() => {
  db.close();
  rmSync(folder, { recursive: true, force: true });
});
it("persists an accepted match across restart", async () => {
  const m = decodeMatch(fixture.match);
  expect(await repo.save(m, 0)).toBe(1);
  db.close();
  connect();
  expect((await repo.get(m.config.id))?.match).toEqual(m);
});
it("rejects stale writers without losing the accepted score", async () => {
  const m = decodeMatch(fixture.match);
  await repo.save(m, 0);
  const newer = record(m, { type: "ball", batRuns: 2 });
  await repo.save(newer, 1);
  await expect(repo.save(m, 1)).rejects.toThrow("conflict");
  expect((await repo.get(m.config.id))?.match).toEqual(newer);
});
it("rolls back a failed atomic write", async () => {
  const m = decodeMatch(fixture.match);
  await repo.save(m, 0);
  db.exec(
    "CREATE TRIGGER reject_save BEFORE UPDATE ON mobile_matches BEGIN SELECT RAISE(ABORT, 'disk failure'); END;",
  );
  await expect(repo.save(record(m, { type: "ball" }), 1)).rejects.toThrow();
  expect((await repo.get(m.config.id))?.revision).toBe(1);
});
it("imports idempotently and protects newer data", async () => {
  const m = decodeMatch(fixture.match);
  expect(await repo.importMatch(m)).toBe("imported");
  expect(await repo.importMatch(m)).toBe("skipped");
  await repo.save(record(m, { type: "ball" }), 1);
  expect(await repo.importMatch(m)).toBe("conflict");
});
it("rejects malformed or illegal imported matches", async () => {
  await expect(repo.importMatch({ events: [] })).rejects.toThrow();
  expect(await repo.list()).toEqual([]);
});
it("persists read-only snapshot access through restart and rejects score mutation", async () => {
  const m = decodeMatch(fixture.match);
  expect(await repo.importMatch(m, "snapshot")).toBe("imported");
  db.close();
  connect();
  expect((await repo.get(m.config.id))?.access).toBe("snapshot");
  await expect(
    repo.save(record(m, { type: "ball", batRuns: 2 }), 1),
  ).rejects.toThrow();
  expect((await repo.get(m.config.id))?.match).toEqual(m);
});

it("promotes an identical snapshot on explicit handover without overwriting a different score", async () => {
  const m = decodeMatch(fixture.match);
  await repo.importMatch(m, "snapshot");
  const granted = {
    ...m,
    config: {
      ...m.config,
      ownerAccountID: "sender",
      scorerAccountIDs: ["recipient"],
    },
  };
  expect(await repo.receiveHandover(granted, m)).toBe("imported");
  expect((await repo.get(m.config.id))?.access).toBe("editable");
  expect(
    await repo.receiveHandover(
      record(granted, { type: "ball", batRuns: 2 }),
      m,
    ),
  ).toBe("conflict");
});

it("stops sender writes after explicit handover completion and protects a changed score", async () => {
  const m = decodeMatch(fixture.match);
  await repo.save(m, 0);
  const newer = record(m, { type: "ball", batRuns: 2 });
  await repo.save(newer, 1);
  await expect(repo.completeHandover(m, 2)).rejects.toThrow("changed");
  await repo.completeHandover(newer, 2);
  expect((await repo.get(m.config.id))?.access).toBe("snapshot");
  await expect(repo.save(m, 3)).rejects.toThrow();
});
