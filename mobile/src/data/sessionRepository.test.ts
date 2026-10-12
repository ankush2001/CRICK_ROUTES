import { DatabaseSync } from "node:sqlite";
import { it, expect, beforeEach, afterEach } from "vitest";
import sample from "../../../contract/fixtures/session-nets-pace-rhb.json";
import {
  decodeAnalysis,
  reviewDelivery,
} from "@crick-routes/core/src/analysis";
import { sessionRepository } from "./sessionRepository";
let sql: DatabaseSync;
let repo: ReturnType<typeof sessionRepository>;
beforeEach(async () => {
  sql = new DatabaseSync(":memory:");
  repo = sessionRepository({
    async run(s, ...p) {
      return sql.prepare(s).run(...p);
    },
    async all<T>(s: string, ...p: (string | number)[]) {
      return sql.prepare(s).all(...p) as T[];
    },
  });
  await repo.initialize();
});
afterEach(() => sql.close());
it("saves review labels and rejects a stale review without losing the accepted version", async () => {
  const result = decodeAnalysis(sample);
  const s = await repo.importResult(result);
  const next = {
    ...s,
    result: reviewDelivery(result, result.deliveries[0].id, { type: "reject" }),
  };
  const saved = await repo.save(next);
  expect(saved.revision).toBe(2);
  await expect(repo.save(s)).rejects.toThrow(/changed/);
  expect((await repo.list())[0].result.deliveries[0].reviewState).toBe(
    "REJECTED",
  );
});
it("repeat import preserves reviewed data and local video association", async () => {
  const original = await repo.importResult(sample);
  await repo.save({
    ...original,
    result: reviewDelivery(original.result, original.result.deliveries[0].id, {
      type: "reject",
    }),
    videoUri: "file:///local/video.mp4",
  });
  await expect(repo.importResult(sample)).rejects.toThrow(/exists/);
  expect((await repo.list())[0].videoUri).toBe("file:///local/video.mp4");
});
it("rejects invalid imports without creating a session", async () => {
  await expect(repo.importResult({ sessionId: "invalid" })).rejects.toThrow();
  expect(await repo.list()).toEqual([]);
});
it("deletes only the chosen saved session", async () => {
  const original = await repo.importResult(sample);
  await repo.remove(original.id, original.revision);
  expect(await repo.list()).toEqual([]);
});
