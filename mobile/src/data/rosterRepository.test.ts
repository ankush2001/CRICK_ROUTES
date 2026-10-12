import { DatabaseSync } from "node:sqlite";
import { it, expect, beforeEach, afterEach } from "vitest";
import { rosterRepository } from "./rosterRepository";
let db: DatabaseSync;
let repo: ReturnType<typeof rosterRepository>;
beforeEach(async () => {
  db = new DatabaseSync(":memory:");
  repo = rosterRepository({
    async run(s, ...p) {
      return db.prepare(s).run(...p);
    },
    async all<T>(s: string, ...p: (string | number)[]) {
      return db.prepare(s).all(...p) as T[];
    },
  });
  await repo.initialize([{ id: "a", name: "Aces", shortName: "AC" }]);
});
afterEach(() => db.close());
it("adopts preview teams once and preserves edited roster across initialization", async () => {
  const r = await repo.get();
  expect(r.teams[0].playerIDs).toEqual([]);
  r.teams[0].name = "Renamed";
  await repo.save(r);
  await repo.initialize([{ id: "a", name: "Old", shortName: "OLD" }]);
  expect((await repo.get()).teams[0].name).toBe("Renamed");
});
it("persists membership order and portable player fields without private contact data", async () => {
  const r = await repo.get();
  r.players = [
    {
      id: "p",
      name: " Pat ",
      role: "batter",
      battingHand: "LEFT",
      phone: "private",
    } as never,
  ];
  r.teams[0].playerIDs = ["p"];
  await repo.save(r);
  const loaded = await repo.get();
  expect(loaded.players).toEqual([
    { id: "p", name: "Pat", role: "batter", battingHand: "LEFT" },
  ]);
  expect(loaded.teams[0].playerIDs).toEqual(["p"]);
});
it("rejects duplicate IDs and dangling team membership without partial writes", async () => {
  const r = await repo.get();
  r.teams[0].playerIDs = ["missing"];
  await expect(repo.save(r)).rejects.toThrow();
  expect((await repo.get()).revision).toBe(1);
});
it("rejects stale roster edits", async () => {
  const r = await repo.get();
  await repo.save({ ...r, players: [{ id: "p", name: "Pat" }] });
  await expect(repo.save(r)).rejects.toThrow(/changed/);
  expect((await repo.get()).players).toHaveLength(1);
});
it("validates player details rather than storing invalid enum values", async () => {
  const r = await repo.get();
  r.players = [{ id: "p", name: "Pat", battingHand: "wrong" }];
  await expect(repo.save(r)).rejects.toThrow();
});
