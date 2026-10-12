import type {
  ScoringPlayer,
  ScoringTeam,
} from "@crick-routes/core/src/scoring/types";
import type { SqlDriver, Team } from "./teamRepository";
export interface Roster {
  revision: number;
  players: ScoringPlayer[];
  teams: ScoringTeam[];
}
const validId = (s: unknown): s is string =>
  typeof s === "string" && s.length > 0 && s.length <= 64;
function clean(r: Roster): Omit<Roster, "revision"> {
  const seen = new Set<string>();
  const players = r.players.map((p) => {
    if (
      !validId(p.id) ||
      seen.has(p.id) ||
      !p.name?.trim() ||
      p.name.trim().length > 120
    )
      throw new Error(
        "Players need unique IDs and a name up to 120 characters.",
      );
    seen.add(p.id);
    const out: ScoringPlayer = { id: p.id, name: p.name.trim() };
    for (const [key, allowed] of Object.entries({
      role: ["batter", "bowler", "allRounder", "wicketKeeper"],
      battingHand: ["RIGHT", "LEFT", "UNKNOWN"],
      bowlingStyle: ["pace", "spin", "none"],
    })) {
      const v = p[key as keyof ScoringPlayer];
      if (v != null) {
        if (!allowed.includes(v))
          throw new Error(
            "Choose a valid player role, batting hand and bowling style.",
          );
        out[key as "role"] = v;
      }
    }
    return out;
  });
  const teamsSeen = new Set<string>();
  const teams = r.teams.map((t) => {
    if (
      !validId(t.id) ||
      teamsSeen.has(t.id) ||
      !t.name?.trim() ||
      t.name.length > 80 ||
      !/^[A-Z0-9]{1,6}$/.test(t.shortName.trim().toUpperCase()) ||
      !/^#[A-Fa-f0-9]{6}$/.test(t.colorHex) ||
      new Set(t.playerIDs).size !== t.playerIDs.length ||
      t.playerIDs.some((id) => !seen.has(id))
    )
      throw new Error(
        "Check team names, abbreviations, colours and player memberships.",
      );
    teamsSeen.add(t.id);
    return {
      id: t.id,
      name: t.name.trim(),
      shortName: t.shortName.trim().toUpperCase(),
      colorHex: t.colorHex,
      playerIDs: [...t.playerIDs],
    };
  });
  return { players, teams };
}
export function rosterRepository(db: SqlDriver) {
  return {
    async initialize(legacy: Team[] = []) {
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_roster (id INTEGER PRIMARY KEY CHECK(id=1), payload TEXT NOT NULL, revision INTEGER NOT NULL)",
      );
      const initial = clean({
        revision: 0,
        players: [],
        teams: legacy.map((t) => ({
          ...t,
          colorHex: "#F97316",
          playerIDs: [],
        })),
      });
      await db.run(
        "INSERT INTO mobile_roster (id,payload,revision) VALUES(1,?,1) ON CONFLICT(id) DO NOTHING",
        JSON.stringify(initial),
      );
    },
    async get(): Promise<Roster> {
      const [row] = await db.all<{ payload: string; revision: number }>(
        "SELECT payload,revision FROM mobile_roster WHERE id=1",
      );
      if (!row) throw new Error("Roster is not initialized.");
      return {
        ...clean({ ...JSON.parse(row.payload), revision: row.revision }),
        revision: row.revision,
      };
    },
    async save(r: Roster): Promise<Roster> {
      const value = clean(r);
      const rows = await db.all<{ revision: number }>(
        "UPDATE mobile_roster SET payload=?,revision=revision+1 WHERE id=1 AND revision=? RETURNING revision",
        JSON.stringify(value),
        r.revision,
      );
      if (!rows.length)
        throw new Error("The roster changed. Reload before saving your edits.");
      return { ...value, revision: rows[0].revision };
    },
  };
}
