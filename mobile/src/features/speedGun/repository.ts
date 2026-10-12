import type { AnalysisResult } from "@crick-routes/core/src/analysis";
import {
  reconcileSpell,
  type LiveSpeedBall,
} from "@crick-routes/core/src/speedGun";
import type { SqlDriver } from "../../data/teamRepository";
export interface SavedSpell {
  id: string;
  revision: number;
  sessionId: string;
  bowlerId: string;
  bowlerPlayerId?: string;
  ballType?: "LEATHER" | "TENNIS";
  recordedAt: string;
  live: LiveSpeedBall[];
  skippedLive: number;
}
/** Store identity and real live observations; derive authoritative scores from the current session. */
export function speedGunRepository(db: SqlDriver) {
  return {
    async initialize() {
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_speed_spells(id TEXT PRIMARY KEY NOT NULL,payload TEXT NOT NULL,revision INTEGER NOT NULL)",
      );
    },
    async list(): Promise<SavedSpell[]> {
      return (
        await db.all<{ payload: string; revision: number }>(
          "SELECT payload,revision FROM mobile_speed_spells ORDER BY id",
        )
      ).map((r) => ({ ...JSON.parse(r.payload), revision: r.revision }));
    },
    async save(entry: SavedSpell, result: AnalysisResult): Promise<SavedSpell> {
      if (
        !entry.id ||
        entry.id.length > 200 ||
        entry.sessionId !== result.sessionId ||
        !Number.isSafeInteger(entry.revision) ||
        entry.revision < 0 ||
        !Number.isFinite(Date.parse(entry.recordedAt)) ||
        !Number.isSafeInteger(entry.skippedLive) ||
        entry.skippedLive < 0 ||
        !Array.isArray(entry.live) ||
        !result.context.bowlers.some((b) => b.id === entry.bowlerId)
      )
        throw new Error("Invalid spell metadata.");
      if (entry.ballType && !["LEATHER", "TENNIS"].includes(entry.ballType))
        throw new Error("Choose leather, tennis, or unknown ball type.");
      if (!reconcileSpell(entry.live, result, entry))
        throw new Error("A spell requires measured, non-simulated analysis.");
      const payload = JSON.stringify(entry);
      const rows =
        entry.revision === 0
          ? await db.all<{ revision: number }>(
              "INSERT INTO mobile_speed_spells(id,payload,revision) VALUES(?,?,1) ON CONFLICT(id) DO NOTHING RETURNING revision",
              entry.id,
              payload,
            )
          : await db.all<{ revision: number }>(
              "UPDATE mobile_speed_spells SET payload=?,revision=revision+1 WHERE id=? AND revision=? RETURNING revision",
              payload,
              entry.id,
              entry.revision,
            );
      if (!rows.length)
        throw new Error("This spell changed. Reload before saving.");
      return { ...entry, revision: rows[0].revision };
    },
    async remove(entry: SavedSpell) {
      const rows = await db.all<{ id: string }>(
        "DELETE FROM mobile_speed_spells WHERE id=? AND revision=? RETURNING id",
        entry.id,
        entry.revision,
      );
      if (!rows.length)
        throw new Error("This spell changed. Reload before deleting.");
    },
  };
}
