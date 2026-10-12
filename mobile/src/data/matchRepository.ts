import { decodeMatch, type Match } from "@crick-routes/core/src/scoring/match";
import type { SqlDriver } from "./teamRepository";
export interface StoredMatch {
  match: Match;
  revision: number;
  access?: "editable" | "snapshot";
}
export function matchRepository(db: SqlDriver) {
  async function get(id: string): Promise<StoredMatch | null> {
    const rows = await db.all<{
      payload: string;
      revision: number;
      access: "editable" | "snapshot";
    }>("SELECT payload,revision,access FROM mobile_matches WHERE id=?", id);
    return rows[0]
      ? {
          match: decodeMatch(JSON.parse(rows[0].payload)),
          revision: rows[0].revision,
          access: rows[0].access,
        }
      : null;
  }
  async function save(
    match: Match,
    expectedRevision: number,
    initialAccess: "editable" | "snapshot" = "editable",
  ): Promise<number> {
    if (!Number.isSafeInteger(expectedRevision) || expectedRevision < 0)
      throw new Error("Invalid revision");
    const valid = decodeMatch(match),
      payload = JSON.stringify(valid);
    const rows =
      expectedRevision === 0
        ? await db.all<{ revision: number }>(
            "INSERT INTO mobile_matches(id,payload,revision,access) VALUES(?,?,1,?) ON CONFLICT(id) DO NOTHING RETURNING revision",
            valid.config.id,
            payload,
            initialAccess,
          )
        : await db.all<{ revision: number }>(
            "UPDATE mobile_matches SET payload=?,revision=revision+1 WHERE id=? AND revision=? AND access!='snapshot' RETURNING revision",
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
      const cols = await db.all<{ name: string }>(
        "PRAGMA table_info(mobile_matches)",
      );
      if (!cols.some((c) => c.name === "access"))
        await db.run(
          "ALTER TABLE mobile_matches ADD COLUMN access TEXT NOT NULL DEFAULT 'editable'",
        );
    },
    get,
    save,
    async list(): Promise<StoredMatch[]> {
      return (
        await db.all<{
          payload: string;
          revision: number;
          access: "editable" | "snapshot";
        }>("SELECT payload,revision,access FROM mobile_matches ORDER BY id")
      ).map((row) => ({
        match: decodeMatch(JSON.parse(row.payload)),
        revision: row.revision,
        access: row.access,
      }));
    },
    async completeHandover(match: Match, expectedRevision: number) {
      const rows = await db.all<{ revision: number }>(
        "UPDATE mobile_matches SET access='snapshot',revision=revision+1 WHERE id=? AND revision=? AND payload=? AND access='editable' RETURNING revision",
        match.config.id,
        expectedRevision,
        JSON.stringify(decodeMatch(match)),
      );
      if (!rows.length)
        throw Error(
          "The match changed since this handover was prepared. Reload it and share the latest score first.",
        );
      return rows[0].revision;
    },
    async receiveHandover(
      value: unknown,
      original: unknown,
    ): Promise<"imported" | "skipped" | "conflict"> {
      const incoming = decodeMatch(value),
        source = decodeMatch(original),
        existing = await get(incoming.config.id);
      if (!existing) {
        try {
          await save(incoming, 0);
          return "imported";
        } catch (error) {
          if (await get(incoming.config.id)) return "conflict";
          throw error;
        }
      }
      if (existing.access !== "snapshot")
        return JSON.stringify(existing.match) === JSON.stringify(incoming)
          ? "skipped"
          : "conflict";
      if (JSON.stringify(existing.match) !== JSON.stringify(source))
        return "conflict";
      const rows = await db.all<{ revision: number }>(
        "UPDATE mobile_matches SET payload=?,revision=revision+1,access='editable' WHERE id=? AND revision=? AND access='snapshot' RETURNING revision",
        JSON.stringify(incoming),
        incoming.config.id,
        existing.revision,
      );
      return rows.length ? "imported" : "conflict";
    },
    async importMatch(
      value: unknown,
      access: "editable" | "snapshot" = "editable",
    ): Promise<"imported" | "skipped" | "conflict"> {
      const incoming = decodeMatch(value),
        existing = await get(incoming.config.id);
      if (existing)
        return JSON.stringify(existing.match) === JSON.stringify(incoming)
          ? "skipped"
          : "conflict";
      try {
        await save(incoming, 0, access);
        return "imported";
      } catch (error) {
        if (await get(incoming.config.id)) return "conflict";
        throw error;
      }
    },
  };
}
