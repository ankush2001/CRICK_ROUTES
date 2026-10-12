import { decodeMatch, type Match } from "@crick-routes/core/src/scoring/match";
import type { SqlDriver } from "./teamRepository";
export interface StoredMatch {
  match: Match;
  revision: number;
}
export function matchRepository(db: SqlDriver) {
  async function get(id: string): Promise<StoredMatch | null> {
    const rows = await db.all<{ payload: string; revision: number }>(
      "SELECT payload,revision FROM mobile_matches WHERE id=?",
      id,
    );
    return rows[0]
      ? {
          match: decodeMatch(JSON.parse(rows[0].payload)),
          revision: rows[0].revision,
        }
      : null;
  }
  async function save(match: Match, expectedRevision: number): Promise<number> {
    if (!Number.isSafeInteger(expectedRevision) || expectedRevision < 0)
      throw new Error("Invalid revision");
    const valid = decodeMatch(match),
      payload = JSON.stringify(valid);
    const rows =
      expectedRevision === 0
        ? await db.all<{ revision: number }>(
            "INSERT INTO mobile_matches(id,payload,revision) VALUES(?,?,1) ON CONFLICT(id) DO NOTHING RETURNING revision",
            valid.config.id,
            payload,
          )
        : await db.all<{ revision: number }>(
            "UPDATE mobile_matches SET payload=?,revision=revision+1 WHERE id=? AND revision=? RETURNING revision",
            payload,
            valid.config.id,
            expectedRevision,
          );
    if (!rows[0])
      throw new Error("Save conflict: reload this match before scoring again.");
    return rows[0].revision;
  }
  return {
    async initialize() {
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_matches(id TEXT PRIMARY KEY NOT NULL,payload TEXT NOT NULL,revision INTEGER NOT NULL CHECK(revision>0))",
      );
    },
    get,
    save,
    async list(): Promise<StoredMatch[]> {
      return (
        await db.all<{ payload: string; revision: number }>(
          "SELECT payload,revision FROM mobile_matches ORDER BY id",
        )
      ).map((row) => ({
        match: decodeMatch(JSON.parse(row.payload)),
        revision: row.revision,
      }));
    },
    async importMatch(
      value: unknown,
    ): Promise<"imported" | "skipped" | "conflict"> {
      const incoming = decodeMatch(value),
        existing = await get(incoming.config.id);
      if (existing)
        return JSON.stringify(existing.match) === JSON.stringify(incoming)
          ? "skipped"
          : "conflict";
      try {
        await save(incoming, 0);
        return "imported";
      } catch (error) {
        if (await get(incoming.config.id)) return "conflict";
        throw error;
      }
    },
  };
}
