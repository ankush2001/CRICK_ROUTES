import { DatabaseSync } from "node:sqlite";
import { it, expect } from "vitest";
import { preferencesRepository } from "./preferencesRepository";
it("defaults to private recording retention and validates persisted analysis preferences", async () => {
  const sql = new DatabaseSync(":memory:");
  try {
    const r = preferencesRepository({
      async run(s, ...p) {
        return sql.prepare(s).run(...p);
      },
      async all<T>(s: string, ...p: (string | number)[]) {
        return sql.prepare(s).all(...p) as T[];
      },
    });
    await r.initialize();
    expect(await r.get()).toEqual({
      defaultHand: "RIGHT",
      autoSavePhotos: false,
      haptics: true,
      sunlight: false,
      shotPlacement: "boundaries",
    });
    await r.save({ defaultHand: "LEFT", autoSavePhotos: true });
    expect(await r.get()).toEqual({
      defaultHand: "LEFT",
      autoSavePhotos: true,
      haptics: true,
      sunlight: false,
      shotPlacement: "boundaries",
    });
    await r.save({ defaultHand: "LEFT", autoSavePhotos: true, haptics: false });
    expect((await r.get()).haptics).toBe(false);
    await r.save({ ...(await r.get()), sunlight: true });
    expect(await r.get()).toMatchObject({ haptics: false, sunlight: true });
    // A save from before Sunlight mode existed reads as off.
    await r.save({ defaultHand: "LEFT", autoSavePhotos: true });
    expect((await r.get()).sunlight).toBe(false);
    await expect(
      r.save({ defaultHand: "LEFT", autoSavePhotos: true, sunlight: "yes" as unknown as boolean }),
    ).rejects.toThrow();
    // Shot placement: the three choices round-trip; anything else is refused.
    for (const shotPlacement of ["off", "every", "boundaries"] as const) {
      await r.save({ ...(await r.get()), shotPlacement });
      expect((await r.get()).shotPlacement).toBe(shotPlacement);
    }
    await expect(
      r.save({ defaultHand: "LEFT", autoSavePhotos: true, shotPlacement: "always" as "off" }),
    ).rejects.toThrow();
    // A save from before shot placement existed reads as boundaries only.
    await r.save({ defaultHand: "LEFT", autoSavePhotos: true, haptics: false });
    expect((await r.get()).shotPlacement).toBe("boundaries");
    await expect(
      r.save({ defaultHand: "other" as "LEFT", autoSavePhotos: true }),
    ).rejects.toThrow();
    expect((await r.get()).defaultHand).toBe("LEFT");
  } finally {
    sql.close();
  }
});
