export interface Team {
  id: string;
  name: string;
  shortName: string;
}
export interface SqlDriver {
  run(sql: string, ...params: (string | number)[]): Promise<unknown>;
  all<T>(sql: string, ...params: (string | number)[]): Promise<T[]>;
}
export function teamRepository(db: SqlDriver) {
  return {
    async initialize() {
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_teams (id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, shortName TEXT NOT NULL)",
      );
    },
    async list(): Promise<Team[]> {
      return db.all<Team>(
        "SELECT id, name, shortName FROM mobile_teams ORDER BY name COLLATE NOCASE, id",
      );
    },
    async create(team: Team): Promise<void> {
      const name = team.name.trim(),
        shortName = team.shortName.trim().toUpperCase();
      if (
        !team.id ||
        !name ||
        name.length > 80 ||
        !/^[A-Z0-9]{1,6}$/.test(shortName)
      )
        throw new Error(
          "Enter a team name (up to 80 characters) and a 1–6 letter or number abbreviation.",
        );
      await db.run(
        "INSERT INTO mobile_teams (id,name,shortName) VALUES (?,?,?)",
        team.id,
        name,
        shortName,
      );
    },
  };
}
