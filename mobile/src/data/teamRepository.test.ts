import { DatabaseSync } from "node:sqlite";
import { describe, it, expect, beforeEach, afterEach } from "vitest";
import { teamRepository } from "./teamRepository";
let db: DatabaseSync;
let teams: ReturnType<typeof teamRepository>;
beforeEach(async () => {
  db = new DatabaseSync(":memory:");
  teams = teamRepository({
    async run(sql, ...p) {
      return db.prepare(sql).run(...p);
    },
    async all<T>(sql: string, ...p: (string | number)[]) {
      return db.prepare(sql).all(...p) as T[];
    },
  });
  await teams.initialize();
});
afterEach(() => db.close());
describe("team persistence", () => {
  it("normalizes and reads saved teams in name order", async () => {
    await teams.create({ id: "2", name: " Zebras ", shortName: "zz" });
    await teams.create({ id: "1", name: "Aces", shortName: "ac" });
    expect(await teams.list()).toEqual([
      { id: "1", name: "Aces", shortName: "AC" },
      { id: "2", name: "Zebras", shortName: "ZZ" },
    ]);
  });
  it("rejects duplicate IDs without overwriting", async () => {
    await teams.create({ id: "1", name: "Aces", shortName: "AC" });
    await expect(
      teams.create({ id: "1", name: "Other", shortName: "OT" }),
    ).rejects.toThrow();
    expect((await teams.list())[0].name).toBe("Aces");
  });
  it("rejects blank names and invalid abbreviations", async () => {
    for (const team of [
      { id: "1", name: " ", shortName: "AC" },
      { id: "2", name: "Aces", shortName: "!" },
    ])
      await expect(teams.create(team)).rejects.toThrow();
    expect(await teams.list()).toEqual([]);
  });
  it("treats SQL punctuation as data", async () => {
    await teams.create({
      id: "1",
      name: "Aces'); DROP TABLE mobile_teams; --",
      shortName: "AC",
    });
    expect(await teams.list()).toHaveLength(1);
  });
});
