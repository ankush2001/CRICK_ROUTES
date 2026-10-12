import { decodeMatch, type Match } from "@crick-routes/core/src/scoring/match";
import { decodeAnalysis } from "@crick-routes/core/src/analysis";
import type { SqlDriver } from "./teamRepository";
import { rosterRepository, type Roster } from "./rosterRepository";
import { matchRepository } from "./matchRepository";
import { sessionRepository, type Session } from "./sessionRepository";
export type Transaction = <T>(
  body: (driver: SqlDriver) => Promise<T>,
) => Promise<T>;
interface Backup {
  format: "crick-routes-portable-v1";
  createdAt: string;
  players: Roster["players"];
  teams: Roster["teams"];
  matches: Match[];
  matchAccess?: Record<string, "editable" | "snapshot">;
  sessions: Omit<Session, "revision" | "videoUri">[];
}
export function backupRepository(db: SqlDriver, transaction: Transaction) {
  async function snapshot(driver: SqlDriver): Promise<Backup> {
    const roster = await rosterRepository(driver).get(),
      matches = await matchRepository(driver).list(),
      sessions = await sessionRepository(driver).list();
    return {
      format: "crick-routes-portable-v1",
      createdAt: new Date().toISOString(),
      players: roster.players,
      teams: roster.teams,
      matches: matches.map((m) => m.match),
      matchAccess: Object.fromEntries(
        matches.map((m) => [m.match.config.id, m.access ?? "editable"]),
      ),
      sessions: sessions.map(
        ({ id, title, result, batterId, ownerAccountId }) => ({
          id,
          title,
          result,
          batterId,
          ownerAccountId,
        }),
      ),
    };
  }
  async function keep(driver: SqlDriver, reason: string) {
    const value = await snapshot(driver);
    await driver.run(
      "INSERT INTO mobile_backups(createdAt,reason,payload) VALUES(?,?,?)",
      value.createdAt,
      reason,
      JSON.stringify(value),
    );
    await driver.run(
      "DELETE FROM mobile_backups WHERE id NOT IN (SELECT id FROM mobile_backups ORDER BY id DESC LIMIT 10)",
    );
    return value;
  }
  return {
    async initialize() {
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_backups(id INTEGER PRIMARY KEY AUTOINCREMENT,createdAt TEXT NOT NULL,reason TEXT NOT NULL,payload TEXT NOT NULL)",
      );
    },
    exportData: () => transaction(snapshot),
    create: () => transaction((d) => keep(d, "manual")),
    async list() {
      return db.all<{ id: number; createdAt: string; reason: string }>(
        "SELECT id,createdAt,reason FROM mobile_backups ORDER BY id DESC",
      );
    },
    async read(id: number): Promise<unknown> {
      const [r] = await db.all<{ payload: string }>(
        "SELECT payload FROM mobile_backups WHERE id=?",
        id,
      );
      if (!r) throw new Error("Backup no longer exists.");
      return JSON.parse(r.payload);
    },
    async restore(input: unknown) {
      if (!input || typeof input !== "object")
        throw new Error("Choose a Crick Routes JSON backup.");
      const v = input as Partial<Backup>;
      if (
        (v.format !== undefined && v.format !== "crick-routes-portable-v1") ||
        !Array.isArray(v.players) ||
        !Array.isArray(v.teams) ||
        !Array.isArray(v.matches) ||
        (v.sessions !== undefined && !Array.isArray(v.sessions))
      )
        throw new Error(
          "Unsupported backup format. Binary .crbackup files require the native importer.",
        );
      const incoming = v.matches.map(decodeMatch),
        sessions = (v.sessions ?? []).map((s) => ({
          ...s,
          result: decodeAnalysis(s.result),
        }));
      if (
        new Set(incoming.map((m) => m.config.id)).size !== incoming.length ||
        new Set(sessions.map((s) => s.id)).size !== sessions.length
      )
        throw new Error("Backup contains duplicate identifiers.");
      return transaction(async (driver) => {
        const roster = rosterRepository(driver),
          matches = matchRepository(driver),
          sessionRepo = sessionRepository(driver),
          existing = await roster.get(),
          conflicts: string[] = [];
        await keep(driver, "beforeRestore");
        let importedMatches = 0,
          importedSessions = 0;
        const players = [...existing.players],
          teams = [...existing.teams];
        for (const p of v.players!) {
          const old = players.find((x) => x.id === p.id);
          if (!old) players.push(p);
          else if (JSON.stringify(old) !== JSON.stringify(p))
            conflicts.push(p.id);
        }
        for (const t of v.teams!) {
          const old = teams.find((x) => x.id === t.id);
          if (!old) teams.push(t);
          else if (JSON.stringify(old) !== JSON.stringify(t))
            conflicts.push(t.id);
        }
        await roster.save({ ...existing, players, teams });
        for (const m of incoming) {
          const outcome = await matches.importMatch(
            m,
            v.matchAccess?.[m.config.id] === "snapshot"
              ? "snapshot"
              : "editable",
          );
          if (outcome === "imported") importedMatches++;
          else if (outcome === "conflict") conflicts.push(m.config.id);
        }
        const savedSessions = await sessionRepo.list();
        for (const s of sessions) {
          const old = savedSessions.find((x) => x.id === s.id);
          if (old) {
            if (JSON.stringify(old.result) !== JSON.stringify(s.result))
              conflicts.push(s.id);
          } else {
            await sessionRepo.save({
              id: s.id,
              title: s.title,
              result: s.result,
              batterId: s.batterId,
              ownerAccountId: s.ownerAccountId,
              revision: 0,
            });
            importedSessions++;
          }
        }
        return { importedMatches, importedSessions, conflicts };
      });
    },
  };
}
