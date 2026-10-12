import { describe, it, expect } from "vitest";
import { DatabaseSync } from "node:sqlite";
import { cameraLinkRepository } from "./repository";
function setup() {
  const db = new DatabaseSync(":memory:");
  return {
    db,
    repo: cameraLinkRepository({
      run: async (sql, ...p) => db.prepare(sql).run(...p),
      all: async <T>(sql: string, ...p: (string | number)[]) =>
        db.prepare(sql).all(...p) as T[],
    }),
  };
}
describe("camera memory and provenance", () => {
  it("remembers definite answers per camera without overwriting another", async () => {
    const { db, repo } = setup();
    try {
      await repo.initialize();
      await repo.remember("dji.osmo-nano", "8x");
      await repo.remember("gopro", "1x");
      await repo.remember("dji.osmo-nano", "unsure");
      expect((await repo.settings()).answers).toEqual({
        "dji.osmo-nano": "8x",
        gopro: "1x",
      });
      await repo.forget("dji.osmo-nano");
      expect((await repo.settings()).answers).toEqual({ gopro: "1x" });
    } finally {
      db.close();
    }
  });
  it("defaults album scanning off and persists consent/last check", async () => {
    const { db, repo } = setup();
    try {
      await repo.initialize();
      expect((await repo.settings()).lookForClips).toBe(false);
      await repo.setScan(true, "2026-10-12T00:00:00Z");
      expect((await repo.settings()).lookForClips).toBe(true);
      await repo.setScan(false, null);
      expect((await repo.settings()).lastCheck).toBeNull();
    } finally {
      db.close();
    }
  });
  it("keeps exact file/capture provenance for a resumed draft", async () => {
    const { db, repo } = setup();
    try {
      await repo.initialize();
      const clip = {
        source: "imported-file" as const,
        camera: "dji.osmo-nano" as const,
        fileName: "DJI_0001.MP4",
        captureRate: { fileFPS: 30, factor: 8 },
        rateSource: "userAnswer" as const,
        lensMode: "STANDARD" as const,
      };
      await repo.saveClip("session_1", clip);
      expect(await repo.clip("session_1")).toEqual(clip);
      await repo.removeClip("session_1");
      expect(await repo.clip("session_1")).toBeNull();
    } finally {
      db.close();
    }
  });
});
