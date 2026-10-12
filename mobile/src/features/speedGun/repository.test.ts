import { DatabaseSync } from "node:sqlite";
import { it, expect } from "vitest";
import real from "../../../../contract/fixtures/session-ondevice-pose-ball.json";
import { decodeAnalysis } from "@crick-routes/core/src/analysis";
import { speedGunRepository } from "./repository";
it("persists spell metadata without copying mutable session scores", async () => {
  const db = new DatabaseSync(":memory:");
  try {
    const repo = speedGunRepository({
      async run(s, ...p) {
        return db.prepare(s).run(...p);
      },
      async all<T>(s: string, ...p: (string | number)[]) {
        return db.prepare(s).all(...p) as T[];
      },
    });
    await repo.initialize();
    const result = decodeAnalysis(real);
    const entry = await repo.save(
      {
        id: "spell1",
        revision: 0,
        sessionId: result.sessionId,
        bowlerId: "bwl_1",
        recordedAt: result.createdAt,
        live: [],
        skippedLive: 0,
      },
      result,
    );
    expect(entry.revision).toBe(1);
    expect((await repo.list())[0]).toEqual(entry);
    expect(JSON.stringify(entry)).not.toContain("112.4");
    await expect(repo.save({ ...entry, revision: 0 }, result)).rejects.toThrow(
      "changed",
    );
    result.engine.isSimulated = true;
    await expect(
      repo.save({ ...entry, id: "demo", revision: 0 }, result),
    ).rejects.toThrow("measured");
  } finally {
    db.close();
  }
});
