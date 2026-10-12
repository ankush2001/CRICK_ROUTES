import { DatabaseSync } from "node:sqlite";
import { it, expect } from "vitest";
import { videoDraftRepository } from "./videoDraftRepository";
it("keeps an unanalyzed recording across repository restarts and never replaces an existing session video", async () => {
  const sql = new DatabaseSync(":memory:");
  const driver = {
    async run(s: string, ...p: (string | number)[]) {
      return sql.prepare(s).run(...p);
    },
    async all<T>(s: string, ...p: (string | number)[]) {
      return sql.prepare(s).all(...p) as T[];
    },
  };
  try {
    const first = videoDraftRepository(driver);
    await first.initialize();
    const draft = {
      ownerAccountId: "alice",
      id: "session_1",
      videoUri: "file:///Documents/Videos/one.mp4",
      createdAt: "2026-10-12T00:00:00Z",
    };
    await first.add(draft);
    const reopened = videoDraftRepository(driver);
    await reopened.initialize();
    expect(await reopened.list()).toEqual([draft]);
    await expect(
      reopened.add({ ...draft, videoUri: "file:///different.mp4" }),
    ).rejects.toThrow(/exists/);
    expect(await reopened.list()).toEqual([draft]);
    await expect(
      reopened.add({
        ...draft,
        id: "bad",
        videoUri: "https://remote/video.mp4",
      }),
    ).rejects.toThrow(/local/);
    await reopened.remove(draft.id);
    expect(await reopened.list()).toEqual([]);
  } finally {
    sql.close();
  }
});
